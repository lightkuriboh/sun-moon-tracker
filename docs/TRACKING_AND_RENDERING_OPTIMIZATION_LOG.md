# Stellar Vista — Tracking, Viewing Angle, Milky Way & Performance Optimization Log

This engineering log records the root-cause investigations, mathematical & systems changes, emulator verification findings, and commit history for the multi-pass accuracy, performance, and rendering overhaul across **C++ Core (`cpp_core/`)**, **Flutter Mobile App (`mobile_app/`)**, and **Web PWA (`web/`)**.

---

## Pass 1 — Core Accuracy, Natural FOV, 3D Milky Way & Render-Loop Overhaul

**Commits on `main`**: `9f918e0`, `ede1e4b`, `f1ad8c9`, `f4d879f`, `5ab9a6e`

### 1. Full Degree-12 NOAA WMM-2025 Magnetic Declination & Coordinate Fixes (`9f918e0`)

#### Root Causes
- **Native mobile (Android)** applied **0° magnetic declination** to raw magnetometer/rotation-vector headings, causing up to ~13°–20° systematic True North error in mid/high latitudes (e.g., US, Japan, Australia, Iceland).
- **Web PWA (`web/js/engine/declination.js`)** used a truncated degree-3 WMM-2020 approximation (up to ~4° error) with an unused `dtYears` secular variation term.
- **Constellation label wraparound bug**: `calculateConstellations` averaged star azimuths arithmetically (`sum(az) / N`), causing constellations straddling North (`0° / 360°`, e.g., Cassiopeia and Ursa Major) to average near `180°` (due South).
- **Dart fallback solar refraction**: `_dartSunPosition` omitted Bennett atmospheric refraction near the horizon (up to `0.57°` discrepancy vs C++ core at sunrise/sunset).

#### Technical Implementation
- Implemented the full **NOAA World Magnetic Model 2025 (WMM-2025)** degree-12 / order-12 spherical harmonic expansion (90 `(n, m)` Gauss coefficients + secular variation rates, epoch `2025.0–2030.0`, WGS-84 geodetic-to-geocentric conversion + Schmidt semi-normalized associated Legendre polynomials `P_n^m` and derivatives `dP_n^m`) identically across:
  - `cpp_core/include/landscape_engine.hpp` & `cpp_core/src/landscape_engine.cpp` (`LandscapeEngine::calculate_magnetic_declination`)
  - `cpp_core/include/landscape_engine_c.h` & `cpp_core/src/landscape_engine_c.cpp` (`landscape_calculate_magnetic_declination`)
  - `mobile_app/lib/engine/engine_ffi.dart` (`LandscapeEngineBridge.calculateMagneticDeclination` via FFI + exact pure-Dart fallback)
  - `web/js/engine/declination.js` (`getDeclination`)
- Verified within **0.004°** of official NOAA WMM-2025 2027.5 test grid values.
- Replaced arithmetic constellation azimuth averaging with **3D spherical ENU unit-vector centroiding** (`normalize(sum(cos(alt)*sin(az), cos(alt)*cos(az), sin(alt)))`).
- Added Bennett refraction `(1.02 / tan((alt + 10.3 / (alt + 5.11)) * pi/180)) / 60` for `alt > -1.0°` in `_dartSunPosition`.

---

### 2. Native Hardware 3D Rotation Vector, Camera Intrinsics & Adaptive VSync SLERP (`ede1e4b`)

#### Root Causes
- Mobile tracking previously fused throttled 32ms scalar `flutter_compass` heading (with discontinuous `±45°` pitch remapping) + un-gyro-fused raw `AccelerometerEvent` (corrupted by hand linear acceleration, 3-stage EMA + `0.35°` double-deadband = 150–400ms lag, permanent `(roll - 6°) * 0.85` roll under-scaling, and zenith gimbal singularity).
- `SensorService.ensurePermissions()` tore down and restarted active streams even when permission was already granted, causing repeated filter resets.
- `vector_math`'s `Quaternion.rotate(v)` computes `conjugate(q) * v * q` (inverse of Hamilton rotation `q * v * q⁻¹`), which must be avoided when rotating device basis vectors to world ENU.

