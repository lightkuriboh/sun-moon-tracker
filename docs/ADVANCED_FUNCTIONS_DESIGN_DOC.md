# LandscapeHelper — Advanced Functions Design Document

**Document Version**: 2.0.0-DRAFT  
**Date**: 2026-10-02  
**Audience**: Implementing LLM agents and human developers  
**Prerequisite Reading**: [docs/DESIGN_DOC.md](docs/DESIGN_DOC.md), [docs/ASTRONOMY_AND_AR.md](docs/ASTRONOMY_AND_AR.md)

---

## Table of Contents

- [Section 1: Critical Basic Usage Functions](#section-1-critical-basic-usage-functions)
  - [1.1 Code Review — Logic & Rendering Audit](#11-code-review--logic--rendering-audit)
  - [1.2 Sensor Smoothing — Eliminate Hand-Shake Vibration](#12-sensor-smoothing--eliminate-hand-shake-vibration)
  - [1.3 C++ Core Extraction — Shared Logic Refactoring](#13-c-core-extraction--shared-logic-refactoring)
  - [1.4 Feature Gating — Configurable Enable/Disable/Paywall](#14-feature-gating--configurable-enabledisablepaywall)
  - [1.5 Internationalization (i18n) — 5-Language Support](#15-internationalization-i18n--5-language-support)
- [Section 2: Advanced Functions](#section-2-advanced-functions)
  - [2.1 AR Compass & Milky Way Rendering on Hemisphere](#21-ar-compass--milky-way-rendering-on-hemisphere)
  - [2.2 Meteor Shower & Comet Tracking](#22-meteor-shower--comet-tracking)
  - [2.3 Photographer & Hiker Utility Tools ("Field Kit")](#23-photographer--hiker-utility-tools-field-kit)

---

# Section 1: Critical Basic Usage Functions

---

## 1.1 Code Review — Logic & Rendering Audit

### 1.1.1 Architecture Summary

The codebase follows a clean tri-platform pattern:

```
┌─────────────────────────────────────────────────────────┐
│           Shared Logic (Astronomy Math)                 │
│  ┌───────────────────┐   ┌────────────────────────┐     │
│  │ cpp_core/          │   │ web/js/engine/          │     │
│  │ landscape_engine   │   │ astronomy.js            │     │
│  │ (.hpp/.cpp)        │   │ (ES6 class)             │     │
│  └────────┬──────────┘   └──────────┬─────────────┘     │
│           │C ABI (_c.h)              │ Direct ES import  │
│           ▼                          ▼                   │
│  ┌───────────────────┐   ┌────────────────────────┐     │
│  │ Flutter (Dart)     │   │ Web PWA (JS/HTML)       │     │
│  │ dart:ffi bridge    │   │ ar_view.js + app.js     │     │
│  │ engine_ffi.dart    │   │                         │     │
│  └───────────────────┘   └────────────────────────┘     │
└─────────────────────────────────────────────────────────┘
```

### 1.1.2 Identified Issues & Flaws

#### A. Duplicated Astronomy Logic (CRITICAL — High Priority)

| Problem | Location | Impact |
|---------|----------|--------|
| Three independent implementations of the same astronomical algorithms | `cpp_core/src/landscape_engine.cpp`, `web/js/engine/astronomy.js`, `mobile_app/lib/engine/engine_ffi.dart` (Dart fallback) | Drift risk: any bug fix or formula improvement must be applied in 3 places. The Dart fallback in `engine_ffi.dart` lines 500–596 is a significantly simplified approximation (e.g., `_dartMoonPosition` uses a simplified 3-term lunar model vs. the C++/JS 10-perturbation model), and the `_dartSolarTimes` / `_dartLunarTimes` fallbacks return **hardcoded** placeholder strings. |

**Current flaw locations**:
- [engine_ffi.dart L525-L547](mobile_app/lib/engine/engine_ffi.dart#L525-L547): Moon position uses simplified formula (only 3 perturbation terms instead of 10+).
- [engine_ffi.dart L549-L567](mobile_app/lib/engine/engine_ffi.dart#L549-L567): Solar times fallback returns **hardcoded** `"05:52"` / `"17:58"` regardless of location.
- [engine_ffi.dart L586-L596](mobile_app/lib/engine/engine_ffi.dart#L586-L596): Lunar times fallback returns **hardcoded** values.

#### B. Milky Way & Constellation Logic Only in Dart (MODERATE)

| Problem | Location | Impact |
|---------|----------|--------|
| Milky Way galactic plane calculation and constellation RA/Dec→AzAlt conversion exist **only** in Dart (`engine_ffi.dart` L348-L457) | No C++ or JS equivalents | Web PWA has **no** Milky Way or constellation support. No shared test coverage. |

#### C. PWA AR Projection Model Diverges from Flutter (MODERATE)

| Problem | Location |
|---------|----------|
| Web `ar_view.js` uses a 2D pinhole-on-angular-differences model (`projectToScreen`) while Flutter `ar_camera_view.dart` uses a proper 3D ENU-basis camera matrix (`_project`, L547-L575). | The Web model applies roll as a post-hoc 2D rotation, which distorts at high roll angles. The Flutter model correctly builds camera basis vectors and does true 3D dot-product projection. |

**Specific flaws in web `ar_view.js`**:
- The angular "behind camera" check using `Math.abs(dAz) > 95 || Math.abs(dAlt) > 85` is inaccurate; it should use the dot-product approach like the Flutter painter does (checking `zc <= 0.05`).
- Roll is applied as a 2D screen-space rotation, which produces visible parallax distortion at high tilt angles.

#### D. Compass Heading Fallback on Non-Absolute Orientation (LOW)

| Problem | Location |
|---------|----------|
| In `ar_view.js`, when `deviceorientation` is not absolute, the code logs a warning but **silently keeps stale heading**. The user gets no UI indication that heading is inaccurate. | Should display a visible "⚠ Compass unavailable" indicator in the AR HUD. |

#### E. Missing `shouldRepaint` Coverage in Flutter (LOW)

| Problem | Location |
|---------|----------|
| `AROverlayPainter.shouldRepaint` (L1182-L1194) does **not** check `showMilkyWay`, `showConstellations`, `milkyWay`, or `constellations` changes. | Milky Way or constellation data changes won't trigger a repaint unless heading/pitch/time also changes simultaneously. |

#### F. Sensor Subscription Lifecycle in `Compass3DView` (LOW)

Both `ar_camera_view.dart` and `compass_3d_view.dart` independently create their own compass and accelerometer subscriptions. When `IndexedStack` keeps both alive simultaneously, this means **double sensor subscriptions**, wasting battery and potentially causing jitter from conflicting smoothing states.

---

### 1.1.3 Recommended Fixes Summary

| ID | Fix | Priority | Effort |
|----|-----|----------|--------|
| A1 | Migrate all astronomy to C++ core + WASM compilation for web (see §1.3) | CRITICAL | HIGH |
| A2 | Until A1 is complete, port the full 10-perturbation moon model to Dart fallback and remove hardcoded solar/lunar times | HIGH | MEDIUM |
| B1 | Add Milky Way + constellation calculation to C++ engine (see §1.3) | HIGH | MEDIUM |
| C1 | Replace web AR projection with the same 3D ENU-basis matrix model used in Flutter | MEDIUM | MEDIUM |
| D1 | Show visual compass-unavailable indicator when no absolute heading source exists | LOW | LOW |
| E1 | Add all new state fields to `shouldRepaint` | LOW | TRIVIAL |
| F1 | Lift sensor management to a shared `SensorService` singleton (see §1.3) | MEDIUM | MEDIUM |

---

## 1.2 Sensor Smoothing — Eliminate Hand-Shake Vibration

### 1.2.1 Problem Statement

When the user holds the phone in their hand, natural micro-tremors (3-8 Hz oscillations of ±0.5°–2°) cause the projected Sun/Moon/Milky Way lines to **visibly vibrate**. When the phone is placed on a flat surface, the display is perfectly stable. This indicates the smoothing filter is insufficient for handheld jitter suppression.

### 1.2.2 Root Cause Analysis

**Current implementation** (in both `ar_camera_view.dart` and the web `ar_view.js`):

```
// Flutter: ar_camera_view.dart L183-L184
const double alpha = 0.18;
final newHeading = (_heading + dHeading * alpha + 360.0) % 360.0;

// Web: ar_view.js
// smoothingFactor = 0.18
this.heading = (this.heading + dHeading * this.smoothingFactor + 360) % 360;
```

This is a **single-pole Exponential Moving Average (EMA)** with α = 0.18. While simple and low-latency, it has the following weaknesses:

1. **Insufficient high-frequency rejection**: α = 0.18 at 50 FPS (20ms tick) gives a cutoff frequency of approximately `f_c = α / (2π × dt) ≈ 1.4 Hz`. Human hand tremor is typically 3-8 Hz, meaning significant tremor energy passes through the filter.
2. **No deadband on angular velocity**: The current 0.05° deadband (L179) only suppresses micro-tremors when the phone is stationary, not when the user is actively (slowly) panning.
3. **No separation between intentional motion and noise**: A slow pan (user rotating to find the sun) and a hand tremor both pass through the same filter.

### 1.2.3 Design: Multi-Stage Adaptive Smoothing Filter

```
┌──────────────┐    ┌────────────────┐    ┌──────────────────┐    ┌─────────────┐
│ Raw Sensor   │───▶│ Stage 1:       │───▶│ Stage 2:         │───▶│ Stage 3:    │
│ (50-100 Hz)  │    │ Jitter Gate    │    │ Adaptive EMA     │    │ Velocity    │
│              │    │ (Deadband +    │    │ (Dynamic alpha)  │    │ Damping     │
│              │    │  Spike Reject) │    │                  │    │             │
└──────────────┘    └────────────────┘    └──────────────────┘    └─────────────┘
```

#### Stage 1: Jitter Gate (Pre-filter)

```pseudo
function jitterGate(rawValue, prevRaw):
    delta = angularDifference(rawValue, prevRaw)
    
    // Spike rejection: discard implausible jumps (> 30°/frame)
    if abs(delta) > 30.0:
        return prevRaw  // sensor glitch, discard
    
    // Deadband: suppress micro-tremors below threshold
    // Adaptive: larger deadband when angular velocity is low (stationary hand)
    recentVelocity = getRecentAngularVelocity()  // rolling 200ms window
    deadband = lerp(0.3, 0.08, clamp(recentVelocity / 5.0, 0, 1))
    
    if abs(delta) < deadband:
        return prevRaw  // within noise floor, suppress
    
    return rawValue
```

**Rationale**: The adaptive deadband widens to 0.3° when the hand is nearly still (suppressing visible tremor) but narrows to 0.08° during intentional panning (preserving responsiveness).

#### Stage 2: Adaptive EMA (Frequency-Dependent Smoothing)

```pseudo
function adaptiveEMA(target, current, angularVelocity):
    // When moving slowly (< 2°/s): heavy smoothing to suppress tremor
    // When moving fast (> 15°/s): light smoothing for responsiveness
    speed = abs(angularVelocity)
    
    alphaMin = 0.06   // Heavy smoothing: ~0.5 Hz cutoff (tremor suppression)
    alphaMax = 0.25    // Light smoothing: ~2.0 Hz cutoff (fast response)
    velocityLow = 2.0  // °/s threshold for heavy smoothing
    velocityHigh = 15.0 // °/s threshold for light smoothing
    
    t = clamp((speed - velocityLow) / (velocityHigh - velocityLow), 0, 1)
    alpha = lerp(alphaMin, alphaMax, t)
    
    delta = shortestAngularDifference(target, current)
    return (current + delta * alpha) mod 360
```

**Key insight**: When the user is holding the phone still trying to read the AR overlay, `alpha` drops to 0.06 (~0.5 Hz cutoff), which virtually eliminates 3-8 Hz hand tremor. When the user actively sweeps the phone to find a celestial object, `alpha` rises to 0.25 for snappy tracking.

#### Stage 3: Velocity Damping (Overshoot Prevention)

```pseudo
function velocityDamp(smoothedValue, prevSmoothed, prevPrevSmoothed):
    velocity = angularDifference(smoothedValue, prevSmoothed)
    prevVelocity = angularDifference(prevSmoothed, prevPrevSmoothed)
    acceleration = velocity - prevVelocity
    
    // If decelerating (oscillating around target), apply extra damping
    if sign(velocity) != sign(prevVelocity):
        dampingFactor = 0.5  // Cut overshoot by half
        return prevSmoothed + velocity * dampingFactor
    
    return smoothedValue
```

### 1.2.4 Implementation Locations

| Platform | File | Lines to Modify | Change |
|----------|------|-----------------|--------|
| Flutter AR | `ar_camera_view.dart` | L121-L194 (`_initSensors`, smooth timer) | Replace single-EMA with 3-stage filter |
| Flutter Compass | `compass_3d_view.dart` | L72-L130 (same pattern) | Same replacement |
| Web AR | `ar_view.js` | L235-L246 (`updateOrientationSmoothly`) | Same replacement |
| Web AR | `ar_view.js` | L175-L233 (`handleOrientation`) | Add Stage 1 jitter gate to raw sensor intake |

### 1.2.5 Tuning Parameters (Configurable Constants)

| Parameter | Default | Description | Where Used |
|-----------|---------|-------------|------------|
| `DEADBAND_MIN` | 0.08° | Minimum angular deadband (during fast motion) | Stage 1 |
| `DEADBAND_MAX` | 0.30° | Maximum angular deadband (when stationary) | Stage 1 |
| `SPIKE_REJECT_THRESHOLD` | 30.0° | Max plausible angular change per frame | Stage 1 |
| `ALPHA_MIN` | 0.06 | EMA alpha for stationary hand | Stage 2 |
| `ALPHA_MAX` | 0.25 | EMA alpha for fast intentional motion | Stage 2 |
| `VELOCITY_LOW` | 2.0°/s | Speed below which max smoothing applies | Stage 2 |
| `VELOCITY_HIGH` | 15.0°/s | Speed above which min smoothing applies | Stage 2 |
| `OVERSHOOT_DAMP` | 0.5 | Deceleration damping factor | Stage 3 |

### 1.2.6 Validation Criteria

1. **Handheld stability test**: Hold the phone in one hand aiming at a fixed point. The projected Sun line should appear **visually stationary** (< 1 pixel of perceived jitter) at arm's length.
2. **Responsiveness test**: Sweep the phone 90° horizontally in 1 second. The AR overlay should track with < 200ms perceived latency.
3. **Fast direction change test**: Quickly snap the phone left then right. No visible overshoot or bounce-back should occur.

---

## 1.3 C++ Core Extraction — Shared Logic Refactoring

### 1.3.1 Current State Assessment

```
Currently "core logic" lives in:
┌──────────────────────────────────────────────────────────────┐
│ C++ (landscape_engine.cpp):                                  │
│   ✅ Sun position, Moon position, Moon phase                 │
│   ✅ Solar times, Lunar times, Trajectories                  │
│   ❌ Milky Way galactic plane                                │
│   ❌ Constellation RA/Dec→AzAlt                              │
│   ❌ Sensor smoothing filter                                 │
│   ❌ Photography tip logic                                   │
│   ❌ Meteor shower / comet calculations (not yet existing)   │
├──────────────────────────────────────────────────────────────┤
│ JavaScript (astronomy.js):                                   │
│   ✅ Sun position, Moon position, Moon phase (DUPLICATED)    │
│   ✅ Solar times, Lunar times, Trajectories (DUPLICATED)     │
│   ✅ Photography tips (DUPLICATED from C++)                  │
│   ❌ Milky Way, Constellations                               │
├──────────────────────────────────────────────────────────────┤
│ Dart (engine_ffi.dart):                                      │
│   ✅ Milky Way galactic plane (Dart-only)                    │
│   ✅ Constellation RA/Dec→AzAlt (Dart-only)                  │
│   ⚠️ Simplified fallback Sun/Moon (LOW ACCURACY)             │
│   ⚠️ Hardcoded fallback solar/lunar times (WRONG)            │
└──────────────────────────────────────────────────────────────┘
```

### 1.3.2 Target Architecture

```
┌─────────────────────────────────────────────────────┐
│            cpp_core/  (Single Source of Truth)       │
│  ┌───────────────────────────────────────────────┐   │
│  │ landscape_engine.hpp / .cpp                   │   │
│  │  • Sun / Moon position & trajectory           │   │
│  │  • Solar / Lunar times                        │   │
│  │  • Moon phase                                 │   │
│  │  • Milky Way galactic plane (NEW)             │   │
│  │  • Constellation RA/Dec→AzAlt (NEW)           │   │
│  │  • Meteor shower radiant calc (NEW - §2.2)    │   │
│  │  • Sensor smoothing filter (NEW - §1.2)       │   │
│  │  • Photography tips (MOVED from JS/Dart)      │   │
│  └───────────┬───────────────────┬───────────────┘   │
│              │                   │                    │
│  ┌───────────▼─────────┐  ┌─────▼──────────────┐    │
│  │ landscape_engine_c.h │  │ Emscripten WASM    │    │
│  │ (C ABI for FFI)      │  │ Build Target       │    │
│  └───────────┬──────────┘  └─────┬──────────────┘    │
└──────────────┼───────────────────┼───────────────────┘
               │                   │
    ┌──────────▼──────┐   ┌───────▼─────────────┐
    │ Flutter dart:ffi │   │ Web JS (ES Module   │
    │ (zero-copy)      │   │  wrapping WASM)     │
    │                  │   │                     │
    │ UI-ONLY code:    │   │ UI-ONLY code:       │
    │  • Camera widget │   │  • Canvas rendering │
    │  • CustomPainter │   │  • DOM manipulation │
    │  • Material 3 UI │   │  • CSS styling      │
    └──────────────────┘   └─────────────────────┘
```

### 1.3.3 New C++ Functions to Add

```cpp
// === New additions to landscape_engine.hpp ===

// --- Milky Way Galactic Plane ---
struct GalacticCorePosition {
    double azimuth;
    double altitude;
    bool is_above_horizon;
};

struct MilkyWayResult {
    GalacticCorePosition core;
    std::vector<TrajectoryPoint> plane_points;  // galactic equator arc
};

static MilkyWayResult calculate_milky_way(
    double jd, const Coordinates& loc, int step_degrees = 5
);

// --- Constellation Projection ---
struct StarPosition {
    double azimuth;
    double altitude;
    bool is_above_horizon;
};

static StarPosition ra_dec_to_horizontal(
    double ra_rad, double dec_rad, double jd, const Coordinates& loc
);

// --- Sensor Smoothing ---
struct SmoothedOrientation {
    double heading;   // degrees 0-360
    double pitch;     // degrees -90 to +90
    double roll;      // degrees -90 to +90
};

class SensorSmoother {
public:
    SensorSmoother();
    SmoothedOrientation update(double raw_heading, double raw_pitch, double raw_roll);
    void reset();
private:
    // 3-stage filter state (see §1.2)
    double prev_heading_, prev_pitch_, prev_roll_;
    double prev_velocity_h_, prev_velocity_p_, prev_velocity_r_;
    // ...ring buffer for velocity estimation...
};

// --- Meteor Shower Radiant (see §2.2) ---
struct MeteorShowerInfo {
    std::string name;
    double radiant_ra_deg;
    double radiant_dec_deg;
    double peak_zhr;  // Zenithal Hourly Rate
    int peak_month, peak_day;
    int active_start_month, active_start_day;
    int active_end_month, active_end_day;
    std::string parent_body;
};

struct MeteorShowerPosition {
    MeteorShowerInfo info;
    double radiant_azimuth;
    double radiant_altitude;
    bool is_radiant_above_horizon;
    bool is_currently_active;
    bool is_peak_today;
    double estimated_visible_rate; // adjusted for radiant altitude & moon
};

static std::vector<MeteorShowerPosition> calculate_meteor_showers(
    double jd, const Coordinates& loc, double moon_illumination
);
```

### 1.3.4 C ABI Extensions (landscape_engine_c.h)

For each new C++ function, a corresponding C ABI function must be added following the existing pattern. Key design rules:

1. **No `std::string` across ABI boundary** — use `const char*` or fixed-size `char[]` buffers.
2. **No `std::vector` across ABI boundary** — use output pointer + max_count pattern (like existing `landscape_calculate_sun_trajectory`).
3. **All structs must be POD with C-compatible types** (`int`, `double`, `char[]`).

### 1.3.5 WASM Compilation Strategy for Web

```bash
# Build with Emscripten for web deployment
emcc -std=c++17 -O2 \
  -s EXPORTED_FUNCTIONS='["_landscape_calculate_sun_position", ...]' \
  -s EXPORTED_RUNTIME_METHODS='["ccall","cwrap"]' \
  -s MODULARIZE=1 \
  -s EXPORT_NAME="LandscapeEngine" \
  -Icpp_core/include \
  cpp_core/src/landscape_engine.cpp \
  cpp_core/src/landscape_engine_c.cpp \
  -o web/js/engine/landscape_engine.js
```

The web app would then use the WASM module instead of `astronomy.js`:

```javascript
// web/js/engine/engine_wasm_bridge.js
import LandscapeEngineModule from './landscape_engine.js';

let engine = null;

export async function initEngine() {
    engine = await LandscapeEngineModule();
}

export function calculateSunPosition(year, month, day, hour, minute, second, utcOffset, lat, lon) {
    // Returns CCelestialPosition via cwrap
    return engine.ccall('landscape_calculate_sun_position', ...);
}
```

### 1.3.6 Elimination of `astronomy.js` — Migration Plan

| Phase | Action | Validation |
|-------|--------|------------|
| Phase 1 | Compile C++ to WASM, create `engine_wasm_bridge.js` with identical API surface to `AstronomyEngine` | Parity tests: compare WASM output vs current JS output for 100+ test cases |
| Phase 2 | Modify `app.js` imports to use WASM bridge instead of `astronomy.js` | All existing web tests pass |
| Phase 3 | Add Milky Way + constellation support to C++ core | Flutter FFI bridge updated, web WASM bridge updated |
| Phase 4 | Remove `astronomy.js` and Dart fallback algorithms entirely | `engine_ffi.dart` becomes a thin FFI wrapper with no fallback code |

### 1.3.7 Shared Sensor Service (Flutter)

```dart
/// Singleton service managing all device sensor subscriptions.
/// Eliminates double-subscription problem between ARCameraView and Compass3DView.
class SensorService {
  static final SensorService _instance = SensorService._();
  factory SensorService() => _instance;
  SensorService._();

  // Public observables
  ValueNotifier<double> heading = ValueNotifier(0.0);
  ValueNotifier<double> pitch = ValueNotifier(0.0);
  ValueNotifier<double> roll = ValueNotifier(0.0);

  // Internal: single compass + accelerometer subscription
  StreamSubscription? _compassSub;
  StreamSubscription? _accelSub;
  Timer? _smoothTimer;
  // SensorSmoother from C++ via FFI (or Dart port)
  
  void start() { /* subscribe once */ }
  void stop() { /* cancel all */ }
}
```

Both `ARCameraView` and `Compass3DView` would listen to `SensorService().heading` instead of creating their own subscriptions.

---

## 1.4 Feature Gating — Configurable Enable/Disable/Paywall

### 1.4.1 Design Goals

1. **Each AR layer** (Sun, Moon, Milky Way, Constellations, Meteor Showers, Comets) and **each tool** (FOV Calculator, Focus Stack Calculator, etc.) must be independently toggleable.
2. Current state: **offline configuration** (JSON file or hardcoded defaults).
3. Future state: **server-side remote configuration** (Firebase Remote Config, REST API, or custom backend) with purchase/unlock capability.
4. The architecture must support the transition from offline→online without structural refactoring.

### 1.4.2 Feature Registry Data Model

```json
{
  "schema_version": 1,
  "features": {
    "sun_tracking": {
      "id": "sun_tracking",
      "display_name_key": "feature_sun_tracking",
      "category": "celestial",
      "state": "enabled",
      "tier": "free",
      "icon": "☀️"
    },
    "moon_tracking": {
      "id": "moon_tracking",
      "display_name_key": "feature_moon_tracking",
      "category": "celestial",
      "state": "enabled",
      "tier": "free",
      "icon": "🌙"
    },
    "milky_way": {
      "id": "milky_way",
      "display_name_key": "feature_milky_way",
      "category": "celestial",
      "state": "enabled",
      "tier": "free",
      "icon": "🌌"
    },
    "constellations": {
      "id": "constellations",
      "display_name_key": "feature_constellations",
      "category": "celestial",
      "state": "enabled",
      "tier": "free",
      "icon": "✨"
    },
    "meteor_showers": {
      "id": "meteor_showers",
      "display_name_key": "feature_meteor_showers",
      "category": "celestial",
      "state": "enabled",
      "tier": "free",
      "icon": "☄️"
    },
    "comets": {
      "id": "comets",
      "display_name_key": "feature_comets",
      "category": "celestial",
      "state": "enabled",
      "tier": "free",
      "icon": "💫"
    },
    "fov_calculator": {
      "id": "fov_calculator",
      "display_name_key": "feature_fov_calculator",
      "category": "tools",
      "state": "enabled",
      "tier": "free",
      "icon": "📐"
    },
    "focus_stack_calculator": {
      "id": "focus_stack_calculator",
      "display_name_key": "feature_focus_stack_calculator",
      "category": "tools",
      "state": "enabled",
      "tier": "free",
      "icon": "🔍"
    }
  }
}
```

**Feature states**:
- `"enabled"` — Feature is fully available.
- `"disabled"` — Feature is hidden (admin disabled, or not yet released).
- `"locked"` — Feature is visible but requires purchase/unlock.
- `"trial"` — Feature available with limited uses (e.g., 3 free calculations).

**Tier values** (for future monetization):
- `"free"` — Always available.
- `"pro"` — Requires Pro purchase/subscription.
- `"premium"` — Requires Premium tier.

### 1.4.3 FeatureGateService Architecture

```
┌────────────────────────────────────────────────┐
│              FeatureGateService                 │
│                                                 │
│  ┌─────────────────────────────────────────┐    │
│  │ ConfigSource (Strategy Pattern)          │    │
│  │  ├─ OfflineJsonConfigSource             │    │  ◄── Phase 1 (now)
│  │  ├─ FirebaseRemoteConfigSource          │    │  ◄── Phase 2 (future)
│  │  └─ RestApiConfigSource                 │    │  ◄── Phase 2 alt
│  └─────────────┬───────────────────────────┘    │
│                │                                 │
│  ┌─────────────▼───────────────────────────┐    │
│  │ PurchaseManager (Strategy Pattern)       │    │
│  │  ├─ NoOpPurchaseManager                 │    │  ◄── Phase 1 (now)
│  │  ├─ RevenueCatPurchaseManager           │    │  ◄── Phase 2
│  │  └─ GooglePlayBillingPurchaseManager    │    │  ◄── Phase 2 alt
│  └─────────────┬───────────────────────────┘    │
│                │                                 │
│  ┌─────────────▼───────────────────────────┐    │
│  │ Feature State Cache                      │    │
│  │  Map<String, FeatureState>               │    │
│  │  • isEnabled(featureId) → bool           │    │
│  │  • isLocked(featureId) → bool            │    │
│  │  • getFeature(featureId) → FeatureConfig │    │
│  │  • getAllByCategory(cat) → List           │    │
│  └─────────────────────────────────────────┘    │
└────────────────────────────────────────────────┘
```

### 1.4.4 Dart Implementation Sketch

```dart
abstract class FeatureConfigSource {
  Future<Map<String, FeatureConfig>> loadConfig();
}

class OfflineJsonConfigSource implements FeatureConfigSource {
  @override
  Future<Map<String, FeatureConfig>> loadConfig() async {
    final jsonStr = await rootBundle.loadString('assets/feature_config.json');
    final data = jsonDecode(jsonStr);
    // parse and return Map<String, FeatureConfig>
  }
}

// Future: Firebase Remote Config source
class FirebaseRemoteConfigSource implements FeatureConfigSource {
  @override
  Future<Map<String, FeatureConfig>> loadConfig() async {
    // await FirebaseRemoteConfig.instance.fetchAndActivate();
    // parse remote config values into FeatureConfig map
  }
}

class FeatureGateService {
  static final FeatureGateService _instance = FeatureGateService._();
  factory FeatureGateService() => _instance;
  FeatureGateService._();

  late FeatureConfigSource _source;
  final Map<String, FeatureConfig> _features = {};

  Future<void> initialize({FeatureConfigSource? source}) async {
    _source = source ?? OfflineJsonConfigSource();
    _features.addAll(await _source.loadConfig());
  }

  bool isEnabled(String featureId) {
    final f = _features[featureId];
    if (f == null) return false;
    return f.state == FeatureState.enabled;
  }

  bool isLocked(String featureId) {
    final f = _features[featureId];
    if (f == null) return false;
    return f.state == FeatureState.locked;
  }

  FeatureConfig? getFeature(String featureId) => _features[featureId];
  
  List<FeatureConfig> getByCategory(String category) =>
      _features.values.where((f) => f.category == category).toList();
}
```

### 1.4.5 UI Integration Pattern

```dart
// In filter bar or menu, use FeatureGateService to control visibility:
if (FeatureGateService().isEnabled('meteor_showers')) {
  _buildFilterPill(label: "☄️ Meteors", ...);
} else if (FeatureGateService().isLocked('meteor_showers')) {
  _buildLockedFilterPill(label: "☄️ Meteors 🔒", onTap: _showPurchaseDialog);
}
// If disabled, simply don't render the pill at all.
```

For web:
```javascript
// web equivalent
class FeatureGate {
    constructor() { this.features = {}; }
    async init() {
        const resp = await fetch('./feature_config.json');
        const data = await resp.json();
        this.features = data.features;
    }
    isEnabled(id) { return this.features[id]?.state === 'enabled'; }
    isLocked(id) { return this.features[id]?.state === 'locked'; }
}
```

### 1.4.6 Files to Create / Modify

| File | Action |
|------|--------|
| `mobile_app/assets/feature_config.json` | CREATE — Default offline config |
| `mobile_app/lib/services/feature_gate_service.dart` | CREATE — Service class |
| `mobile_app/lib/main.dart` | MODIFY — Initialize `FeatureGateService` in `main()`, wrap filter pills with gate checks |
| `mobile_app/lib/views/ar_camera_view.dart` | MODIFY — Gate celestial layers |
| `web/feature_config.json` | CREATE — Web equivalent |
| `web/js/ui/feature_gate.js` | CREATE — JS service class |
| `web/js/ui/app.js` | MODIFY — Load feature config, gate UI elements |

---

## 1.5 Internationalization (i18n) — 5-Language Support

### 1.5.1 Target Languages

| Language | Code | Script | Notes |
|----------|------|--------|-------|
| English | `en` | Latin | Default / fallback |
| Traditional Chinese | `zh-TW` | CJK (繁體) | Taiwan, Hong Kong |
| Simplified Chinese | `zh-CN` | CJK (简体) | Mainland China |
| Vietnamese | `vi` | Latin (diacritics) | Extended Latin with tonal marks (ă, ơ, ư, etc.) |
| Japanese | `ja` | CJK (Hiragana/Katakana/Kanji) | Mixed script |

### 1.5.2 What Needs Translation

| Category | Examples | Count (est.) |
|----------|----------|--------------|
| Navigation & Labels | "AR Sky View", "Ephemeris", "3D Compass", "Filter:", "Today" | ~30 |
| Celestial Names | "Sun", "Moon", "Milky Way Core", "New Moon", "Waxing Crescent" | ~20 |
| Time Labels | "Sunrise", "Sunset", "Golden Hour", "Blue Hour", "Civil Twilight" | ~20 |
| Photography Tips | "Prime Golden Hour: Warm directional amber light..." | ~6 (long strings) |
| Feature Names | "FOV Calculator", "Focus Stack", "Meteor Showers" | ~15 |
| Constellation Names | "Orion (The Hunter)", "Ursa Major (Great Bear)" | ~20 |
| Units & Formats | "hrs", "days", "Alt", "Az", "°" | ~10 |
| Errors & Alerts | "GPS error", "Camera access denied" | ~8 |
| **Total** | | **~130 string keys** |

### 1.5.3 Flutter i18n Architecture (ARB + gen-l10n)

```
mobile_app/
├── lib/
│   ├── l10n/
│   │   ├── app_en.arb           ← English (source)
│   │   ├── app_zh_TW.arb        ← Traditional Chinese
│   │   ├── app_zh_CN.arb        ← Simplified Chinese
│   │   ├── app_vi.arb           ← Vietnamese
│   │   └── app_ja.arb           ← Japanese
│   └── generated/
│       └── app_localizations.dart  ← auto-generated by flutter gen-l10n
```

**pubspec.yaml additions**:
```yaml
flutter:
  generate: true

dependencies:
  flutter_localizations:
    sdk: flutter
  intl: any
```

**l10n.yaml** (at `mobile_app/` root):
```yaml
arb-dir: lib/l10n
template-arb-file: app_en.arb
output-localization-file: app_localizations.dart
```

**ARB format example** (`app_en.arb`):
```json
{
  "@@locale": "en",
  "appTitle": "LandscapeHelper",
  "navArSky": "AR Sky View",
  "navEphemeris": "Ephemeris",
  "nav3dCompass": "3D Compass",
  "filterBoth": "Both",
  "filterSun": "Sun",
  "filterMoon": "Moon",
  "filterMilkyWay": "Milky Way",
  "filterStars": "Stars ({count})",
  "@filterStars": {
    "placeholders": { "count": { "type": "int" } }
  },
  "sunrise": "Sunrise",
  "sunset": "Sunset",
  "goldenHourMorning": "Golden Hour (Morning)",
  "moonPhaseNewMoon": "New Moon",
  "moonPhaseFullMoon": "Full Moon",
  "photoTipGoldenHour": "✨ Prime Golden Hour: Warm directional amber light with long cinematic shadows.",
  "daysUnit": "days",
  "hoursUnit": "hrs",
  "gpsError": "GPS error: {message}",
  "@gpsError": {
    "placeholders": { "message": { "type": "String" } }
  }
}
```

**Vietnamese example** (`app_vi.arb`):
```json
{
  "@@locale": "vi",
  "appTitle": "LandscapeHelper",
  "navArSky": "AR Bầu trời",
  "navEphemeris": "Lịch thiên văn",
  "nav3dCompass": "La bàn 3D",
  "filterSun": "Mặt trời",
  "filterMoon": "Mặt trăng",
  "filterMilkyWay": "Dải Ngân Hà",
  "sunrise": "Bình minh",
  "sunset": "Hoàng hôn",
  "goldenHourMorning": "Giờ vàng (Sáng)",
  "moonPhaseNewMoon": "Trăng non",
  "moonPhaseFullMoon": "Trăng tròn"
}
```

### 1.5.4 Usage in Dart Code

```dart
// Before (hardcoded English):
const Text("AR Sky View", style: TextStyle(...));

// After (localized):
Text(AppLocalizations.of(context)!.navArSky, style: TextStyle(...));
```

### 1.5.5 Web i18n Architecture

For the web PWA, use a lightweight JSON-based approach:

```
web/
├── i18n/
│   ├── en.json
│   ├── zh-TW.json
│   ├── zh-CN.json
│   ├── vi.json
│   └── ja.json
├── js/
│   └── ui/
│       └── i18n.js     ← Localization loader module
```

**i18n.js**:
```javascript
export class I18n {
    constructor() { this.strings = {}; this.locale = 'en'; }
    
    async init(locale) {
        this.locale = locale || navigator.language?.split('-')[0] || 'en';
        // Map browser locale to our supported codes
        const localeMap = {
            'en': 'en', 'zh': 'zh-TW', 'vi': 'vi', 'ja': 'ja'
        };
        const resolvedLocale = localeMap[this.locale] || 'en';
        
        try {
            const resp = await fetch(`./i18n/${resolvedLocale}.json`);
            this.strings = await resp.json();
        } catch (e) {
            // Fallback to English
            const resp = await fetch('./i18n/en.json');
            this.strings = await resp.json();
        }
    }
    
    t(key, params = {}) {
        let s = this.strings[key] || key;
        for (const [k, v] of Object.entries(params)) {
            s = s.replace(`{${k}}`, v);
        }
        return s;
    }
}
```

### 1.5.6 Key Implementation Notes

1. **Moon phase names** must be translated because they appear in the AR overlay labels.
2. **Photography tips** are full sentences — each must be translated as complete prose, not word-by-word.
3. **Constellation names** should show both the **Latin/IAU name** and a localized common name (e.g., `"オリオン座 (Orion)"`).
4. **Number/time formatting**: Use `Intl` package (Dart) and `Intl.NumberFormat` / `Intl.DateTimeFormat` (JS) for locale-aware number and time formatting.
5. **CJK font handling**: The app already uses Inter/system-ui which has good CJK fallback, but consider explicitly declaring CJK font families for better rendering.
6. **Right-to-left (RTL)**: Not needed for the 5 target languages — all are LTR.

### 1.5.7 Files to Create / Modify

| File | Action |
|------|--------|
| `mobile_app/lib/l10n/app_en.arb` | CREATE |
| `mobile_app/lib/l10n/app_zh_TW.arb` | CREATE |
| `mobile_app/lib/l10n/app_zh_CN.arb` | CREATE |
| `mobile_app/lib/l10n/app_vi.arb` | CREATE |
| `mobile_app/lib/l10n/app_ja.arb` | CREATE |
| `mobile_app/l10n.yaml` | CREATE |
| `mobile_app/pubspec.yaml` | MODIFY — add flutter_localizations, intl, generate: true |
| `mobile_app/lib/main.dart` | MODIFY — add `localizationsDelegates`, `supportedLocales`, language picker |
| All Dart view files | MODIFY — replace hardcoded strings with `AppLocalizations.of(context)!.xxx` |
| `web/i18n/*.json` (5 files) | CREATE |
| `web/js/ui/i18n.js` | CREATE |
| `web/js/ui/app.js` | MODIFY — initialize I18n, replace hardcoded strings |
| `web/index.html` | MODIFY — replace hardcoded text in HTML |

---

# Section 2: Advanced Functions

---

## 2.1 AR Compass & Milky Way Rendering on Hemisphere

### 2.1.1 AR Center Compass

**Goal**: Add a small, always-visible compass indicator at the center of the AR sphere view, showing cardinal direction and current heading degrees.

**UI/UX Description**:
- A translucent compass ring (diameter ~60px) at the exact center of the AR viewport.
- Shows a **North indicator needle** (red tick pointing to magnetic North relative to the camera's current heading).
- Displays the numeric heading (e.g., `"247° WSW"`) below the ring.
- The compass should **not** obstruct the existing reticle crosshair — it should be integrated into or replace the current reticle.

**Implementation location**:
- Flutter: `AROverlayPainter._drawReticle()` at line 1167 — replace/extend the simple crosshair with a compass ring.
- Web: `ARView.drawReticle()` — same change.

**Pseudo-code**:
```pseudo
function drawCompassReticle(canvas, center, heading):
    radius = 28
    // Outer compass ring
    drawCircle(center, radius, strokeColor=white30, strokeWidth=1.5)
    
    // North indicator (rotated by -heading so it always points to true North)
    northAngle = -heading * DEG2RAD  // in screen-space rotation
    northX = center.x + sin(northAngle) * (radius - 4)
    northY = center.y - cos(northAngle) * (radius - 4)
    drawTriangle(northX, northY, size=6, fillColor=red, rotation=northAngle)
    
    // Cardinal labels at ring edge (N, E, S, W) rotated by -heading
    for each cardinal (label, bearingDeg):
        angle = (bearingDeg - heading) * DEG2RAD
        labelX = center.x + sin(angle) * (radius + 10)
        labelY = center.y - cos(angle) * (radius + 10)
        drawText(label, at: (labelX, labelY), fontSize=8)
    
    // Crosshair ticks (keeping existing)
    drawTick(center, direction=left, length=6)
    drawTick(center, direction=right, length=6)
    drawTick(center, direction=up, length=6)
    drawTick(center, direction=down, length=6)
    
    // Heading readout
    drawText(f"{heading.round()}°", at: center + (0, radius + 18), fontSize=10)
```

### 2.1.2 Faded Milky Way Demonstration on AR Horizon

**Goal**: Instead of showing only the Milky Way plane as a thin line, render a **faded, wide band** that suggests the visual appearance of the Milky Way as a glowing nebulous arch across the sky.

**UI/UX Description**:
- The Milky Way band should be rendered as a **semi-transparent gradient ribbon** (width ~20-30° of sky) along the galactic equator.
- The band should be brighter near the **galactic center** (Sagittarius) and dimmer at the anti-center.
- Opacity should be low enough (15-25% max) to not obscure the camera feed or other AR elements.
- Use a purple-to-blue gradient matching the existing `Color(0xFFA855F7)` palette.

**Implementation approach**:

Currently, `_drawMilkyWayArch` in `ar_camera_view.dart` L735-L771 draws line segments between galactic plane points. The upgrade:

```pseudo
function drawMilkyWayBand(canvas, size, planePoints, corePosition):
    // For each segment of the galactic plane arc:
    for i in range(len(planePoints) - 1):
        pt1 = project(planePoints[i].azimuth, planePoints[i].altitude)
        pt2 = project(planePoints[i+1].azimuth, planePoints[i+1].altitude)
        if pt1 == null or pt2 == null: continue
        if distance(pt1, pt2) > screenWidth * 0.5: continue  // wrap guard
        
        // Calculate segment direction perpendicular
        segDir = normalize(pt2 - pt1)
        perpDir = rotate90(segDir)
        
        // Band half-width in pixels (corresponds to ~12° of sky)
        halfWidth = fovToPixels(12.0, size)
        
        // Brightness factor: stronger near galactic center
        distToCore = angularDistance(planePoints[i], corePosition)
        brightnessScale = lerp(0.25, 0.08, clamp(distToCore / 90.0, 0, 1))
        
        // Draw gradient quad (trapezoid)
        drawGradientQuad(
            corners: [
                pt1 + perpDir * halfWidth,
                pt2 + perpDir * halfWidth,
                pt2 - perpDir * halfWidth,
                pt1 - perpDir * halfWidth,
            ],
            gradient: centerToEdgeFade(
                centerColor = rgba(168, 85, 247, brightnessScale),
                edgeColor = rgba(168, 85, 247, 0.0)
            )
        )
    
    // Overlay the existing spine line on top
    drawMilkyWaySpineLine(...)  // existing thin line
    drawGalacticCore(...)       // existing core marker
```

### 2.1.3 Milky Way & Constellations on Hemisphere Page

**Goal**: The `Compass3DView` (hemisphere page, 3rd tab) should also display Milky Way band and constellation data — currently it only exists in the AR Camera View.

**Current state**: `Compass3DView` already receives `milkyWay` and `constellations` as widget parameters (L13-L19) and the painter `Compass3DSphere` renders them. **Verify** that the `Compass3DSphere` painter's `_drawMilkyWay` and `_drawConstellations` methods work correctly with the hemisphere projection. The hemisphere projection differs from the AR projection — it uses an azimuthal orthographic projection from the zenith looking down.

**Action items**:
1. Verify that `Compass3DSphere` (inside `compass_3d_view.dart`) correctly renders Milky Way and constellation data on the hemisphere.
2. If missing, port the `_drawMilkyWayArch` and `_drawConstellations` methods from `AROverlayPainter` to `Compass3DSphere`, adapting the projection from 3D pinhole to azimuthal orthographic.
3. Web PWA (`drawSolarDial` in `app.js`): Currently only renders Sun/Moon trajectories on the 2D dial. **Add** Milky Way galactic equator line and constellation markers to the dial view once the WASM migration (§1.3) provides these calculations to the web client.

---

## 2.2 Meteor Shower & Comet Tracking

### 2.2.1 Data Architecture

```
┌────────────────────────────────────────────────┐
│           Data Sources                          │
│                                                 │
│  ┌──────────────────────────────────────────┐   │
│  │ Embedded Catalog (Offline)                │   │
│  │  • 12 major annual meteor showers         │   │
│  │  • Static RA/Dec radiants (J2000)         │   │
│  │  • Peak dates, ZHR, parent bodies         │   │
│  │  • Ships with app, always available       │   │
│  └──────────────────────────────────────────┘   │
│                                                 │
│  ┌──────────────────────────────────────────┐   │
│  │ Online API Fetch (When Available)         │   │
│  │  • IMCCE / IAU Meteor Data Center         │   │
│  │  • Minor Planet Center comet orbital      │   │
│  │    elements (for bright comets)            │   │
│  │  • NASA JPL Horizons ephemeris API        │   │
│  └──────────────────────────────────────────┘   │
│                                                 │
│  ┌──────────────────────────────────────────┐   │
│  │ Local Cache (SQLite / Hive / IndexedDB)   │   │
│  │  • Cached API responses with TTL          │   │
│  │  • Survives app restarts                  │   │
│  │  • Falls back to embedded catalog when    │   │
│  │    cache is stale + offline               │   │
│  └──────────────────────────────────────────┘   │
└────────────────────────────────────────────────┘
```

### 2.2.2 Embedded Meteor Shower Catalog

The following 12 major showers should be hardcoded as a static catalog:

| Shower | Peak Date | Radiant RA (J2000) | Radiant Dec (J2000) | ZHR | Parent Body |
|--------|-----------|--------------------|--------------------|-----|-------------|
| Quadrantids | Jan 3-4 | 15h 18m | +49.7° | 120 | 2003 EH1 |
| Lyrids | Apr 22-23 | 18h 04m | +33.3° | 18 | C/1861 G1 Thatcher |
| Eta Aquariids | May 6-7 | 22h 32m | -01.0° | 50 | 1P/Halley |
| Southern Delta Aquariids | Jul 30 | 22h 40m | -16.3° | 25 | 96P/Machholz |
| Perseids | Aug 12-13 | 03h 13m | +58.0° | 100 | 109P/Swift-Tuttle |
| Draconids | Oct 8-9 | 17h 28m | +54.0° | Variable | 21P/Giacobini-Zinner |
| Orionids | Oct 21-22 | 06h 20m | +15.6° | 20 | 1P/Halley |
| Taurids (South) | Nov 5 | 03h 28m | +14.0° | 5 | 2P/Encke |
| Taurids (North) | Nov 12 | 03h 52m | +22.0° | 5 | 2P/Encke |
| Leonids | Nov 17-18 | 10h 12m | +21.6° | 15 | 55P/Tempel-Tuttle |
| Geminids | Dec 13-14 | 07h 28m | +32.2° | 150 | 3200 Phaethon |
| Ursids | Dec 22-23 | 14h 28m | +75.9° | 10 | 8P/Tuttle |

### 2.2.3 Meteor Shower Radiant Calculation

```pseudo
function calculateMeteorShowerRadiant(shower, jd, location, moonIllumination):
    // 1. Convert radiant J2000 RA/Dec to current-epoch AzAlt
    radiantAzAlt = raDecToHorizontal(shower.ra, shower.dec, jd, location)
    
    // 2. Determine if shower is currently active
    dayOfYear = getDayOfYear(jd)
    isActive = dayOfYear >= shower.activeStartDOY and dayOfYear <= shower.activeEndDOY
    isPeak = abs(dayOfYear - shower.peakDOY) <= 1
    
    // 3. Estimate visible hourly rate
    // ZHR is the rate at zenith. Actual rate depends on radiant altitude:
    // Rate = ZHR * sin(radiantAltitude) * moonDarknessFactor
    if radiantAzAlt.altitude > 0:
        moonFactor = 1.0 - (moonIllumination * 0.8)  // bright moon reduces rate
        visibleRate = shower.zhr * sin(radiantAzAlt.altitude * DEG2RAD) * moonFactor
    else:
        visibleRate = 0  // radiant below horizon → no visible meteors
    
    return MeteorShowerPosition {
        info: shower,
        radiantAzimuth: radiantAzAlt.azimuth,
        radiantAltitude: radiantAzAlt.altitude,
        isRadiantAboveHorizon: radiantAzAlt.altitude > 0,
        isCurrentlyActive: isActive,
        isPeakToday: isPeak,
        estimatedVisibleRate: visibleRate
    }
```

### 2.2.4 Comet Tracking

For comets, the data is inherently dynamic (new comets are discovered, orbits are updated). The approach:

1. **Online fetch**: Query JPL Horizons API or Minor Planet Center (MPC) for the ~5-10 brightest currently-visible comets.
2. **Keplerian orbital elements → position**: Using the fetched orbital elements (eccentricity, semi-major axis, inclination, perihelion date, etc.), compute the comet's RA/Dec at the current epoch, then convert to AzAlt.
3. **Cache**: Store fetched comet orbital elements in local storage (Hive for Flutter, IndexedDB for web). TTL = 7 days.

```pseudo
// Simplified Keplerian position calculation for a comet
function cometPosition(orbitalElements, jd, observerLocation):
    // Mean anomaly from perihelion passage time
    M = (jd - orbitalElements.perihelionJD) * (360.0 / orbitalElements.period)
    
    // Solve Kepler's equation for eccentric anomaly E
    E = solveKepler(M, orbitalElements.eccentricity)
    
    // True anomaly
    v = 2 * atan2(
        sqrt(1 + e) * sin(E/2),
        sqrt(1 - e) * cos(E/2)
    )
    
    // Heliocentric distance
    r = a * (1 - e * cos(E))
    
    // Convert heliocentric → geocentric → equatorial → horizontal
    // (Standard celestial mechanics transformation chain)
    raDecPosition = heliocentricToEquatorial(v, r, orbitalElements)
    return raDecToHorizontal(raDecPosition.ra, raDecPosition.dec, jd, observerLocation)
```

### 2.2.5 AR Rendering for Meteor Showers

**UI/UX Description for Meteor Radiant**:
- Show the radiant point as a small **starburst icon** (8-pointed star, pulsing glow animation) at its projected position in the AR sky.
- Label it with shower name and estimated hourly rate: `"☄️ Perseids  ~85/hr"`.
- Render 2-3 **short animated streaks** radiating outward from the radiant point every few seconds (simulating meteor trails) — purely cosmetic animation to help users understand the radiant concept.
- Color: warm yellow-orange `#F59E0B` for shower radiants.

**UI/UX Description for Comets**:
- Show comets as a **teardrop shape** (head + short tail pointing away from Sun) at their projected position.
- Label with comet designation and magnitude: `"💫 C/2024 S1  Mag 4.2"`.
- Color: icy teal `#06B6D4`.

### 2.2.6 Menu & Filter Integration

Add new filter pills following the existing pattern:

```dart
// In the filter bar (main.dart L425-L510 area)
_buildFilterPill(
  label: "☄️ Meteors",
  isSelected: _showMeteors,
  activeColor: const Color(0xFFF59E0B),
  onTap: () => setState(() => _showMeteors = !_showMeteors),
),
_buildFilterPill(
  label: "💫 Comets",
  isSelected: _showComets,
  activeColor: const Color(0xFF06B6D4),
  onTap: () => setState(() => _showComets = !_showComets),
),
```

### 2.2.7 Ephemeris Cards for Meteor Showers

On the "Ephemeris" tab (2nd tab), add a new card section:

```
┌────────────────────────────────────────────────┐
│  ☄️ Meteor Showers                              │
│                                                 │
│  Currently Active:                              │
│  ┌────────────────────────────────────────────┐ │
│  │ ☄️ Perseids                  Peak: Aug 12  │ │
│  │    Radiant: Alt +42° Az 035° NE            │ │
│  │    ZHR: 100 | Est. visible: ~85/hr         │ │
│  │    Parent: 109P/Swift-Tuttle               │ │
│  │    Moon: 23% 🌒 (Excellent conditions)     │ │
│  └────────────────────────────────────────────┘ │
│                                                 │
│  Upcoming (next 60 days):                       │
│  ┌────────────────────────────────────────────┐ │
│  │ 🔜 Orionids        Oct 21 (in 19 days)    │ │
│  │ 🔜 Taurids (S)     Nov 5  (in 34 days)    │ │
│  └────────────────────────────────────────────┘ │
└────────────────────────────────────────────────┘
```

### 2.2.8 Caching Strategy

```
┌─────────────────────────────────────────────────┐
│  Data Lifecycle                                  │
│                                                  │
│  App Launch ──┬── Has Internet? ──Yes──▶ Fetch   │
│               │                         │        │
│               │                    ┌────▼────┐   │
│               │                    │ Update   │   │
│               │                    │ Cache    │   │
│               │                    └────┬────┘   │
│               │                         │        │
│               └── No Internet ───▶ Read Cache    │
│                                    │             │
│                               ┌────▼─────┐      │
│                               │ Cache     │      │
│                               │ expired?  │      │
│                               └───┬──┬───┘      │
│                              Yes  │  │ No        │
│                                   │  │           │
│                         ┌─────────▼┐ │           │
│                         │ Use      │ │           │
│                         │ Embedded │ ▼           │
│                         │ Catalog  │ Use Cache   │
│                         └──────────┘             │
└─────────────────────────────────────────────────┘
```

| Platform | Cache Technology | TTL |
|----------|-----------------|-----|
| Flutter | Hive or shared_preferences (JSON string for small data) | 7 days |
| Web PWA | IndexedDB or localStorage | 7 days |

---

## 2.3 Photographer & Hiker Utility Tools ("Field Kit")

### 2.3.1 Naming & UX Placement

**Recommended section name**: **"🧰 Field Kit"** (or **"🧰 Photo Tools"**)

**Rationale**: "Field Kit" evokes the idea of a portable toolbox a photographer/hiker carries into the wilderness. It's concise, memorable, and communicates that these are practical, utility tools rather than celestial data.

**UX placement**: Add as a **4th tab** in the bottom navigation bar:

```
┌──────────┬───────────┬────────────┬───────────┐
│ 📷 AR    │ 📊 Ephem  │ 🧭 Compass │ 🧰 Field  │
│   Sky    │   eris    │   3D       │   Kit     │
└──────────┴───────────┴────────────┴───────────┘
```

### 2.3.2 Brainstormed Tools for Target Audience

The target audience includes: landscape photographers, astrophotographers, hikers, campers, outdoor adventure planners.

#### Tool 1: 📐 FOV Calculator (Field of View)

**Purpose**: Calculate what the camera will see at a given focal length and sensor size.

**Inputs**:
- Sensor size (preset: APS-C, Full Frame, Micro 4/3, Medium Format, or custom W×H mm)
- Focal length (mm) — slider 8mm to 800mm
- Aspect ratio (3:2, 4:3, 16:9, 1:1)

**Outputs**:
- Horizontal FOV (degrees)
- Vertical FOV (degrees)
- Diagonal FOV (degrees)
- **AR overlay**: Optionally show a rectangle on the AR view representing the camera's field of view at the chosen focal length — extremely useful for planning compositions without changing lenses.

**Formula**:
```
FOV_horizontal = 2 × atan(sensorWidth / (2 × focalLength)) × (180/π)
FOV_vertical = 2 × atan(sensorHeight / (2 × focalLength)) × (180/π)
FOV_diagonal = 2 × atan(sqrt(W² + H²) / (2 × focalLength)) × (180/π)
```

**Sensor presets**:
| Name | Width (mm) | Height (mm) |
|------|-----------|-------------|
| Full Frame (35mm) | 36.0 | 24.0 |
| APS-C (Canon) | 22.3 | 14.9 |
| APS-C (Nikon/Sony/Fuji) | 23.5 | 15.6 |
| Micro 4/3 | 17.3 | 13.0 |
| Medium Format (Fuji GFX) | 43.8 | 32.9 |
| 1" (Sony RX100) | 13.2 | 8.8 |
| iPhone 15 Pro | 9.8 | 7.3 |

#### Tool 2: 🔍 Focus Stack Calculator

**Purpose**: Calculate the number of shots needed for a focus stack from near to far, and the focus distance for each shot.

**Inputs**:
- Focal length (mm)
- Aperture (f/stop): f/2.8, f/4, f/5.6, f/8, f/11, f/16, f/22
- Sensor size (preset from FOV calculator)
- Near focus distance (meters)
- Far focus distance (meters or ∞)
- Circle of confusion (auto-calculated from sensor, or manual override)

**Outputs**:
- Number of shots required
- Focus distance for each shot (table)
- Overlap factor between adjacent shots
- Hyperfocal distance

**Core formulas**:
```
CoC = sensorDiagonal / 1500  (standard approximation)
HyperfocalDistance = (f² / (N × CoC)) + f  (where f=focal length, N=f-number)
DOF_near = (s × HFD) / (HFD + s)  (where s=focus distance)
DOF_far = (s × HFD) / (HFD - s)
```

#### Tool 3: 🌟 Exposure Calculator (Night Sky / Astrophotography)

**Purpose**: Calculate the maximum exposure time before star trailing occurs ("500 Rule" / "NPF Rule").

**Inputs**:
- Focal length (mm)
- Sensor pixel pitch (µm) or megapixels + sensor size
- Declination of target (auto from AR pointing direction, or manual)

**Outputs**:
- Max exposure time (500 rule): `500 / focal_length`
- Max exposure time (NPF rule — more accurate):
  ```
  t_max = (35 × N + 30 × p) / (f × cos(δ))
  where N = aperture, p = pixel pitch (µm), f = focal length, δ = declination
  ```
- Suggested settings: ISO, aperture, and shutter speed combinations

#### Tool 4: 🔆 ND Filter Calculator

**Purpose**: Calculate the adjusted exposure time when using Neutral Density filters (common in landscape photography for waterfalls, clouds, etc.).

**Inputs**:
- Base shutter speed without filter (select from standard stops: 1/4000s to 30s)
- ND filter strength: ND2 (1 stop), ND4 (2 stops), ND8 (3 stops), ND64 (6 stops), ND1000 (10 stops), ND100000 (16.5 stops)
- Option to stack multiple filters

**Outputs**:
- Adjusted shutter speed
- Built-in countdown timer for long exposures (> 30s Bulb mode)

**Formula**:
```
adjusted_time = base_time × 2^(ND_stops)
```

#### Tool 5: 🏔️ Altitude & Sun Angle Calculator

**Purpose**: For hikers and campers, show when the sun will be blocked by terrain at a given elevation angle.

**Inputs**:
- Current GPS location (auto)
- Terrain elevation angle to the horizon (manual input or AR measurement by pointing at ridgeline)

**Outputs**:
- Effective sunrise/sunset times accounting for terrain obstruction
- "Last light on valley floor" time
- Shadow length predictions at given times

#### Tool 6: 📏 Apparent Size Calculator

**Purpose**: Calculate the apparent angular size of the Sun or Moon at a given focal length, useful for planning shots where the Moon appears large behind a landmark.

**Inputs**:
- Focal length (mm)
- Sensor size
- Current distance to Moon (auto from ephemeris)

**Outputs**:
- Angular diameter of Moon (arcminutes)
- Size of Moon in pixels on sensor
- Size of Moon in mm on sensor
- Required focal length to make Moon fill X% of frame

#### Tool 7: 🧭 Distance & Bearing Calculator

**Purpose**: Calculate the distance and compass bearing from current location to a target location.

**Inputs**:
- Current GPS (auto)
- Target coordinates (manual input, or pin on map)

**Outputs**:
- Great circle distance (km / miles)
- Compass bearing (degrees + cardinal)
- Elevation difference if elevation data available

#### Tool 8: 🌡️ Weather Summary (Requires Internet)

**Purpose**: Quick weather overview for shoot planning — primarily cloud cover and humidity (critical for astrophotography).

**Inputs**:
- Current or planned location GPS
- Date

**Outputs**:
- Cloud cover percentage (most critical for astro)
- Humidity
- Temperature
- Wind speed/direction
- "Astro seeing" quality estimate

### 2.3.3 Implementation Priority

| Priority | Tool | Audience | Complexity |
|----------|------|----------|------------|
| P0 (MVP) | 📐 FOV Calculator | All photographers | LOW |
| P0 (MVP) | 🔍 Focus Stack Calculator | Landscape photographers | MEDIUM |
| P1 | 🌟 Night Exposure Calculator | Astrophotographers | LOW |
| P1 | 🔆 ND Filter Calculator | Landscape photographers | LOW |
| P2 | 📏 Apparent Size Calculator | Moon/Sun photographers | LOW |
| P2 | 🏔️ Sun Angle & Terrain | Hikers, campers | MEDIUM |
| P3 | 🧭 Distance & Bearing | Hikers | LOW |
| P3 | 🌡️ Weather Summary | All (requires API) | MEDIUM |

### 2.3.4 UI/UX Design for Field Kit Tab

```
┌──────────────────────────────────────┐
│ 🧰 Field Kit                         │
│                                       │
│ ┌─── Photography ───────────────────┐ │
│ │ ┌─────────┐  ┌─────────────────┐  │ │
│ │ │  📐     │  │  🔍             │  │ │
│ │ │  FOV    │  │  Focus Stack    │  │ │
│ │ │  Calc   │  │  Calculator     │  │ │
│ │ └─────────┘  └─────────────────┘  │ │
│ │ ┌─────────┐  ┌─────────────────┐  │ │
│ │ │  🌟     │  │  🔆             │  │ │
│ │ │  Night  │  │  ND Filter      │  │ │
│ │ │  Expos  │  │  Calculator     │  │ │
│ │ └─────────┘  └─────────────────┘  │ │
│ │ ┌─────────┐                       │ │
│ │ │  📏     │                       │ │
│ │ │  Moon   │                       │ │
│ │ │  Size   │                       │ │
│ │ └─────────┘                       │ │
│ └───────────────────────────────────┘ │
│                                       │
│ ┌─── Outdoor ──────────────────────┐  │
│ │ ┌─────────┐  ┌─────────────────┐ │  │
│ │ │  🏔️     │  │  🧭             │ │  │
│ │ │  Sun &  │  │  Distance &     │ │  │
│ │ │  Terrain│  │  Bearing        │ │  │
│ │ └─────────┘  └─────────────────┘ │  │
│ │ ┌─────────┐                      │  │
│ │ │  🌡️     │                      │  │
│ │ │  Weather│                      │  │
│ │ └─────────┘                      │  │
│ └──────────────────────────────────┘  │
└───────────────────────────────────────┘
```

Each tool tile is a glassmorphic card that opens a dedicated full-screen calculation page when tapped.

### 2.3.5 Files to Create / Modify

| File | Action |
|------|--------|
| `mobile_app/lib/views/field_kit_view.dart` | CREATE — Grid of tool cards |
| `mobile_app/lib/views/tools/fov_calculator.dart` | CREATE — FOV tool page |
| `mobile_app/lib/views/tools/focus_stack_calculator.dart` | CREATE — Focus stack page |
| `mobile_app/lib/views/tools/night_exposure_calculator.dart` | CREATE — Night exposure page |
| `mobile_app/lib/views/tools/nd_filter_calculator.dart` | CREATE — ND filter page |
| `mobile_app/lib/views/tools/apparent_size_calculator.dart` | CREATE — Moon/Sun size page |
| `mobile_app/lib/views/tools/sun_terrain_calculator.dart` | CREATE — Terrain shadow page |
| `mobile_app/lib/views/tools/distance_bearing.dart` | CREATE — Distance & bearing page |
| `mobile_app/lib/main.dart` | MODIFY — Add 4th tab "Field Kit" to NavigationBar |
| `web/js/ui/field_kit.js` | CREATE — Web equivalent tools module |
| `web/index.html` | MODIFY — Add 4th tab and tool pages |

---

## Appendix A: Cross-Reference Map

| Design Section | Related Existing Files | New Files to Create |
|----------------|----------------------|---------------------|
| §1.1 Code Review | All source files | — |
| §1.2 Sensor Smoothing | `ar_camera_view.dart` L121-194, `compass_3d_view.dart` L72-130, `ar_view.js` L175-246 | `cpp_core/include/sensor_smoother.hpp`, `cpp_core/src/sensor_smoother.cpp` |
| §1.3 C++ Core | `landscape_engine.hpp/cpp`, `landscape_engine_c.h/cpp`, `astronomy.js`, `engine_ffi.dart` | WASM build script, `web/js/engine/engine_wasm_bridge.js` |
| §1.4 Feature Gating | `main.dart`, `app.js`, `ar_camera_view.dart` | `feature_config.json`, `feature_gate_service.dart`, `feature_gate.js` |
| §1.5 i18n | `main.dart`, `app.js`, all view files | `l10n/*.arb` (×5), `l10n.yaml`, `i18n/*.json` (×5), `i18n.js` |
| §2.1 AR Compass & MW | `ar_camera_view.dart` L735-811, L1167-1179, `compass_3d_view.dart` | — |
| §2.2 Meteor Showers | `engine_ffi.dart`, `landscape_engine.hpp/cpp` | `meteor_catalog.dart`, `comet_service.dart`, meteor C++ code |
| §2.3 Field Kit | `main.dart` | `field_kit_view.dart`, 7 tool pages, `field_kit.js` |

## Appendix B: Implementation Order Recommendation

```mermaid
gantt
    title Implementation Phases
    dateFormat  X
    axisFormat  Phase %s
    
    section Phase 1 - Foundation
    1.2 Sensor Smoothing          :p1a, 0, 2
    1.1-E1 Fix shouldRepaint      :p1b, 0, 1
    1.1-F1 Shared SensorService   :p1c, 1, 3
    
    section Phase 2 - Core Refactor
    1.3 C++ Milky Way plus Constellations :p2a, 2, 5
    1.3 WASM compilation            :p2b, 4, 7
    1.3 Eliminate astronomy.js      :p2c, 6, 8
    1.1-A2 Fix Dart fallbacks       :p2d, 2, 4
    1.1-C1 Fix web AR projection    :p2e, 3, 5
    
    section Phase 3 - Features
    1.4 Feature Gating              :p3a, 5, 7
    1.5 i18n                        :p3b, 5, 8
    2.1 AR Compass plus MW band     :p3c, 7, 9
    
    section Phase 4 - Advanced
    2.2 Meteor Showers              :p4a, 8, 11
    2.2 Comet Tracking              :p4b, 10, 13
    2.3 Field Kit P0 tools          :p4c, 8, 11
    2.3 Field Kit P1 tools          :p4d, 11, 13
    2.3 Field Kit P2 and P3 tools   :p4e, 13, 15
```

---

*End of Advanced Functions Design Document*
