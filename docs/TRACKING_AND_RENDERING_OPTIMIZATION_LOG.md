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
