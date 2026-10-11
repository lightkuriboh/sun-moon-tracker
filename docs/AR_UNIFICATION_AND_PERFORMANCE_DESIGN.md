# AR Line Accuracy (Web) & AR Performance (Native) — Analysis and Design

> **Status:** Design document. **No production code was changed** — only evidence scripts were added under [`docs/evidence/`](evidence/).
> **Audience:** (a) the project owner, (b) a reviewer who will cross-check the reasoning, (c) a smaller LLM that will implement it via [`AR_IMPLEMENTATION_PLAN.md`](AR_IMPLEMENTATION_PLAN.md).
> **Date of analysis:** 2026-10-11 · **Repo state:** clean working tree, HEAD after commit `5d327b4`.

---

## 0. TL;DR (read this first)

| # | Question | Answer in one paragraph |
|---|---|---|
| 1 | Why are the Sun/Moon lines wrong and moving wildly in the PWA on iOS and Android, but fine in the native apps? | **The shared `cpp_core` is not involved.** I proved that the web's JS astronomy engine produces numbers identical to `cpp_core` (Section 3.1). The difference lives in the *device-pose layer* that sits above astronomy, which is re-implemented separately on each platform. **A confirmed defect (W1):** commit `5d327b4` negated the W3C `alpha` angle in [`quat.js`](../web/js/ar/quat.js), which **mirrors the compass heading** (East↔West, pan direction inverted) on every code path that uses `deviceorientation` Euler angles: **iOS Safari entirely**, and Android whenever Chrome falls back from `AbsoluteOrientationSensor`. On iOS the compass-correction filter then fights the gyro forever (my simulation: after 6 s of a 20°/s pan the truth is 210° but the app shows 331°). The unit tests were rewritten in the same commit to encode the wrong convention, so they stay green. Several smaller web defects (declination error up to ~4°, adaptive smoothing never adapting on Android, grid lines sampled relative to heading so dashes "crawl", `SkySphere` not actually wired in) add noise. For Android I could **not** find a second, independent root cause by static analysis; Section 4.3 lists the remaining hypotheses and a device protocol that settles it in 10 minutes. |
| 2 | Why is native slow, while the PWA is smooth? | Not one cause but a stack of them, all verified by reading code: (i) `accelerometerEventStream()` is called with the plugin default of **200 ms (≈5 Hz)**; (ii) a 3-stage filter + two dead-bands add 80–330 ms of lag on top; (iii) the pose is produced by a 50 Hz `Timer`, not by vsync (beat against 60/120 Hz displays = uneven cadence); (iv) every tick calls `setState` and rebuilds the whole AR widget tree; (v) every frame issues **≈2,600 individual `drawLine` calls** (≈770 with a blur mask filter), allocating three objects per segment, plus dozens of `TextPainter.layout()` calls; (vi) a second, heavy painter (mini 3D compass) has `shouldRepaint => true` and is repainted at the same rate; (vii) `IndexedStack` keeps the AR tab, its camera and its sensor listeners alive and rebuilding while another tab is shown. |
| 2b | Is "draw a static sphere, project it, refresh every 5–10 min" optimal? | **Right idea for geometry, too coarse for the live markers.** The 24 h Sun/Moon curves, horizon, rings and compass tape are *static for a given (date, location)* — cache them (the code already tries to). But the "now" markers move 0.25°/min: a 5 min refresh = 1.25° error and 10 min = 2.5°, i.e. 2–5 Sun diameters — visible when you compare with the real Sun. Refresh markers every ≤ 10–30 s (costs 2 FFI calls). The real performance win is *not* the refresh interval — it is how the cached geometry is **projected and drawn each frame** (batched, zero-allocation, no blur). See Section 6. |

**Recommended order of work** (details in the implementation plan): `WEB-1` one-line sign fix + corrected tests → `NAT-1/2/3` native quick wins (sampling rate, tab lifecycle, no `setState` per tick) → `NAT-4` batched renderer → `GEO-1` real WMM declination in `cpp_core` → shared golden vectors → optional native quaternion sensor plugin.

---

## 1. Scope, method, and evidence levels

**What I did**

1. Read the full AR path on both platforms: `web/js/ar/*`, `web/js/ui/app.js`, `web/js/engine/{astronomy,declination}.js`, `mobile_app/lib/{views/ar_camera_view.dart, services/sensor_service.dart, services/sky_sphere_service.dart, main.dart}`, `cpp_core/{include,src}`, the plugin sources of `flutter_compass 0.8.1` and `sensors_plus 7.1.x` in the local pub cache, and the git history of the AR files.
2. **Executed** experiments (scripts committed in [`docs/evidence/`](evidence/)): analytic-oracle tests of the orientation math, a sensor-stream simulation of the iOS path, a declination accuracy check, and a C++-vs-JS ephemeris parity check.
3. Did **not** run the apps on real phones. Anything that depends on real sensor behaviour is marked as a hypothesis.

**Evidence tags used throughout**

| Tag | Meaning |
|---|---|
| **[V]** | Verified by executing code in this repo (script and output given). |
| **[C]** | Verified by reading code; behaviour follows deterministically from the code. |
| **[S]** | Taken from a specification or plugin documentation/source (cited). |
| **[H]** | Hypothesis; needs a device test. A test is specified. |

**Limits you should know about:** performance numbers in Section 5 are *estimates from operation counts*, not profiler output; the profiling protocol (Section 6.8) must be run before and after changes to confirm them.

---

## 2. Architecture as it actually is today

The existing doc `docs/STABLE_SKY_SPHERE_PROPOSAL.md` marks every row "Verified". That does not match the code — see Section 2.2.

### 2.1 Layers and who implements each

