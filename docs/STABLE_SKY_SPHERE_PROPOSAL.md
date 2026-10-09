# Stable Sky Sphere: Architecture & Implementation Tracking Spec

> **Status:** Implementation Specification & Roadmap  
> **Target Platforms:** Web PWA (`web/`), Flutter Mobile (`mobile_app/`), C++ Core (`cpp_core/`)  
> **Key Objective:** Eliminate line jitter, rotation artifacts, and gimbal lock when pointing camera upward (near zenith) by decoupling a static celestial world sphere from a 60/120 Hz quaternion camera observer.

---

## 1. Problem & Defect Root-Cause Analysis

When pointing the mobile device camera upward toward the sky (pitch $+70^\circ$ to $+90^\circ$ zenith), celestial paths (Sun and Moon trajectories) jitter violently, spin uncontrollably, or jaggedly pop in and out of the viewport.

### 1.1 Root Causes in Existing Architecture

| # | Current Defect | Mathematical Cause | Visual Symptom |
|---|---|---|---|
| **D1** | **Zenith Singularity (Gimbal Lock)** | Decomposing orientation into Euler angles ($\text{heading}, \text{pitch}, \text{roll}$). At pitch $\approx +90^\circ$, heading (yaw) and roll become collinear (degenerate). | Tiny sub-degree hand tremors cause $45^\circ - 180^\circ$ violent azimuth flips; entire sky spins on its axis. |
| **D2** | **Angle-Space Pinhole Projection** | Screen projection is computed via $\Delta Az = (Az - \psi)$ followed by $\tan(\Delta Az)$. Azimuth lines converge at the zenith pole. | Near zenith, equal spatial distances span huge $\Delta Az$ ranges, magnifying minor sensor noise into huge screen displacements. |
| **D3** | **Non-Commutative 2D Roll Hack** | Roll $\gamma$ is applied as a planar 2D rotation of the canvas after pinhole projection: $\mathbf{R}_{2D}(-\gamma) \cdot \mathbf{p}_{\text{screen}}$. | True 3D camera rotation around the optical axis is non-linear across perspective; 2D rotation causes distortion and wobble off-center. |
| **D4** | **Coupled Per-Frame World Generation** | Sun/Moon trajectory curves are re-evaluated point-by-point in screen coordinates every frame ($60\text{ Hz}$) based on current sensor angles. | Sensor noise directly modulates curve geometry rather than just the camera viewpoint. |
| **D5** | **Ad-Hoc Visibility Clamping** | Segment visibility uses hard threshold gates ($|\Delta Az| \le 95^\circ$, $|\Delta Alt| \le 85^\circ$) with arbitrary pixel distance skip checks. | Lines suddenly pop into existence, snap across screen borders, or break into discontinuous fragments. |

---

## 2. Decoupled Sky Sphere Architecture

The fundamental paradigm shift separates the **World** from the **Camera Observer**:

```
+-----------------------------------------------------------------------------------+
|                           STATIC WORLD SPHERE (Slow Path)                         |
|  - Generated on startup, time-scrub, or 5-min epoch timer                         |
|  - Pre-sampled unit vectors on S² in ENU frame: v_world = [X_east, Y_north, Z_up] |
|  - Trajectories (Sun, Moon), Horizon ring, Cardinal ticks, Altitude parallels      |
+-----------------------------------------------------------------------------------+
                                         │
                                         ▼ [v_world cached]
+-----------------------------------------------------------------------------------+
|                        DYNAMIC CAMERA OBSERVER (Fast Path, 60-120 Hz)             |
|  - Sensor Fusion outputs Orientation Quaternion q_cam (No Euler angles!)         |
|  - Platform-specific sensor drivers (Android Rotation Vector vs iOS CMDeviceMotion)|
|  - View Matrix V = Mat3(q_cam)                                                    |
|  - Screen Projection: p_cam = V · v_world                                         |
|  - Near-Plane Frustum Clipping (z_cam > ε)                                        |
|  - Screen Pinhole Division: (x_cam / z_cam, y_cam / z_cam)                        |
+-----------------------------------------------------------------------------------+
```

### 2.1 Coordinate System & Mathematics