#### Technical Implementation
- **Android (`MainActivity.kt`)**:
  - `EventChannel("com.landscape.helper/orientation")` streaming hardware-fused `Sensor.TYPE_ROTATION_VECTOR` (fallback `TYPE_GEOMAGNETIC_ROTATION_VECTOR`) at `SENSOR_DELAY_GAME`, packed as `[qx, qy, qz, qw, accuracy, displayRotationDeg, isTrueNorthFlag]` plus magnetometer accuracy tracking (`min(rotAcc, magAcc)`).
  - `MethodChannel("com.landscape.helper/camera_info")` (`getBackCameraIntrinsics`) computing physical lens FOV (`fovLongDeg = 2 * atan(max(sw,sh) / (2*fl))`) from Camera2 `LENS_INFO_AVAILABLE_FOCAL_LENGTHS` and `SENSOR_INFO_PHYSICAL_SIZE`.
- **iOS (`AppDelegate.swift`)**:
  - Matching `EventChannel("com.landscape.helper/orientation")` via `CMMotionManager` (`xTrueNorthZVertical` / `xMagneticNorthZVertical`, converting Apple's reference-NWU-to-device rotation matrix to ENU device-to-world unit quaternion).
  - Matching `MethodChannel("com.landscape.helper/camera_info")` via `AVCaptureDevice.activeFormat.videoFieldOfView`.
- **Dart Sensor Pipeline (`sensor_service.dart`)**:
  - `QuaternionPoseFilter`: 1€-style speed-adaptive spherical linear interpolation (`tauStill = 0.085s`, `tauMove = 0.014s`, smoothstep ramp between `2°/s` and `25°/s`), eliminating zenith gimbal lock and reducing sweep latency from ~250ms to ~15ms while holding rock-steady when stationary.
  - Explicit standard Hamilton vector rotation `_rotateVectorByQuat(q, vx, vy, vz)` extracting orthogonal camera basis `(Right, Up, Forward)` directly into `Matrix3 viewMatrix` plus flat-safe `compass3dHeading`, `compass3dPitch`, `compass3dRoll`.
  - **On-demand VSync `Ticker`**: locks frame ticks to 60/90/120Hz displays when sensor events arrive and automatically idles once `angularResidualDeg < 0.01°` (eliminating idle Choreographer wakeups and Flutter test `pumpAndSettle` timeouts).
  - Atomic `ValueNotifier<PoseSnapshot> pose` emitted once per display frame (replacing 3 separate notifier cascades).
  - Fixed `ensurePermissions()` to restart streams only on a denied → granted transition, and blended fallback roll smoothly back to 1:1 over `[6°, 30°]`.

---

### 3. Isotropic 360° Milky Way Panorama & True 3D Spherical Ribbon Projection (`f1ad8c9`, `f4d879f`)

#### Root Causes
- Original `milkyway.png` was oriented nearly **vertically (~80°)** with hard non-zero border alpha (`alpha ≈ 20–63` along edges), yet rendered rotated horizontally (`90°` off!) with `BlendMode.srcOver` as a single flat `38°` billboard stamped only at Sagittarius A*. Whenever the core left the screen, the entire Milky Way vanished, and near edges the orientation angle snapped to `0°`.
- An intermediate `2048×512` (`360° × 36°`) texture exhibited `2.5×` pixel anisotropy (`5.69 px/deg` longitude vs `14.22 px/deg` latitude), visibly stretching stars into diagonal streaks on the Android emulator, and `BlendMode.screen` washed out over bright daytime scouting scenes.

#### Technical Implementation
- **Isotropic `3600×320` Panorama (`mobile_app/assets/images/milkyway.png`)**:
  - Exact **1:1 isotropic** angular sampling: `360°` galactic longitude (`l ∈ [-180°, +180°]`, Sagittarius A* at `u = 0.5`) × `32°` galactic latitude (`b ∈ [-16°, +16°]`) = **`10.0 px/deg`** on both axes.
  - Strictly `alpha = 0` outer feathering (top/bottom 2px guaranteed transparent so `TileMode.clamp` never leaks).
  - Procedural astrophysics palette: warm golden-amber Galactic Core bulge, organic dark-brown/indigo Great Rift dust lanes with wavelength-dependent reddening, Scutum/Cygnus/Carina/Cassiopeia/Orion star clouds, H-II emission knots, and 22,000 crisp circular pinpoint stars — designed to read clearly over **both** dark night skies and bright daytime location-scouting feeds.
- **3D Spherical Ribbon Mesh (`sky_sphere_service.dart` & `ar_camera_view.dart`)**:
  - `MilkyWayRibbonMesh`: constructs orthonormal Galactic-to-ENU frame `(g0, g90, nG)` via Gram-Schmidt orthogonalization from `MilkyWayData`, precomputing a `73 × 7` (`5°` lon × `~5°` lat) spherical mesh with smooth below-horizon attenuation (`horizonFade` transitioning `0.14 ↔ 1.0` across `vz ∈ [-0.08, +0.08]`).
  - Rendered with Sutherland-Hodgman 3D near-plane triangle clipping (`nearZ = 0.12`), cached `ui.ImageShader`, and `canvas.drawVertices(..., BlendMode.modulate, paint..blendMode = BlendMode.srcOver)`. Curves smoothly across the full sky dome even when the Galactic Core is behind the camera.

---

### 4. Natural 60° Lens FOV, Cover-Fit Camera, Zoom Coupling & Mobile Performance (`f4d879f`)

#### Root Causes
- Previous commits (`26aa094`, `d615c9c`) forced the 0.5x ultra-wide camera + `minZoom` and applied `fovH = 80°` to the portrait **short** edge (~118° vertical / ~124° diagonal fisheye mismatch), while `StackFit.expand` stretched the camera preview aspect ratio.
- `ARCameraView` initialized the rear camera on app launch even when `isActive == false` (Android defaults to Tab 2: 3D Compass), draining battery and letting camera OIS voice-coil magnets disturb the magnetometer.
- `Compass3DView` had no `isActive` lifecycle inside `IndexedStack`, fired `setState()` 50–150×/sec via 3 separate notifiers, recomputed 1,800+ `sin`/`cos` calls per frame, and returned `shouldRepaint => true`.
- `AROverlayPainter` allocated 50–100 `TextPainter.layout()` and 100+ `Paint` objects every frame, inverted off-screen pointers when `zc <= 0`, hid the top compass tape for `pitch > 30°`, and lacked viewport clipping (allowing geometry to bleed over the date header and timeline scrubber — caught live on the emulator!).

#### Technical Implementation
- **Natural Perspective & Cover-Fit (`ar_camera_view.dart`)**:
  - Selects standard 1x back camera + `1.0x` natural hardware zoom (clamped to `[minZoom, maxZoom]`), defaults to natural `60.0°` long-edge FOV (auto-populated from Camera2/AVFoundation intrinsics when available; slider `40°–85°`), preserves preview aspect ratio via `FittedBox(fit: BoxFit.cover)`, and couples overlay focal length directly to cover-crop scale × active zoom (`f_video * coverScale * zoom`) with 2-finger pinch-to-zoom + Trim-panel zoom slider.
  - Defers `_initCamera()` until `isActive == true`, pauses/resumes camera & sensors across tab switches and app lifecycle.
- **Painter & 3D Compass Optimizations (`ar_camera_view.dart`, `compass_3d_view.dart`, `main.dart`)**:
  - Wrapped `AROverlayPainter.paint()` in `canvas.clipRect(Offset.zero & size)`, added bounded 256-entry `_TextPainterCache`, static reusable `Paint`s, cached `CachedConstellationENU` + batched near-plane-clipped constellation paths, behind-camera-safe `_drawOffscreenPointer` (pointing along `(xc, -yc)` regardless of `zc` sign) with edge-disc non-overlap threshold, viewport-clamped Sun/Moon badges, and colliding hourly-pill suppression.
  - Added `isActive` lifecycle + single `ValueNotifier<Compass3DPose>` direct repainting + precomputed `_CompassGeometry` unit rings + per-frame `_FrameTransform` trig cache + `_CompassTextCache` + true `shouldRepaint` in `Compass3DView`.

---

### 5. Web PWA Natural FOV, SkySphere Wiring & Visibility-Aware Render Loop (`5ab9a6e`)

#### Root Causes
- Forced ultra-wide `0.5x` camera & `80°` FOV default in `ar_view.js`, `index.html`, and all 5 locales (`en`, `ja`, `vi`, `zh-CN`, `zh-TW`).
- `SkySphere` (`web/js/ar/sky_sphere.js`) was never wired into `ARView`, causing per-frame trig and altitude-parallel dash crawl.
- `app.js` rendered both `arView` and `compass3D` every `requestAnimationFrame` regardless of active tab or page visibility, and rewrote `btnFollow.innerHTML` 60×/sec.

#### Technical Implementation
- Defaulted `fovLong` & `fovH` to natural `60.0°` (migrating legacy `80°` and `66°` stored values while preserving custom calibrations), switched `startCamera()` to standard 1x zoom (`1.0` clamped to capabilities), and scaled `getFocalLengthPixels()` by `currentZoom`.
- Wired `SkySphere` into `ARView` with 3D near-plane clipped polylines (`_traceClippedCurve`) for horizon ring, altitude parallels, and densified Sun/Moon trajectories.
- Tightened `OrientationFusion` adaptive SLERP (`tauMin = 0.015s`, `tauMax = 0.100s`, `deadband = 0.08°`) with visibility-resume timestamp reset.
- Added `content-visibility: auto` + `contain-intrinsic-size` in `web/css/style.css` and direct `contentvisibilityautostatechange` listeners (with `IntersectionObserver` fallback), `document.hidden`, and active-tab gating in `web/js/ui/app.js` so `requestAnimationFrame` pauses completely when hidden/off-screen/on non-canvas tabs, plus diff-checked DOM updates eliminating 60Hz DOM thrashing.

---

### Pass 1 Verification Summary
- **Full automated suite (`./run_tests.sh`)**: 100% passing (C++ Core + C ABI tests, all Web PWA suites, `flutter analyze` 0 issues, 159/159 Flutter tests).
- **Android Emulator (`Pixel_10a`, API 37.2 x86_64)**: Verified live `TYPE_ROTATION_VECTOR` streaming with Hanoi WMM-2025 declination (`-1.5°` → `358°` North / `178°` South), undistorted cover-fit camera preview, `Lens FOV: 60° Natural`, 3D Compass, and Virtual/Line 3D Milky Way rendering; visually caught and resolved viewport clipping, texture anisotropy, daylight contrast, and edge-disc/pointer overlap.

---

## Pass 2 — Ephemeris Singularity Fixes, Zero-Alloc GPU Buffers, Sensor Threading & UX Upgrades

**Commits on `main`**: `fe33fd8`, `c48ce90`, `022a864`, `3a8be87`, `f980fb2`

### 1. Singularity-Free 3D Lunar Parallax, Smooth Horizon Refraction & Sub-Minute Lunar Events (`fe33fd8`)

#### Root Causes
- **Equator & Meridian `NaN` lunar parallax bug**: `calculate_moon_position` in C++, Dart fallback, and Web JS computed `g = atan(tan(phi) / cos(H))` and divided by `sin(g)`. At the Equator (`lat = 0°`), `sin(g) = 0 → NaN`, breaking Moon coordinates and rise/set times completely.
- **0.55° horizon refraction discontinuity**: `atmospheric_refraction` returned `0.0°` below `-1.0°` and abruptly jumped to `+0.55°` (`Saemundsson(-0.5°)`) at `-0.99°`, skipping straight across `-0.583°` (moonrise) and `-0.833°` (sunrise) with a non-physical step jump.
- **Coarse lunar event times**: Lunar transit was quantized to the 30-minute sample grid (±15 min error), and moonrise/moonset used a single linear chord across 30-minute intervals.

#### Technical Implementation
- Replaced the singular `g`/`sin(g)` approximation with **exact 3D vector topocentric parallax** across C++ (`cpp_core/src/landscape_engine.cpp`), Dart (`mobile_app/lib/engine/engine_ffi.dart`), and Web JS (`web/js/engine/astronomy.js`):
  ```
  x_t = cos(δ)·cos(H) - (1/r)·cos(φ)
  y_t = cos(δ)·sin(H)
  z_t = sin(δ) - (1/r)·sin(φ)
  topH = atan2(y_t, x_t),   topδ = atan2(z_t, hypot(x_t, y_t))
  ```
  Singularity-free everywhere on Earth (Equator, Poles, `H = ±90°`) and accurate even at lunar perigee.
- Added a **continuous linear taper** for Saemundsson atmospheric refraction across `[-2.0°, -0.5°]` (`r(-0.5°) * (alt + 2.0) / 1.5`), preserving identical visible-sky refraction for `alt >= -0.5°` while eliminating the `0.55°` horizon step discontinuity.
- Added **parabolic vertex refinement** for lunar transit and **6-step bisection refinement** (`< 0.5 min` precision) for moonrise/moonset across all three engines, plus Equator (`lat = 0°`), Polar (`lat = ±89.5°`), and refined moonrise altitude unit tests.

---

### 2. Native Background Sensor Thread, Magnetic Anomaly Detection & Zero-Alloc Pose Math (`c48ce90`)

#### Technical Implementation
- **Android (`MainActivity.kt`)**:
  - Moved `Sensor.TYPE_ROTATION_VECTOR` and `Sensor.TYPE_MAGNETIC_FIELD` registration off the Android main UI thread onto a dedicated background `HandlerThread("StellarVistaSensorThread")` with **latest-sample coalescing** (`AtomicReference` + `AtomicBoolean` posting to main `Looper`) so 100Hz HAL events never stall UI frames or build up stale latency queues.
  - Added **geomagnetic field-strength anomaly detection** (`|B| = sqrt(bx² + by² + bz²)`): Earth's field is `22–68 µT` worldwide; magnitudes outside `[16, 85] µT` downgrade accuracy to `UNRELIABLE` and outside `[20, 72] µT` cap accuracy at `LOW`, catching magnetic cases, metal tripod ballheads, and camera OIS distortion immediately even when Android HAL hasn't flagged it.
  - Enhanced `getBackCameraIntrinsics` on multi-focal logical devices to pick the standard 1x focal length closest to `~63°` long-edge FOV instead of blindly indexing element `0`.
- **Dart (`sensor_service.dart`)**:
  - Inlined Hamilton quaternion-to-matrix basis extraction directly in `poseFromDeviceQuaternion` (computing `Right`, `Up`, `Forward` directly into column-major `Matrix3` with zero temporary `Vector3` allocations per frame) and guarded legacy scalar `ValueNotifier` writes with a `1e-4` delta threshold.

---

### 3. AR Painter Zero-Alloc Vertex Buffers, Directional Chevrons & Live Drag Trim (`022a864`)

#### Technical Implementation
- **Zero-Allocation Milky Way GPU Vertex Pipeline (`ar_camera_view.dart`)**:
  - Replaced per-frame `Float64List`/`List<double>`/`Float32List.fromList` allocations in `_drawMilkyWayVirtual` with reusable static scratch buffers (`_mwCamX/Y/Z`, `_mwPosBuf`, `_mwUvBuf`, `_mwColorBuf`) passed via zero-copy `Float32List.sublistView` / `Int32List.sublistView`.
  - Added explicit **`vertices.dispose()`** inside `try/finally` immediately after `canvas.drawVertices(...)`, eliminating 60–120fps native Skia/Impeller vertex buffer retention until GC.
  - Hoisted remaining per-frame `Paint` allocations in `_drawTrajectory`, `_drawOffscreenPointer`, and `_drawMeteorShowers`.
- **Visual & Interaction Polish**:
  - Fixed constellation z-order so batched asterism lines draw **underneath** star glows, white star nodes, and constellation name pills.
  - Added directional arrow chevrons to off-screen pointers (clamped cleanly inside viewport margins) and added a violet **`🌌 MW Core`** off-screen pointer whenever Sagittarius A* is above the horizon.
  - Fixed 1-finger horizontal AR drag in live-sensor mode to smoothly call `SensorService().nudgeCalibration(...)` (persisting user heading trim after touch release, matching Web PWA), while keeping 2-axis manual pan when sensors are unavailable.

---

### 4. Photographer Quick-Jump Timeline Presets, Timelapse Speed & Lazy Scrubbing (`3a8be87`)

#### Technical Implementation
- **Quick-Jump Presets & Speed Cycle (`timeline_scrubber.dart`)**:
  - Added 1-tap photographer preset chips parsed directly from daily `SolarTimesData` (`🌅 Sunrise`, `☀️ Noon`, `✨ Golden`, `🌇 Sunset`, `🌌 Dark`) with active proximity highlighting (±12 min) and a `1x` / `2x` / `4x` timelapse speed toggle (`5 / 10 / 20 min` per tick).
- **Lazy Ephemeris Scrubbing (`main.dart`)**:
  - Deduplicated identical-minute slider events and tracked epoch staleness keys (`_mwEpochKey`, `_constEpochKey`, `_meteorEpochKey`, `_cometEpochKey`) so high-frequency 24h scrubbing skips hidden layers/tabs and recomputes lazily on toggle or tab switch (>60% less per-frame CPU work while scrubbing).

---

### 5. Web PWA `Compass3D` Zero-Trig + Dirty-Check & `ARView` Off-Screen Pointers + Zoom (`f980fb2`)

#### Technical Implementation
- **`web/js/ar/compass_3d.js`**:
  - Precomputed static unit-sphere horizon (`91` verts), altitude parallels (`30°`/`60°`), and compass ticks once at module load, added cached per-frame trig (`_ensureTrigCache`) and resize-cached radial gradients (`_rebuildGradients`), and added `>= 0.05°` pose dirty-checking in `setPose()` (0% CPU/GPU when stationary).
- **`web/js/ar/ar_view.js`**:
  - Added behind-camera-safe `drawOffscreenPointer` with directional arrow chevrons for Sun and Moon (parity with mobile).
  - Added 2-finger pinch zoom and desktop mouse-wheel zoom (`setZoom`) coupled to hardware camera zoom constraints or virtual optical focal length (`getFocalLengthPixels`).
  - Suppressed hourly trajectory pills colliding within `46px` of the active Sun/Moon disc, clamped Sun/Moon readout boxes inside the viewport, and cached the simulated sky vertical gradient on `resize()`.

---

### Pass 2 Verification Summary
- **Full automated suite (`./run_tests.sh`)**: 100% passing — C++ Core & C ABI (including Equator/Polar lunar parallax & refined moonrise), all 11 Web PWA test suites (including `Compass3D` dirty-check, `ARView` off-screen pointers & zoom, and Equator lunar tests), `flutter analyze` (0 issues), and **160/160 Flutter tests**.
- **Android Emulator (`Pixel_10a`, API 37.2 x86_64)**: Built debug APK with Pass 2 Kotlin/Dart changes, verified live AR Sky View with zero `logcat` errors, confirmed `☀️ Noon` 1-tap jump (jumping directly to `11:45`), `2x` timelapse control, constellation line-under-star z-order, and directional off-screen chevrons for `☀️ Sun`, `🌙 Moon`, and `🌌 MW Core`.

---

### Commit Index

| Pass | Commit | Scope | Summary |
|---|---|---|---|
| 1 | `9f918e0` | Ephemeris | Full degree-12 NOAA WMM-2025 declination (C++/Dart/JS), ENU constellation centroids, Dart sun refraction |
| 1 | `ede1e4b` | Sensors | Android `TYPE_ROTATION_VECTOR` & iOS `CMMotionManager` 3D quaternions, camera intrinsics, adaptive vsync SLERP |
| 1 | `f1ad8c9` | Milky Way | 1:1 isotropic `3600×320` Milky Way panorama & cached `73×7` 3D spherical ribbon mesh |
| 1 | `f4d879f` | Mobile | Natural `60°` lens FOV, cover-fit AR camera, zoom coupling, viewport clip, 3D Compass lifecycle & painter perf |
| 1 | `5ab9a6e` | Web PWA | Natural `60°` FOV, `SkySphere` caching, tighter SLERP, `content-visibility: auto` & visibility-aware RAF |
| Log | `7b44819` | Docs | Pass 1 technical engineering log |
| 2 | `fe33fd8` | Ephemeris | Singularity-free 3D lunar parallax, smooth horizon refraction, parabolic transit & bisected moonrise/moonset |
| 2 | `c48ce90` | Sensors | Android background sensor `HandlerThread`, magnetic anomaly detection, multi-focal 1x FOV, zero-alloc pose math |
| 2 | `022a864` | Mobile AR | Zero-alloc reusable Milky Way GPU buffers + `vertices.dispose()`, directional chevrons, MW Core pointer, live drag trim |
| 2 | `3a8be87` | Mobile UX | Quick-jump photographer timeline presets, timelapse speed selector & lazy ephemeris scrubbing |
| 2 | `f980fb2` | Web PWA | Zero-trig dirty-checked `Compass3D`, behind-camera-safe AR off-screen pointers & pinch/wheel zoom |