```mermaid
flowchart TB
  subgraph L0["L0 Ephemeris: Sun/Moon az-alt, trajectories"]
    CPP["cpp_core (C++)"]
    JS0["web/js/engine/astronomy.js (hand-port of the C++)"]
  end
  subgraph L1["L1 Magnetic declination"]
    W1D["web/js/engine/declination.js (truncated degree-3 model)"]
    N1D["NOT IMPLEMENTED natively (Android heading is magnetic; iOS plugin gives true heading)"]
  end
  subgraph L2["L2 Device pose (where the bugs are)"]
    WP["Web: orientation_fusion.js + quat.js (W3C Euler / AbsoluteOrientationSensor)"]
    NP["Native: sensor_service.dart (flutter_compass heading + accelerometer pitch/roll, Euler)"]
  end
  subgraph L3["L3 Camera model (FOV, crop)"]
    WC["Web: fovLong=66 deg on long edge, cover-crop aware"]
    NC["Native: fovH=65 deg on the SHORT edge, preview fit not controlled"]
  end
  subgraph L4["L4 World geometry cache"]
    WG["Web: SkySphere class exists but is NOT used by ar_view.js"]
    NG["Native: SkySphereService used, polylines drawn per segment"]
  end
  subgraph L5["L5 Renderer"]
    WR["Canvas2D"]
    NR["Flutter CustomPaint"]
  end
  L0 --> L4
  L1 --> L2
  L2 --> L5
  L3 --> L5
  L4 --> L5
```

Key facts:

* **`cpp_core` only provides L0.** The web does not call it (no WASM build exists; `grep` for `emscripten|wasm` finds nothing). The web's [`astronomy.js`](../web/js/engine/astronomy.js) is a port. **[V]** Parity: [`docs/evidence/ar_probe_ephemeris_parity.sh`](evidence/ar_probe_ephemeris_parity.sh) prints identical azimuth/altitude to 2 decimals at 7 times of day for both Sun and Moon. So **ephemeris is not the cause of wrong lines**, and "using the same cpp_core" would not by itself have fixed anything.
* L1–L5 are separate implementations per platform with different conventions, different FOV models and different filters. That is the real "unification" problem.

### 2.2 Documentation vs. reality (so nobody trusts the checkmarks)

| Claim in `STABLE_SKY_SPHERE_PROPOSAL.md` | Reality **[C]** |
|---|---|
| SPHR-01/02/03 "Web Verified": ar_view uses cached `SkySphere` | `ar_view.js` never imports `SkySphere`/`math3d`; `grep` shows they are only used by tests. `projectToScreen(az, alt)` recomputes sin/cos + quaternion rotation per point per frame. |
| SENS-01 "Native Rotation Vector" verified | Native uses `flutter_compass` + `accelerometerEventStream` (Euler). No rotation-vector/CMDeviceMotion code exists. |
| TC-05 "<3 ms per frame, zero GC" passed | Painter allocates 3+ objects per segment (Section 5). Not measured anywhere. |
| SENS-04 "Magnetic declination" verified for Mobile | `grep -i declination mobile_app/lib` finds nothing. |

Why tests were green anyway: they exercise modules **in isolation** and, for the Euler path, with a **wrong oracle** (Section 3.2).

---

## 3. Part 1 — Web (PWA): why lines are wrong and "moving rapidly"

### 3.1 Elimination: what is NOT the problem

* Ephemeris numbers: identical to `cpp_core` **[V]** (E3).
* The 3D projection chain (ENU vector → inverse camera quaternion → pinhole): signs verified by probe — a point 10° East of a North-facing camera lands to the right (`x>0`), 10° above lands above (`y<0`, Y-down convention) **[V]**.
* Android `AbsoluteOrientationSensor` math, *assuming a spec-compliant quaternion*: reproduces the true heading/pitch for 4 test poses incl. declination sign **[V]** (E1 check 3). Caveat in 4.3.

### 3.2 W1 — Mirrored yaw in the Euler path (confirmed regression)

**Where:** [`web/js/ar/quat.js:148-162`](../web/js/ar/quat.js)

```js
export function quatFromW3CEuler(alphaDeg = 0, betaDeg = 0, gammaDeg = 0) {
    ...
    const a = - (alphaDeg || 0) * DEG2RAD * 0.5;   // <-- the negation (added by commit 5d327b4)
```

**Why it is wrong (spec reasoning [S]).** The W3C DeviceOrientation rotation is `R = Rz(α)·Rx(β)·Ry(γ)` with *standard right-handed* rotations about Earth axes (X east, Y north, Z up). `alpha` therefore grows **counter-clockwise** seen from above; the compass azimuth is `H = 360° − α` — the familiar recipe "compassHeading = 360 − event.alpha". For an upright portrait phone, back camera looking at azimuth `H`, elevation `P`: `α = 360−H`, `β = 90+P`, `γ = 0`. The code first builds `Rz(−α)`, which yields heading `= +α`, i.e. mirrored.

**Evidence [V]** — `node docs/evidence/ar_probe_euler_sign.mjs`:

```
FAIL  truth H=90  P=0  -> reported H=270.0      (East shown as West)
FAIL  truth H=270 P=0  -> reported H=90.0
FAIL  truth H=90  P=30 -> reported H=270.0
FAIL  truth H=225 P=60 -> reported H=135.0
```
Only headings 0° and 180° are accidentally right (mirror axis).

**Consequences by platform**

* **iOS Safari (100 % of iOS PWA users):** `alpha` is relative to an arbitrary start heading and `webkitCompassHeading` provides the absolute reference **[S]** (magnetic north). The filter in `handleDeviceOrientation` computes a `yawOffset` from `webkitCompassHeading − camera heading derived from alpha`. With mirrored `alpha` the gyro says "turning left" while the compass says "turning right", and the slow filter (τ = 10 s, gated off above 15°/s or 35° pitch) can never reconcile them. Simulation **[V]**:

  ```
  pan right 5 deg/s : end truth=120 shown=77   (worst error 43°)
  pan right 20 deg/s: end truth=210 shown=331  (worst error 180°)
  ```
  The overlay moves the *opposite* way to the world, i.e. at **twice** the apparent speed relative to the camera image. That is exactly "wrong and continuously moving rapidly".