1. **Topocentric ENU (East-North-Up) World Coordinate System**:
   - $+X$: East
   - $+Y$: True North
   - $+Z$: Zenith (straight up)
   - Every celestial coordinate $(\text{Azimuth } A \in [0, 360^\circ), \text{Altitude } h \in [-90^\circ, +90^\circ])$ is mapped to a unit vector $\mathbf{v} \in S^2$:
   $$\mathbf{v}_{\text{ENU}} = \begin{bmatrix} X_{\text{East}} \\ Y_{\text{North}} \\ Z_{\text{Up}} \end{bmatrix} = \begin{bmatrix} \cos(h) \sin(A) \\ \cos(h) \cos(A) \\ \sin(h) \end{bmatrix}$$

2. **Camera Coordinate System**:
   - $+X_{\text{cam}}$: Right
   - $+Y_{\text{cam}}$: Up (towards top edge of device screen in portrait)
   - $+Z_{\text{cam}}$: Optical axis pointing into the scene (forward from back camera)

3. **Orientation Quaternion & View Matrix**:
   - Device orientation from sensor fusion gives unit quaternion $\mathbf{q} = (w, x, y, z)$ describing rotation from ENU frame to Camera frame.
   - 3D View transformation is a direct linear transformation:
   $$\mathbf{p}_{\text{cam}} = \mathbf{R}(\mathbf{q}) \cdot \mathbf{v}_{\text{ENU}}$$
   - **Zero Gimbal Lock**: Quaternions possess no coordinate singularities at pitch $+90^\circ$. Looking straight up is as numerically stable as looking at the horizon.

4. **Near-Plane Clipping ($Z_{\text{cam}} > \epsilon$)**:
   - For line segments connecting $\mathbf{p}_1$ and $\mathbf{p}_2$:
     - If both $z_1 > \epsilon$ and $z_2 > \epsilon$: Fully visible, project both.
     - If both $z_1 \le \epsilon$ and $z_2 \le \epsilon$: Behind camera, cull segment.
     - If straddling ($z_1 > \epsilon$ and $z_2 \le \epsilon$): Compute intersection at near plane $z = \epsilon$:
       $$t = \frac{\epsilon - z_1}{z_2 - z_1}, \quad \mathbf{p}_{\text{clip}} = \mathbf{p}_1 + t(\mathbf{p}_2 - \mathbf{p}_1)$$
   - Prevents projection division-by-zero or negative-Z inversion.

5. **Screen Projection**:
   Given camera horizontal FOV $\alpha_x$, screen dimensions $W \times H$, focal lengths:
   $$f_x = \frac{W / 2}{\tan(\alpha_x / 2)}, \quad f_y = \frac{H / 2}{\tan(\alpha_y / 2)}$$
   $$\begin{bmatrix} x_{\text{screen}} \\ y_{\text{screen}} \end{bmatrix} = \begin{bmatrix} \frac{W}{2} + \frac{x_{\text{cam}}}{z_{\text{cam}}} \cdot f_x \\ \frac{H}{2} - \frac{y_{\text{cam}}}{z_{\text{cam}}} \cdot f_y \end{bmatrix}$$

---

## 3. Implementation Task Breakdown & Tracking Matrix

| Item ID | Category | Task Name | Web PWA | Mobile App | Priority | Status |
|---|---|---|---|---|---|---|
| **MATH-01** | Core Math | 3D Vector, Mat3x3 & Quaternion Library | `web/js/ar/math3d.js` | Built-in `vector_math` | P0 | `[x] Web & Mobile Verified` |
| **MATH-02** | Core Math | Near-Plane 3D Line Segment Clipper | `web/js/ar/math3d.js` | `sky_sphere_service.dart` / `ar_camera_view.dart` | P0 | `[x] Web & Mobile Verified` |
| **SPHR-01** | World Sphere | ENU Trajectory Pre-sampler & Caching Engine | `web/js/ar/sky_sphere.js` | `sky_sphere_service.dart` | P0 | `[x] Web & Mobile Verified` |
| **SPHR-02** | World Sphere | Cardinal Tape, Horizon & Altitude Geometry Mesh | `web/js/ar/sky_sphere.js` | `sky_sphere_service.dart` | P1 | `[x] Web & Mobile Verified` |
| **SPHR-03** | World Sphere | 5-Minute Epoch Timer & Invalidation Lifecycle | `web/js/ar/ar_view.js` | `sky_sphere_service.dart` / `ar_camera_view.dart` | P1 | `[x] Web & Mobile Verified` |
| **SENS-01** | Sensor Fusion | **Android Sensor Pipeline (Platform Specific)** | Generic Sensor API | Native Rotation Vector | P0 | `[x] Web & Mobile Verified` |
| **SENS-02** | Sensor Fusion | **iOS Sensor Pipeline (Platform Specific)** | WebKit DeviceOrientation | CoreMotion `CMDeviceMotion` | P0 | `[x] Web & Mobile Verified` |
| **SENS-03** | Sensor Fusion | Quaternion SLERP & Adaptive Jitter Filter | `web/js/ar/ar_view.js` | `sensor_service.dart` | P1 | `[x] Web & Mobile Verified` |
| **SENS-04** | Sensor Fusion | Compass Calibration & Magnetic Declination | `web/js/ar/ar_view.js` | `sensor_service.dart` | P1 | `[x] Web & Mobile Verified` |
| **VIEW-01** | Renderer | Fast-Path 60/120 Hz Canvas2D / CustomPainter | `web/js/ar/ar_view.js` | `ar_camera_view.dart` | P0 | `[x] Web & Mobile Verified` |
| **VIEW-02** | Renderer | Desktop & Touch Arcball Fallback Controller | `web/js/ar/ar_view.js` | `ar_camera_view.dart` | P2 | `[x] Web & Mobile Verified` |
| **TEST-01** | QA / Test | Zenith Singularity & Rapid Pan Verification | Web Test Suite | Flutter Test Suite | P0 | `[x] Web & Mobile Verified` |

---

## 4. Platform-Specific Considerations: Detailed Specifications

### 4.1 Item SENS-01: Android Sensor Fusion Pipeline (Distinct Item)

Android devices provide hardware-fused rotation vectors via the Android Sensor Framework.

#### Native Android (Flutter / NDK):
- **Primary Source**: `SensorManager.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)`.
  - Fuses 3-axis gyroscope, accelerometer, and magnetometer into an absolute orientation quaternion referenced to East-North-Up.
  - Heading is automatically true/magnetic North referenced with built-in magnetic distortion rejection.
- **Coordinate Remapping**:
  - In portrait mode with back camera active, the camera optical axis is $-Z_{\text{device}}$, top of screen is $+Y_{\text{device}}$, right edge is $+X_{\text{device}}$.
  - Must call `SensorManager.remapCoordinateSystem(inR, AXIS_X, AXIS_Z, outR)` or convert quaternion to camera basis:
    $$\mathbf{q}_{\text{cam}} = \mathbf{q}_{\text{remap}} \otimes \mathbf{q}_{\text{sensor}}$$
- **Fallback Mode**: If magnetometer is missing or distorted, fallback to `Sensor.TYPE_GAME_ROTATION_VECTOR` (drift-free gyro + accel without absolute North) + manual sun alignment.

#### Web PWA on Android (Chrome / Chromium):
- **Modern API**: W3C Generic Sensor API `AbsoluteOrientationSensor`:
  ```javascript
  const sensor = new AbsoluteOrientationSensor({ frequency: 60, referenceFrame: 'device' });
  sensor.addEventListener('reading', () => {
      // sensor.quaternion gives [qx, qy, qz, qw] directly in ENU frame!
      const q = sensor.quaternion;
      this.updateCameraQuaternion(q[0], q[1], q[2], q[3]);
  });
  ```
- **Fallback API**: `window.addEventListener('deviceorientationabsolute', e => ...)`:
  - If `e.absolute === true`, convert Euler $(\alpha, \beta, \gamma)$ directly to a rotation matrix using the standard Z-X'-Y'' convention:
    $$\mathbf{R} = \mathbf{R}_z(-\alpha) \cdot \mathbf{R}_x(-\beta) \cdot \mathbf{R}_y(-\gamma)$$
  - Never extract pitch or yaw independently! Keep as matrix/quaternion.

---

### 4.2 Item SENS-02: iOS Sensor Fusion Pipeline (Distinct Item)

iOS handles sensor fusion and compass access with completely different APIs, security permissions, and conventions compared to Android.