* **Android Chrome:** harmless **only while** `AbsoluteOrientationSensor` is active (it bypasses `quatFromW3CEuler`). Whenever Chrome/WebView falls back to `deviceorientationabsolute` or `deviceorientation` with `absolute=true` (sensor permission denied, sensor `error` event, Samsung Internet/Firefox, in-app browsers), the same mirroring applies.
* A pre-regression checkout behaves correctly: running the same simulation against `git show 5d327b4^:web/js/ar/{quat,orientation_fusion}.js` gives errors ≤ 1° for stationary and for 5°/s and 20°/s pans **[V]** (so this is a regression, and the one-line fix restores it).

**Why it slipped through:** commit `5d327b4` ("fix Android AR East/West inversion") changed this sign **and rewrote the test inputs to match** (e.g. `alpha: 240 // 360 − 240 = 120°` became `alpha: 120 // 120° Azimuth`; `test_quat.js` now asserts `alpha=90 → heading 90`). The original tests had the right oracle; the new ones encode the bug. I cannot tell from the repo *why* the author saw an inversion on Android (the diff does not touch anything that could affect the `AbsoluteOrientationSensor` path except the declination sign). The most plausible explanations are listed in 4.3; whichever it was, flipping `alpha` was the wrong layer.

**Fix (design):** remove the negation and restore the analytic oracle `alpha = (360 − H) mod 360` in tests. Keep the yaw-offset sign `Rz(−yawOffset)` (verified correct: with declination −10° and magnetic heading 90°, true heading 80° **[V]**). Details: plan task `WEB-1`. Verified outcome on a patched copy **[V]**: stationary 0° error; 5°/s and 20°/s pans end 1° behind truth (that 1° is smoothing lag).

### 3.3 W2 — Adaptive smoothing never adapts on Android (confirmed, causes lag/swim)

[`orientation_fusion.js`](../web/js/ar/orientation_fusion.js) `update()` selects the SLERP time constant from `_angularVelocityH`, but that variable is only updated inside the **iOS** branch of `handleDeviceOrientation`. For `AbsoluteOrientationSensor` and `deviceorientationabsolute` it stays `0`, so τ is pinned at `_smoothTauMax = 180 ms` (the "stationary" value) even during fast pans **[C]**. Result: the overlay trails the camera image by ≈ 180 ms on Android; during a pan lines visibly "swim" behind the scene. Fix: estimate speed from consecutive *target* quaternions for every source (plan `WEB-2`).

### 3.4 W3 — Fragile Android sensor lifecycle (confirmed by reading)

* `requestPermission()` is called once at startup (`app.js` `init`, not awaited) **and** again when the camera button is pressed → **two** `AbsoluteOrientationSensor` instances; the first handle is overwritten and leaked **[C]**.
* On `error`, `_stopGenericSensor()` runs but nothing re-attaches the `deviceorientation(absolute)` fallback, because `attachListeners()` already set `_listenersAttached = true` and returned early; the app silently freezes in `manual` pose **[C]**.
* `visibilitychange` only resets `_yawInitCount`; nothing restarts a sensor that the browser suspended in the background **[C]**.

### 3.5 W4 — `SkySphere`/`math3d` are not wired; grid is sampled relative to heading (confirmed; visible "crawling")

* `ar_view.js` never uses the cached geometry **[C]** (Section 2.2).
* `drawHorizonAndPitchLadder()` samples each altitude ring at azimuths `heading + d` (`d` in 3.5° steps) **[C]**. The polyline vertices therefore slide along the ring whenever the heading changes, and because the ring is drawn with `setLineDash([4, 6])` starting at the first visible vertex, the **dash pattern crawls** along the line as you pan. To the eye this reads as lines that continuously move even when the phone barely rotates. A world-fixed vertex set (what `SkySphere.altitudeRings` already contains) removes this.
* The Moon trajectory is also dashed, but its vertices are world-fixed, so it only changes phase when a vertex enters/leaves the ±160 px margin (small, intermittent).

### 3.6 W5 — Magnetic declination error up to ~4° (confirmed)

[`declination.js`](../web/js/engine/declination.js) is labelled "WMM-2025" but implements only spherical-harmonic degree ≤ 3 of a model that has degree 12; the secular-variation term is computed (`dtYears`) but never used. Run `node docs/evidence/ar_probe_declination.mjs` **[V]**: Tokyo model −3.6° vs ≈ −7.7°; Singapore −2.0° vs ≈ 0°; New York −10.4° vs ≈ −12.8° (reference values are approximate, ±0.7°; the script says so and Task `GEO-1` replaces them with official NOAA test values). This is a constant yaw bias, not jitter, but it is directly visible as "line is in the wrong place". It matters mainly outside Southeast Asia.

### 3.7 W6 — Camera model / FOV (likely contributor; needs device measurement) **[H]**

* `fovLong = 66°` along the long edge, applied to the *video* and then cover-cropped to the canvas — the geometry is right in principle **[C]**.
* But 66° is a guess: real main-camera long-edge FOV is typically 63–72° and differs per phone and per browser-selected lens (some Android Chrome builds choose ultra-wide/telephoto for `facingMode: environment`; iOS picks the main wide). A FOV error does **not** shift a static line but makes it **slide against the world during a pan** proportional to angular distance from the calibration direction — another face of "lines wrong while moving". There is a manual FOV slider, but no way to calibrate it.
* Requesting `1280×720` (16:9) can crop the 4:3 sensor on the short axis; long-edge FOV is preserved, so the model above stays valid, but the *vertical* FOV shrinks.

### 3.8 W7 — iOS yaw-gating heuristics (not a bug, a risk)

`webkitCompassHeading` semantics when the phone is upright vs. tilted back are device/OS-dependent **[H]**. The existing gating (freeze yaw offset when `|pitch| > 35°`, `|roll| > 20°`, angular speed `> 15°/s`, accuracy `> 25°`) is reasonable. After W1 is fixed, **re-measure on an iPhone before changing anything else.**

---

## 4. Why native looks right, and what is still unproven for Android web

### 4.1 Why native is accurate (and why it dodged W1)

| Aspect | Native (`sensor_service.dart`) | Web (iOS path) |
|---|---|---|
| Heading | `flutter_compass` → on Android `TYPE_ROTATION_VECTOR` → rotation matrix → `remapCoordinateSystem` with automatic axis switching at ±45° pitch / face-down, so the reported azimuth is that of the *camera axis* when upright **[S: plugin source]**; on iOS `CLHeading.trueHeading` **[S]** | `alpha` (arbitrary reference) + `webkitCompassHeading`, fused by a custom filter |
| Pitch/roll | Gravity (accelerometer), `atan2` — no yaw ambiguity, no gyro integration, no Euler-order issues | Full 3-DOF quaternion from W3C Euler |
| Uses W3C Euler `alpha`? | **No** → unaffected by W1 | **Yes** → broken by W1 |
| Declination | none (Android magnetic; iOS true) | Truncated model (W5) |

So native is "correct" largely because it leans on OS-fused heading and a physically simple pitch/roll estimate, and because it never needed the W3C-Euler conversion.

### 4.2 Remaining differences that matter for unification

FOV model (65° on short edge vs 66° on long edge), preview fit (see N-FIT in Section 5), projection Y sign (`py = cy − …` vs `cy + …`; both fine), update loop (50 Hz `Timer` vs `requestAnimationFrame`), smoothing algorithm (per-axis EMA with dead-bands vs quaternion SLERP), declination (absent vs approximate).

### 4.3 What could still be wrong on **Android web** — hypotheses and the test that decides

Static analysis shows the Android `AbsoluteOrientationSensor` path is mathematically sound for a spec-compliant sensor, so after W1 is fixed the remaining suspects are:

| ID | Hypothesis | Why plausible | Decisive test |
|---|---|---|---|
| H-A1 | Android is actually running the Euler fallback (`deviceorientationabsolute`), so W1 applies | Any permission/error path silently falls back (W3); some browsers lack the Generic Sensor API | Open the PWA with `?debug=1`; the HUD prints `src`. `generic-sensor` → not W1. `dev-orient-absolute` → W1. |
| H-A2 | A real-device convention difference in the sensor quaternion that the simulation cannot reveal | The author reported an E/W inversion on Android before the sign flip; the flip did not touch the AOS path | **Cross-check protocol (below).** |
| H-A3 | FOV mismatch (W6) makes lines slide during pans even with correct heading | Common on Android because of lens selection | Pan test (below), then adjust the FOV slider; if the slide disappears at a different FOV, this is it. |
| H-A4 | Declination bias (W5) | Large outside SE Asia | Compare with a trusted compass app at your location. |
| H-A5 | Magnetic interference / uncalibrated magnetometer | Phone cases, cars, steel | `compassAccuracy` in HUD; figure-8 calibration. |
| H-A6 | Lag from W2 (180 ms fixed τ) perceived as "moving" | Verified code defect | Fix W2 and re-test. |

**Cross-check protocol (decides H-A1/H-A2 without a physical oracle).** In debug mode attach *both* `AbsoluteOrientationSensor` and `deviceorientationabsolute`, compute the camera heading from each (using the corrected Euler math from W1), and display `Δ = heading_AOS − heading_Euler`. They describe the same physical orientation, so |Δ| must stay < 3° at all poses. If Δ ≈ constant → fine. If `Δ` changes sign with heading (≈ `2·H − c`) → one of them is mirrored, which tells us which path is wrong. This is implemented as task `WEB-2c` and is also the permanent guard against a future repeat of W1.

**Physical-oracle protocol (works outdoors by day; also used for acceptance in Section 8).** Aim the phone's back camera at the Sun (use the phone's own shadow, a pencil shadow, or a very low Sun; **never look at the Sun through the camera for long**). The app's computed Sun azimuth/altitude (from `cpp_core`, parity-verified) is the ground truth. Required: displayed heading within ±3° and pitch within ±2° of the Sun's az/alt. Repeat on the Moon at night. Alternative oracle: a landmark with a known bearing from a map app.

---

## 5. Part 2 — Native performance findings

### 5.1 Findings (all **[C]** unless tagged)