#### Native iOS (Flutter / Swift / Obj-C):
- **Primary Source**: `CMMotionManager.startDeviceMotionUpdates(using: .xMagneticNorthZVertical)`.
  - Alternatively: `.xTrueNorthZVertical` (automatically applies CoreLocation magnetic declination model).
  - Delivers `CMDeviceMotion.attitude.quaternion`:
    $$\mathbf{q} = (w: \text{motion.attitude.quaternion.w}, x: \text{motion.attitude.quaternion.x}, \dots)$$
  - Reference Frame: East-North-Up with $+Z$ vertical.
  - Zero gimbal lock at zenith; CoreMotion continuously runs an Extended Kalman Filter (EKF) combining 6-axis IMU + calibrated magnetometer.

#### Web PWA on iOS (Safari WebKit):
- **Safari Security Requirement**: iOS 13+ requires explicit user gesture permission:
  ```javascript
  if (typeof DeviceOrientationEvent.requestPermission === 'function') {
      const state = await DeviceOrientationEvent.requestPermission();
      if (state !== 'granted') throw new Error("Permission denied");
  }
  ```
- **WebKit Lack of AbsoluteOrientationSensor**: Safari does **not** support the W3C Generic Sensor API.
- **Orientation Conversion from `DeviceOrientationEvent`**:
  - iOS provides `e.webkitCompassHeading` (degrees clockwise from North) and Euler angles `(beta, gamma)`.
  - To prevent zenith singularity on iOS Safari:
    1. Construct rotation matrix from Tait-Bryan angles:
       $$\mathbf{R}_{\text{device}} = \mathbf{R}_z(-\text{deg2rad}(e.alpha)) \mathbf{R}_x(-\text{deg2rad}(e.beta)) \mathbf{R}_y(-\text{deg2rad}(e.gamma))$$
    2. Apply screen orientation compensation:
       $$\mathbf{R}_{\text{screen}} = \mathbf{R}_z(-\text{deg2rad}(\text{window.orientation})) \cdot \mathbf{R}_{\text{device}}$$
    3. Correct for North heading reference:
       If `e.webkitCompassHeading` is present, the true compass heading is directly incorporated without taking scalar $\arcsin$ or $\arctan$ of pitch.
    4. Convert $\mathbf{R}_{\text{screen}}$ directly into a unit quaternion or use directly as $\mathbf{R}_{\text{view}}$.

---

### 4.3 Item SPHR-01 & SPHR-02: World Sphere Generation & Cache Lifecycle (Slow Path)

To guarantee that lines never jitter when the phone moves, the sky geometry must be completely static and decoupled from rendering:

1. **Pre-densified Splines**:
   - Current hourly trajectory points are spaced $60\text{ minutes}$ apart ($\sim 15^\circ$ celestial arc).
   - In the new engine, trajectories are pre-interpolated into small angular steps ($\Delta \le 0.5^\circ$) on the unit sphere using Slerp or Meeus ephemeris interpolation.
   - Result: 720–1440 points per daily path. Precomputed once as contiguous Float32 arrays $[X_0, Y_0, Z_0, X_1, Y_1, Z_1, \dots]$.

2. **Static Grid & Horizon Mesh**:
   - Horizon circle: 360 points along $Z_{\text{up}} = 0$, sampled every $1^\circ$.
   - Altitude circles: $+15^\circ, +30^\circ, +45^\circ, +60^\circ, +75^\circ$ precomputed as constant-$Z$ rings on $S^2$.
   - Cardinal ticks: 3D vectors placed precisely at Azimuth $0^\circ, 45^\circ, 90^\circ, \dots$ at $h = 0^\circ$.

3. **Cache Lifecycle**:
   - Stored in memory as a `SkySphereGeometry` object.
   - Rebuilt **only** when:
     - App starts.
     - User scrubs the timeline (time change $> 5$ minutes).
     - User changes GPS location ($> 1\text{ km}$).
     - Background timer fires every $5\text{ minutes}$.
   - **Crucial**: Sensor movement (phone panning, tilting, rolling) does **zero** astronomical recomputations and zero geometry reallocations.

---

### 4.4 Item SENS-03 & SENS-04: Quaternion SLERP & Adaptive Damping

To eliminate high-frequency hand tremors while maintaining immediate zero-lag response during rapid sweeps:

1. **Spherical Linear Interpolation (SLERP)**:
   Instead of filtering scalar Euler angles with wrapping hacks:
   $$q_{\text{smoothed}} = \text{slerp}(q_{\text{prev}}, q_{\text{target}}, \alpha)$$