| ID | Finding | Evidence | Effect |
|---|---|---|---|
| **P1** | Accelerometer sampled at plugin default **200 ms** | [`sensor_service.dart:525`](../mobile_app/lib/services/sensor_service.dart) `accelerometerEventStream()` with no argument; `SensorInterval.normalInterval = Duration(milliseconds: 200)` in `sensors_plus_platform_interface-2.0.2/lib/src/sensor_interval.dart:5` **[S]** | Pitch and roll targets update at ≤ 5 Hz while heading arrives at ≈ 30 Hz (`COMPASS_UPDATE_RATE_MS = 32` in the compass plugin **[S]**). Tilt motion is stair-stepped and 100–200 ms stale. **Cheapest, biggest fix.** |
| **P2** | Filter chain adds lag | `SensorSmoother`: α ∈ [0.06, 0.25] per 20 ms tick → τ ≈ 80–330 ms; dead-band 0.08–0.30° (smoother) **plus** a sticky 0.35° dead-band in `ar_camera_view.dart:188-200`; spike gate holds a value for 3 samples | Overlay trails the camera image by 0.1–0.4 s and "sticks" then jumps — perceived as slow/laggy even at 60 fps. |
| **P3** | Pose clock ≠ display clock | `Timer.periodic(20 ms)` (50 Hz) in `sensor_service.dart:575` | Beat against 60 Hz (every 6th frame repeats) and 90/120 Hz displays (poses repeat 1.8–2.4 frames): uneven motion cadence = judder. |
| **P4** | Whole tree rebuilds per tick | `_sensorListener` → `setState` → `build()` recreates `Stack`, `CameraPreview`, `AROverlayPainter`, `Compass3DSphere`; `SensorService.computeViewMatrix` is evaluated again inside `build`; three notifiers trigger the listener up to 3× per tick | Needless UI-thread work every frame. |
| **P5** | Renderer cost | See count below | The dominant cost. |
| **P6** | Mini compass is a second heavy painter | [`compass_3d_view.dart:1188`](../mobile_app/lib/views/compass_3d_view.dart) `shouldRepaint => true`; blur masks (lines 801, 864, 1144), `TextPainter` (723, 884, 1023, 1165); shown by default in AR (`show3DCompass = true`) | Doubles the paint cost; its repaint is not isolated by a `RepaintBoundary`. |
| **P7** | Hidden AR tab keeps running | [`main.dart:654`](../mobile_app/lib/main.dart) `IndexedStack` builds all tabs; `ARCameraView.initState` opens the camera and starts sensors immediately and never pauses them | Camera, 3 sensor streams, 50 Hz `setState` and tree rebuilds continue while the user is on Ephemeris/Compass/Field-kit tabs: heat, battery, and UI-thread contention (also hurts the other tabs' smoothness). |
| **P8** | Snapshot timer is coarse | `main.dart:119` `Timer.periodic(5 min)` updates "now" markers | Positions lag by up to 1.25° (see Section 6.2). Not a performance problem; an accuracy one. |
| **N-FIT** | Overlay and preview geometry may not match **[H]** | `Stack(fit: StackFit.expand)` gives `CameraPreview` tight constraints; its internal `AspectRatio` then cannot preserve the sensor's aspect ratio, so the preview may be stretched to the screen area, while the overlay uses a uniform focal length `f = (width/2)/tan(65°/2)` | Possible non-uniform distortion between image and lines; uncontrolled FOV. Fix with a cover-fit preview and a shared intrinsics model (`NAT-7`). |
| **P9** | Build mode **[H]** | — | Debug builds are 3–10× slower for Dart/painting. All profiling must use `flutter run --profile` or `--release`. |

**Per-frame draw load of the AR overlay** (computed with the web port of the same geometry; native uses a 15-minute trajectory step):

| Item | Points / segments |
|---|---|
| Horizon ring | 181 |
| 7 altitude rings | 7 × 121 = 847 |
| Sun curve (densified to ≤ 1° steps) | 387 (drawn twice: blurred glow + core) |
| Moon curve | 386 (drawn twice) |
| **Total `canvas.drawLine` calls per frame** | **181 + 847 + 2·387 + 2·386 = 2,574** |
| …of which with `MaskFilter.blur` (glow passes) | 773 |
| Allocations per segment in `_drawClippedPolyline` | 2 × `Vector3` + 1 × `ClippedSegment3D` (+ `Offset`s) ⇒ ≈ 7,700 short-lived objects/frame |
| `TextPainter.layout()` per frame | ≈ 30–90 (compass tape ticks/cardinals, altitude labels, hourly badges, constellation names, badges) — estimated 30–100 µs each |
| `Paint` objects created per frame | 100+ (e.g. one per compass tick) |
| Per-point trigonometry | `_project(az, alt)` calls `sin/cos` for every constellation star / Milky-Way point / meteor radiant **every frame**, although those directions are constant between snapshot refreshes |

Why the PWA feels smooth despite similar geometry: it uses `requestAnimationFrame` (vsync-locked), one canvas, no blur, no layout of text per tick for the grid, and a fixed time-based SLERP. Its 5-minute-step Sun/Moon polylines are ≈ 580 points each and are stroked as **one path per curve**, not one draw call per segment.

### 5.2 What I am *not* claiming

* I am not claiming the FFI/ephemeris is slow: it runs only on date/location/scrub changes and the 5 min timer.
* I am not claiming a specific frame time. The numbers above are operation counts; Section 6.8 defines how to measure.

---

## 6. Target design

### 6.1 Principles

1. **Static world, moving camera.** Everything that depends only on (date, location) is built once into flat typed arrays. Per frame only the 3×3 camera matrix changes.
2. **Pose is the only fast variable.** Pose = unit quaternion, produced at sensor rate, smoothed per *display frame* with a time-based filter.
3. **Zero allocation in the frame path.** Preallocated `Float32List/Float64Array`; one reusable `Path`; cached text layouts and `Paint`s.
4. **One spec, two implementations, shared test vectors.** Conventions, formulas, parameters and golden test vectors are written down once (Section 7) and enforced by tests in JS and Dart.
5. **Share code only where the function is pure and non-trivial:** ephemeris (already in `cpp_core`) and the geomagnetic model (new, in `cpp_core`).

### 6.2 Update classes — answering "is a 5–10 minute static sphere optimal?"

| Class | Content | Changes with | Required refresh | Error if stale |
|---|---|---|---|---|
| **S** (static) | 24 h Sun & Moon curves + hourly markers, horizon ring, altitude rings, compass ticks/cardinals | date, location (and midnight roll-over) | on those events only | 0 |
| **D1** ("now" markers) | Current Sun & Moon position, badges | time: Sun ≈ 0.25°/min, Moon ≈ 0.25°/min (relative to the horizon frame) | **every 10–30 s** (2 FFI calls ≈ µs) | 5 min → **1.25°**; 10 min → **2.5°**; for scale the Sun is 0.53° wide |
| **D2** (celestial sphere) | Constellations, Milky Way, meteor radiants | sidereal rotation 15°/h = 0.25°/min | every **60 s** or, better, never recomputed: store RA/Dec unit vectors once and apply one 3×3 matrix `R_EQ→ENU(t)` per frame (6.3) | 60 s → 0.25° |
| **F** (frame rate) | Camera pose | device motion | every display frame | — |

Conclusion: 5–10 min is fine for **S** and (barely) for **D2**, but not for **D1**, which should refresh every ≤ 30 s. The current `main.dart` timer applies one 5-minute period to everything.

### 6.3 Optional: celestial-fixed sphere for D2 (no recomputation at all)

Store stars as constant equatorial unit vectors `e = (cosδ·cosα, cosδ·sinα, sinδ)` (J2000). With local sidereal angle `L` and latitude `φ`, the ENU vector is `v = M·e` where

```
      [ -sin L           cos L          0     ]
M  =  [ -sin φ · cos L  -sin φ · sin L  cos φ ]     rows: East, North, Up
      [  cos φ · cos L   cos φ · sin L  sin φ ]
```

(Derived from `H = L − α`, `E = −cosδ sinH`, `N = cosφ sinδ − sinφ cosδ cosH`, `U = sinφ sinδ + cosφ cosδ cosH`; sanity: a star on the meridian south of the zenith, `H = 0`, `δ < φ`, gives `E = 0`, `N = sin(δ−φ) < 0` = south ✓.) Per frame use `P = R_world→cam · M(t)` as one combined matrix; `M(t)` is rebuilt once per second. **Accuracy caveat:** J2000 coordinates ignore ≈ 0.36° of precession (26 years × 50″/yr); apply a constant precession rotation once per year if sub-degree star placement matters (sensor error is larger, so this is low priority). This item is `NAT-10`, optional.

### 6.4 Native pose and render pipeline (target)

```mermaid
flowchart LR
  S1["Sensor adapter (platform)\nlatest raw sample only"] --> F["PoseFilter\nTicker (vsync), time-based adaptive SLERP"]
  F -->|"ValueNotifier&lt;Pose&gt;"| P["CustomPainter(repaint: pose)\nno setState, no widget rebuild"]
  SNAP["SkySnapshot (immutable)\nFloat32List geometry + cached labels"] --> P
  T["Timers: 10-30 s markers, date/location events"] --> SNAP
```

* **No `setState` per sensor tick.** The painter listens to the pose notifier via `CustomPainter(repaint: …)`; the widget tree is built once.
* **`Ticker` / `SchedulerBinding` frame callback** produces the smoothed pose once per display frame using `dt` from the callback timestamp.
* **`SkySnapshot`** is swapped atomically (a field assignment) by the slow timers and by date/location events.

### 6.5 Batched, zero-allocation projection and drawing

For each polyline layer (`Float32List xyz`, ENU unit vectors, length `3n`):

1. Transform by the 3×3 world→camera matrix and project in a tight loop (no objects).
2. Near-plane clip analytically (when consecutive points straddle `z = near`, interpolate to `z = near`, exactly as `FrustumClipper` does).
3. Append to **one reused `Path`** (`moveTo` at run starts, `lineTo` otherwise) and call `canvas.drawPath` **once per layer per paint style**.

Choice of `near`: use **0.1** (≈ 84° from the optical axis). A phone camera's half-diagonal FOV is ≲ 45–50°, so nothing visible is lost, and projected coordinates of clipped points stay ≤ 10·f (≈ 15 000 px), avoiding huge-coordinate precision issues in the rasteriser. (`near = 0.05` gives ≤ 20·f.)

Glow: replace `MaskFilter.blur` by a second, wider, low-alpha stroke of the same path (visually similar, ~free). Reserve blurred paints for static, rarely-redrawn layers if wanted.

Labels: cache `ui.Paragraph` by `(text, style)`; draw with `canvas.drawParagraph`. Sun/Moon discs/badges may be pre-rendered `ui.Picture`s.

Culling: before projecting a point set (constellation, Milky-Way cluster, radiant) test `dot(forward, v) > cos(halfDiagonalFov + margin)`; skip otherwise.

Expected cost (estimate): 3,000 points × ~25 flops ≈ 75 kflop ≈ 0.05–0.15 ms in AOT Dart; ≈ 6–10 draw calls. This is the same order as the PWA's cost.

### 6.6 Isolation of the mini compass and hidden tabs

* Wrap in `RepaintBoundary`; implement a real `shouldRepaint`; repaint at ≤ 15 Hz or when heading changes ≥ 1° (it is 100–200 px wide — it does not need 60 fps); remove blur masks from per-frame use; use cached paragraphs.
* Create/resume the camera and sensors only while the AR tab is active (`TickerMode`/an `isActive` flag + `WidgetsBindingObserver` for app lifecycle; use `CameraController.pausePreview()/resumePreview()` to avoid the 0.3–0.8 s re-initialisation cost on every tab switch).

### 6.7 Optional GPU approach (not recommended first)

Render the static layers into an equirectangular or cube-map texture once per snapshot and draw it per frame with a `FragmentProgram` that maps each pixel's ray (via the camera matrix) to the texture. Pros: cost independent of line count; this is literally "a static sphere that the phone projects". Cons: resolution — at ≈ 17 px/° on a phone a 360° map needs ≈ 6000 px width (≈ 72 MB RGBA at 6000×3000), 4096×2048 gives ≈ 11 px/° (lines look soft when magnified 1.5×); shader/platform quirks; harder labels. Only consider it if Section 6.8 measurements still miss budget after 6.5–6.6.

### 6.8 Measurement protocol and targets

Run on a mid-range Android phone and an iPhone, `flutter run --profile`, DevTools → Performance → "Track widget builds", "Track layouts", "Track paints".

| Metric | Baseline (expected to be bad) | Target |
|---|---|---|
| UI thread avg / p95 per frame | measure | ≤ 4 ms / ≤ 8 ms |
| Raster thread avg / p95 | measure | ≤ 6 ms / ≤ 10 ms |
| Jank frames in a 60 s pan sequence | measure | 0 over 16.7 ms (60 Hz) |
| Widget rebuilds of `ARCameraView` during pan | ≈ 50/s | 0 |
| Allocations in the paint path (`--trace-allocations` or DevTools memory) | thousands/frame | ≈ 0 steady state |
| Sensor-to-pixel pose latency (Dart side) | ≈ 100–400 ms | ≤ 40 ms (excluding the camera pipeline's own ≈ 80–150 ms) |
| Other tabs while AR tab is hidden: camera active / sensor streams | active | stopped/paused |

---

## 7. Unification design (spec shared by web and native)

### 7.1 Options considered

| Option | Description | Pros | Cons | Verdict |
|---|---|---|---|---|
| **A** | One written spec + language-neutral golden test vectors; separate JS and Dart implementations | Lowest risk; each platform keeps its sensor APIs; catches regressions like W1 in CI | Two code copies to keep in sync | **Chosen** for pose, filter, projection, refresh policy |
| **B** | Move all AR math into `cpp_core`; compile to WASM for the PWA | Single source | Emscripten toolchain, async WASM load in the service worker, harder debugging, and the math is only ≈ 200 lines — the *inputs* (sensors) are platform-specific anyway | Not now |
| **C** | Rewrite the PWA in Flutter Web | Single UI code | Camera/sensor support on web is weaker; large rewrite | No |
| **A+** | Option A, plus **shared C++** for *pure, table-heavy* functions: ephemeris (exists) and **WMM declination (new)** | Removes the 4° declination error on both platforms from one reference implementation | Needs a JS port validated with the same NOAA test vectors | **Chosen** for declination |

### 7.2 Canonical conventions (normative)

* **World frame ENU:** +X East, +Y North, +Z Up. Azimuth is clockwise from **true** north; `v = (cos h·sin A, cos h·cos A, sin h)`.
* **Camera frame (OpenCV):** +X right, +Y down, +Z forward out of the back camera. Pixel `u = cx + f·X/Z`, `v = cy + f·Y/Z`. (Native currently uses rows Right/Up/Forward with `v = cy − f·Y/Z`; the adapters must convert, the golden tests compare pixels.)
* **Pose:** unit quaternion `q_wc`, order `[x, y, z, w]`, rotating *camera* vectors to *world*: `v_world = q_wc ⊗ v_cam`; view transform is the inverse: `v_cam = q_wc⁻¹ ⊗ v_world`.
* **Device frame (W3C / Android / Core Motion):** +x right, +y up (top of the screen), +z out of the screen. Camera ↔ device: `q_dev←cam = Rx(180°) = [1, 0, 0, 0]`, hence `q_wc = q_wd ⊗ [1,0,0,0]`.
* **W3C Euler → `q_wd`:** `q_wd = Rz(+α) · Rx(β) · Ry(γ)` (standard right-handed rotations; **α counter-clockwise**); screen rotation `θ = screen.orientation.angle`: `q_wd' = q_wd · Rz(−θ)`.
* **Declination `δ` (east positive):** `heading_true = heading_mag + δ`, realised as `q_true = Rz(−δ) ⊗ q_mag`. **Verified** **[V]** (E1 check 3).
* **User trim:** treated as an additional yaw offset applied like `δ`; the *world is never rotated*.
* **Units:** degrees in public APIs and docs; radians internally; time in seconds (monotonic).

### 7.3 Per-platform sensor adapters (what produces `q_wc`)

| Platform | Source (priority order) | Reference | Notes |
|---|---|---|---|
| Web / Android Chrome | `AbsoluteOrientationSensor` (`referenceFrame: 'screen'`) → `deviceorientationabsolute` → `deviceorientation` (if `absolute`) | magnetic north | AOS already includes the screen rotation; do not apply `Rz(−θ)` again. Add `δ`. |
| Web / iOS Safari | `deviceorientation` (`alpha/beta/gamma`, relative) + `webkitCompassHeading` for the yaw offset | `webkitCompassHeading` is **magnetic** **[S]** | Add `δ`. Keep the existing gating after W1 is fixed. |
| Native / Android (today) | `flutter_compass` heading (rotation-vector based, magnetic) + accelerometer pitch/roll | magnetic | Add `δ` (from `cpp_core`) — currently missing. |
| Native / iOS (today) | `flutter_compass` heading = `trueHeading` + accelerometer pitch/roll | **true** | Do **not** add `δ`. |
| Native (target, optional `NAT-8`) | Android `TYPE_ROTATION_VECTOR` rotation matrix; iOS `CMDeviceMotion` (`xTrueNorthZVertical` if location authorised, else `xMagneticNorthZVertical`) | per source | Provide `q_wd` (or a 3×3 matrix) over an `EventChannel`. iOS note: Core Motion's `xNorthZVertical` frames have **X = north, Y = west, Z = up** (not ENU) → `q_ENU←apple = Rz(+90°)`; whether `CMAttitude` maps reference→device or device→reference must be verified with the 3-step device self-test in the plan. |

### 7.4 Shared filter spec (`PoseFilter`)

Goal: kill hand tremor without adding lag (this is the "One Euro" idea: speed-adaptive cut-off; Casiez et al., CHI 2012).

```
on_sensor_sample(q_target, t):
    speed = angle(q_prev_target, q_target) / (t - t_prev)         # deg/s, from sensor deltas, NOT from filter lag
    speed_filt = 0.7*speed_filt + 0.3*speed

on_display_frame(dt):                                              # vsync callback / requestAnimationFrame
    s   = smoothstep(speed_filt, 4 deg/s, 40 deg/s)               # 0 = still, 1 = panning
    tau = lerp(0.12 s, 0.015 s, s)
    k   = 1 - exp(-dt / tau)
    q_cur = slerp(q_cur, q_target, k)
```

Default `tau_still = 120 ms`, `tau_move = 15 ms` (native's current worst-case is ≈ 330 ms; web's is 180 ms). Optional `cameraLatencyCompensation`: delaying the overlay by the camera pipeline latency (≈ 80–150 ms) makes lines and image move together; implement later as a parameter after measuring.

### 7.5 Shared camera model

`CameraIntrinsics { fovLongDeg, cropMode: cover }`. For a video of size `vw×vh` shown with cover-fit in a `W×H` canvas: `f_video = (max(vw,vh)/2)/tan(fovLong/2)`, `scale = max(W/vw, H/vh)`, `f = f_video·scale`, principal point at the canvas centre. (This is the existing web model; adopt it natively with a **cover-fit** preview.) Defaults: 66° long edge; later allow per-device values: Android via a small platform channel reading `LENS_INFO_AVAILABLE_FOCAL_LENGTHS` + `SENSOR_INFO_PHYSICAL_SIZE`; iOS via `AVCaptureDevice.activeFormat.videoFieldOfView` (horizontal FOV of the *sensor's* long axis). Web gets a calibration step (plan `FOV-1`).

### 7.6 Golden vectors (language-neutral)

Stored in `shared/ar_golden/*.json` (JS tests and Dart tests both load them). Oracles are **derived by hand from the conventions above, never copied from an implementation's output**. Initial analytic table:

| Case | Inputs | Expected |
|---|---|---|
| E1 | `alpha = 360−H, beta = 90+P, gamma = 0`, `H ∈ {0, 90, 180, 270, 45, 225}`, `P ∈ {0, 30, 60}`, screen angle 0 | camera heading `H`, pitch `P` (tol 0.01°) |
| E2 | Same with screen angle 90/180/270 | heading shifts by the screen-rotation rule documented in the test |
| E3 | AOS-style quaternion `Rz(360−H)·Rx(90+P)` + declination `δ ∈ {−10, 0, +15}` | heading `H+δ`, pitch `P` |
| P1 | heading 0, pitch 0; object at az 0, alt 0 | pixel = centre |
| P2 | heading 0, pitch 0; object at az +10 | `u = cx + f·tan 10°`, `v = cy` |
| P3 | heading 0, pitch 0; object at alt +10 | `u = cx`, `v = cy − f·tan 10°` (Y-down) |
| P4 | heading 90, pitch 20; object at az 90, alt 20 | pixel = centre |
| P5 | object 120° away from the optical axis | not drawn; segment to a visible neighbour is clipped at `z = near` |
| R1 | roll invariants: rotating the camera about the optical axis by `r` preserves each object's distance to the centre; the horizon line's screen slope equals `∓r` | exact up to float tolerance |
| G1 | `getDeclination` vs official NOAA WMM2025 test values | < 0.1° at the test points |

---

## 8. Acceptance criteria (device)

Web (iOS and Android), outdoors:

1. **Static accuracy:** aim at the Sun (or a bearing-known landmark): heading within ±3°, pitch within ±2°.
2. **World-lock:** pan 360° slowly and return to the start: heading error ≤ 3°. Pan right → lines move **left** on screen, locked to the world (no slide ≥ 1° vs the real horizon edge at 30°/s).
3. **Stability:** stationary on a tripod for 10 s: heading peak-to-peak ≤ 0.3°.
4. **Source disclosure:** `?debug=1` shows source and, with both sensors attached, `|Δ heading| < 3°`.
5. **No dash crawl** on grid lines.

Native, `--profile` build: all rows of 6.8 met; accuracy rows 1–3 unchanged or better than the baseline recorded **before** any change (record baseline first!).

---

## 9. Risks and open questions

| # | Risk / question | Mitigation |
|---|---|---|
| 1 | I could not reproduce the Android-specific symptom statically; W1 may not be the (only) cause there | Task `WEB-2c` cross-check + the 10-minute device test in 4.3 **before** investing further |
| 2 | Why did the author's Android E/W inversion appear, if it was not W1? | Test the pre-`5d327b4` build on the same device with the `?debug=1` HUD (source field) |
| 3 | iOS `webkitCompassHeading` behaviour when upright / tilted | Keep gating; record a CSV via the existing debug export on a real iPhone after W1 |
| 4 | Native quaternion plugin (`NAT-8`) iOS frame semantics | Gate behind a flag; require the 3-step self-test and A/B against the baseline |
| 5 | Performance numbers are estimates | Section 6.8 must be run first and last |
| 6 | Replacing blur glow changes the look | Visual review; keep a `highQualityGlow` toggle for static screenshots |
| 7 | WMM coefficient licensing | WMM is a US/UK government product, public domain; keep the official `WMM.COF` + test-value file in the repo with attribution |

---

## 10. References

* W3C *DeviceOrientation Event Specification* (Euler angles `Rz(α)Rx(β)Ry(γ)`, α counter-clockwise) and *Generic Sensor API* / *Orientation Sensor* (`AbsoluteOrientationSensor`, `referenceFrame`).
* WebKit: `webkitCompassHeading` is relative to **magnetic** north; iOS `alpha` is relative to an arbitrary reference.
* Android: `SensorManager.getRotationMatrixFromVector`, `remapCoordinateSystem`, `GeomagneticField`.
* Apple: `CMAttitudeReferenceFrame` (`xMagneticNorthZVertical`, `xTrueNorthZVertical`), `CLHeading.trueHeading/magneticHeading`.
* NOAA/BGS *World Magnetic Model WMM2025* (coefficients and test values).
* Casiez, Roussel, Vogel — *1€ Filter*, CHI 2012.
* Local sources inspected: `flutter_compass-0.8.1` (`FlutterCompassPlugin.java`, `SwiftFlutterCompassPlugin.swift`), `sensors_plus_platform_interface-2.0.2` (`sensor_interval.dart`).
* Evidence scripts: [`docs/evidence/`](evidence/README.md).