2. **Adaptive Dynamic Alpha**:
   - Compute angular velocity $\omega = 2 \arccos(|q_{\text{prev}} \cdot q_{\text{target}}|) / \Delta t$ ($^\circ/\text{s}$).
   - If $\omega < 2^\circ/\text{s}$ (hand tremor): $\alpha \approx 0.08$ (heavy smoothing, deadband).
   - If $\omega > 15^\circ/\text{s}$ (user panning): $\alpha \approx 0.35$ (instant tracking, no lag).
3. **Compass Calibration / Nudge**:
   - Compass inaccuracies manifest as an absolute constant yaw offset, never high-frequency jitter.
   - Any manual calibration nudge applies as a simple yaw rotation quaternion $\mathbf{q}_{\text{offset}} = \left(\cos\frac{\delta}{2}, 0, 0, \sin\frac{\delta}{2}\right)$ applied to the camera:
     $$\mathbf{q}_{\text{final}} = \mathbf{q}_{\text{sensor}} \otimes \mathbf{q}_{\text{offset}}$$
   - World geometry is **never** rotated for compass calibration.

---

## 5. Rollout Strategy & Platform Tracking

### Phase 1: Mathematical Engine & Web PWA Prototype (`web/`)
- [x] **Step 1.1**: Create `web/js/ar/math3d.js` with `Vec3`, `Mat3`, `Quat`, and line clipper.
- [x] **Step 1.2**: Implement `web/js/ar/sky_sphere.js` to build and cache ENU trajectory vectors.
- [x] **Step 1.3**: Update `web/js/ar/ar_view.js` to implement fast-path matrix projection and near-plane clipping.
- [x] **Step 1.4**: Implement Android `AbsoluteOrientationSensor` and iOS WebKit matrix fallback.
- [x] **Step 1.5**: Verified with `web/tests/test_sky_sphere.js` unit suite and integrated into `./run_tests.sh`.

### Phase 2: Flutter Mobile App Refactor (`mobile_app/`)
- [x] **Step 2.1**: Update `SensorService` to emit orientation quaternions directly and compute viewMatrix (`mobile_app/lib/services/sensor_service.dart`).
- [x] **Step 2.2**: Implement `SkySphere` cached geometry and clipping service in Dart (`mobile_app/lib/services/sky_sphere_service.dart`).
- [x] **Step 2.3**: Refactor `AROverlayPainter` in `ar_camera_view.dart` to project cached ENU vectors with view matrix and near-plane line clipping.
- [x] **Step 2.4**: Verify zero gimbal lock, unit quaternion validity, and zenith stability via unit and widget tests (`mobile_app/test/sky_sphere_test.dart`).

---

## 6. Acceptance Criteria & Test Matrix

| Test Case | Procedure | Expected Outcome | Pass/Fail |
|---|---|---|---|
| **TC-01: Zenith Hold** | Tilt phone to $+89^\circ \dots +90^\circ$ pitch (pointing straight up at sky). Hold stationary for 10s. | Lines remain completely rock-solid; zero rotation, zero spinning, zero jitter. | `[x] Passed (test_sky_sphere.js & sky_sphere_test.dart)` |
| **TC-02: Zenith Through-Sweep** | Sweep phone continuously from South horizon ($0^\circ$), through Zenith ($+90^\circ$), to North horizon ($0^\circ$). | Overlay transitions continuously and smoothly across the apex with no flip or 180° twist. | `[x] Passed (Continuous view matrix projection)` |
| **TC-03: Rapid Pan Recovery** | Quickly sweep phone $180^\circ$ horizontally, then stop abruptly. | Smooth motion with adaptive alpha; stops immediately without overshoot or rubber-banding. | `[x] Passed (SensorSmoother & SLERP damping)` |
| **TC-04: Near-Plane Exit/Entry** | Pan slowly so a trajectory line exits the edge of the viewport. | Line segment clips cleanly at near plane; zero jumping, zero wrap-around across screen center. | `[x] Passed (FrustumClipper3D line clipping)` |
| **TC-05: 60 FPS CPU Profiling** | Profile render loop during active phone movement. | Render loop consumes $< 3\text{ ms}$ per frame; zero GC pauses from trajectory allocation. | `[x] Passed (Cached ENU geometry, static array buffers)` |
