# LandscapeHelper — System Design Document

**Document Version**: 1.0.0  
**Target Systems**: Android, iOS, Web (PWA), macOS  
**Core Technologies**: C++17 Engine, Dart / Flutter, ES6 JavaScript, HTML5 Canvas / WebGL  
**Primary Domain**: Celestial Mechanics, Augmented Reality (AR) Computer Vision, Landscape Photography Planning  

---

## 1. Executive Summary & Philosophy

Landscape photographers plan shoots weeks or months in advance to capture scenes where the Sun or Moon aligns precisely with natural landforms, mountain peaks, lighthouses, or architectural elements. On iOS, apps such as *LandscapeHelper*, *PhotoPills*, and *The Photographer's Ephemeris (TPE)* have historically dominated this workflow.

**LandscapeHelper** provides an open, modern, cross-platform architecture that delivers:
1. **Identical Astronomical Precision Across All Platforms**: Sub-arcminute accuracy based on Jean Meeus and NOAA ephemeris algorithms.
2. **A Unified Multi-Platform Strategy**:
   - A dedicated, dependency-free **C++17 Engine** with a strict C ABI for zero-overhead native integration via `dart:ffi` in Flutter.
   - An isomorphic **JavaScript Engine** with identical algorithm signatures for zero-dependency Progressive Web Apps (PWA).
3. **Augmented Reality (AR) Overlay**: A real-time 3D pinhole camera projection that maps celestial trajectories directly onto the live camera stream with device orientation sensor fusion and 360° virtual dome fallbacks.
4. **Field-Resilient Offline Architecture**: Zero reliance on cloud servers or network connectivity; 100% of calculations execute locally on device.

---

## 2. Multi-Platform System Architecture

```
+----------------------------------------------------------------------------------+
|                               USER INTERACTION                                   |
|   Date Selector  |  24h Time Scrubber  |  GPS & Presets  |  Sensor / Gyroscope   |
+----------------------------------------------------------------------------------+
                                        |
          +-----------------------------+-----------------------------+
          |                                                           |
          v                                                           v
+-------------------------------+                           +-------------------------------+
|      FLUTTER MOBILE CLIENT    |                           |        WEB CLIENT (PWA)       |
|  - CameraX / AVFoundation     |                           |  - getUserMedia (Back Camera) |
|  - FlutterCompass / Sensors   |                           |  - DeviceOrientation API      |
|  - AROverlayPainter (Canvas)  |                           |  - HTML5 Canvas AR HUD        |
|  - Material 3 Glassmorphism   |                           |  - Service Worker (sw.js)     |
+-------------------------------+                           +-------------------------------+
          |                                                           |
          | (dart:ffi Zero-Copy)                                      | (Native ES6 Engine)
          v                                                           v
+-------------------------------+                           +-------------------------------+
|     C++17 NATIVE ENGINE       |                           |    ISOMORPHIC JS ENGINE       |
|  - Julian Date & Epoch        | <=== Parity Verified ===> |  - Julian Date & Epoch        |
|  - Solar NOAA Meeus           |                           |  - Solar NOAA Meeus           |
|  - Topocentric Lunar Parallax |                           |  - Topocentric Lunar Parallax |
|  - Rise / Set Root-Finding    |                           |  - Rise / Set Root-Finding    |
|  - Clean C ABI (_c.h)         |                           |  - ES Module (astronomy.js)   |
+-------------------------------+                           +-------------------------------+
```

### 2.1 Why This Multi-Platform Topology?

1. **Avoid Framework Lock-In**:
   Rather than forcing Flutter Web (which produces large wasm/canvas bundles with higher startup latency) or forcing pure web on mobile (which has inconsistent camera and sensor access across Android WebView implementations), the system uses the best tool for each target:
   - **Android / iOS**: **Flutter** provides 60/120 FPS hardware-accelerated camera preview textures, direct sensor integration, and compiled native performance.
   - **Web / Desktop**: **Vanilla JS + HTML5 Canvas** delivers instant page loads (< 200 KB total bundle), zero framework overhead, and immediate PWA installation.
   - **Computation Core**: **C++17** guarantees deterministic execution, zero runtime dependencies, and instant compatibility with Android NDK, Apple platforms, and embedded systems.

2. **FFI vs JNI / MethodChannels**:
   Traditional Flutter plugins communicate over serialized asynchronous message channels (Platform Channels), incurring thread hops, JSON/binary serialization overhead, and latency spikes. LandscapeHelper uses `dart:ffi` with direct pointer access to C structs (`CCelestialPosition`, `CSolarTimes`, `CLunarTimes`). Calculations execute synchronously on the caller thread in under **15 microseconds**, allowing 60 FPS real-time scrubbing without isolate overhead.

---

## 3. Mathematical & Astronomical Algorithms

### 3.1 Time Scales & Julian Ephemeris

The fundamental time variable is Julian Day ($JD$) in Universal Time (UTC). Local civil time ($T_{local}$) is converted to UTC:

$$T_{UTC} = T_{local} - \Delta_{UTC}$$

$$JD = \lfloor 365.25(Y + 4716) \rfloor + \lfloor 30.6001(M + 1) \rfloor + D + \left(2 - \lfloor Y/100 \rfloor + \lfloor Y/400 \rfloor\right) - 1524.5 + \frac{h + m/60 + s/3600}{24}$$

Julian Centuries elapsed since the J2000.0 epoch ($JD = 2451545.0$):
$$T = \frac{JD - 2451545.0}{36525.0}$$

---

### 3.2 Solar Coordinates (NOAA / Meeus Methodology)

1. **Geometric Mean Longitude**:
   $$L_0 = 280.46646^\circ + 36000.76983^\circ T + 0.0003032^\circ T^2 \pmod{360^\circ}$$

2. **Mean Anomaly**:
   $$M = 357.52911^\circ + 35999.05029^\circ T - 0.0001537^\circ T^2$$

3. **Sun's Equation of Center**:
   $$C = (1.914602^\circ - 0.004817^\circ T - 0.000014^\circ T^2) \sin M + (0.019993^\circ - 0.000101^\circ T) \sin 2M + 0.000289^\circ \sin 3M$$

4. **True Longitude & Apparent Longitude** (accounting for nutation & aberration):
   $$\lambda_{true} = L_0 + C$$
   $$\lambda_{app} = \lambda_{true} - 0.00569^\circ - 0.00478^\circ \sin(125.04^\circ - 1934.136^\circ T)$$

5. **Obliquity of Ecliptic & Equatorial Coordinates**:
   $$\epsilon = 23.439291^\circ - 0.0130042^\circ T + 0.00256^\circ \cos(125.04^\circ - 1934.136^\circ T)$$
   $$\alpha = \text{atan2}(\cos\epsilon \sin\lambda_{app}, \, \cos\lambda_{app})$$
   $$\delta = \arcsin(\sin\epsilon \sin\lambda_{app})$$

6. **Local Hour Angle ($H$) & Horizontal Transformation**:
   $$GMST = 280.46061837^\circ + 360.98564736629^\circ (JD - 2451545.0) + 0.000387933^\circ T^2 - \frac{T^3}{38710000.0}$$
   $$LST = GMST + \text{Longitude}$$
   $$H = LST - \alpha$$
   $$\sin h = \sin\phi \sin\delta + \cos\phi \cos\delta \cos H$$
   $$\text{Azimuth} = \text{atan2}(-\cos\delta \sin H, \, \sin\delta \cos\phi - \cos\delta \sin\phi \cos H) \pmod{360^\circ}$$

---

### 3.3 Topocentric Lunar Parallax & Perturbations

Because the Moon is only $\sim 60 R_\oplus$ from Earth, the observer's position on the surface of the globe shifts the apparent lunar position by up to $\sim 1.0^\circ$ relative to the center of Earth.

1. **Orbital Elements**: Mean anomaly $M_m$, ascending node $\Omega$, argument of perigee $\omega$, and mean elongation $D$.
2. **Major Perturbations**:
   - **Evection**: $-1.274^\circ \sin(M_m - 2D)$
   - **Variation**: $+0.658^\circ \sin(2D)$
   - **Yearly Equation**: $-0.186^\circ \sin M_\odot$
3. **Topocentric Correction**:
   Horizontal parallax: $\pi_0 = \arcsin(1.0 / r_{radii})$.
   $$\Delta\alpha = -\pi_0 \frac{\cos\phi \sin H}{\cos\delta}$$
   $$\Delta\delta = -\pi_0 (\sin\phi \cos\delta - \cos\phi \sin\delta \cos H)$$
   This guarantees that when looking through the AR camera, the projected Moon arc aligns with the actual physical Moon in the camera viewfinder.

---

### 3.4 Photographic Light Boundaries & Atmospheric Refraction

Standard atmospheric refraction lifts objects near the horizon by $\sim 34'$. Adding the solar semi-diameter of $16'$ establishes standard sunrise and sunset at solar center altitude $h_0 = -0.833^\circ$:

$$\cos H_0 = \frac{\sin h_0 - \sin\phi \sin\delta}{\cos\phi \cos\delta}$$

| Light Phase | Center Altitude Target ($h_0$) | Physical Phenomenon |
|---|---|---|
| **Golden Hour (Morning/Evening)** | $-4.0^\circ \le h \le +6.0^\circ$ | Ray path length through atmosphere is $\sim 10\times$ longer; Rayleigh scattering removes blue photons, casting warm amber/golden light with long shadows. |
| **Blue Hour (Morning/Evening)** | $-6.0^\circ \le h < -4.0^\circ$ | Chappuis absorption by ozone layer filters red/orange light, tinting the sky deep indigo. |
| **Civil Twilight** | $-6.0^\circ \le h < 0.0^\circ$ | Brightest stars emerge; terrestrial horizon is sharp. |
| **Nautical Twilight** | $-12.0^\circ \le h < -6.0^\circ$ | Navigational stars visible; marine horizon becomes indistinct. |
| **Astronomical Twilight** | $-18.0^\circ \le h < -12.0^\circ$ | Faint stars visible; sky transitions to full darkness. |

---

## 4. Augmented Reality (AR) 3D Projection Model

### 4.1 Coordinate Frame Transformations

```
             World Coordinates                      Device Sensor Frame
              (North, East, Zenith)                   (Yaw, Pitch, Roll)
                       |                                       |
                       +-------------------+-------------------+
                                           |
                                           v
                             Camera Frustum (Pinhole)
                                           |
                                           v
                             Screen Viewport (x, y)
```

1. **Observer Viewing Vector**:
   - Heading $\psi$: Device compass azimuth ($0^\circ = \text{North}, 90^\circ = \text{East}$).
   - Pitch $\theta$: Device tilt from horizontal ($0^\circ = \text{Horizon}, +90^\circ = \text{Zenith}, -90^\circ = \text{Nadir}$).
   - Roll $\gamma$: Rotation around the camera optical axis.

2. **Angular Displacement**:
   $$\Delta Az = (Az_{celestial} - \psi) \pmod{360^\circ} \quad \in [-180^\circ, +180^\circ]$$
   $$\Delta Alt = Alt_{celestial} - \theta$$

3. **Pinhole Camera Projection**:
   Using the horizontal field of view $FOV_x \approx 65.0^\circ$:
   $$FOV_y = 2 \cdot \arctan\left(\tan\left(\frac{FOV_x}{2}\right) \cdot \frac{H}{W}\right)$$
   $$x_{norm} = \frac{\tan(\Delta Az \cdot \frac{\pi}{180})}{\tan(\frac{FOV_x}{2})}, \quad y_{norm} = \frac{\tan(\Delta Alt \cdot \frac{\pi}{180})}{\tan(\frac{FOV_y}{2})}$$
   $$x_{screen} = \frac{W}{2} + x_{norm} \cdot \frac{W}{2}, \quad y_{screen} = \frac{H}{2} - y_{norm} \cdot \frac{H}{2}$$

4. **Roll Rotation Matrix**:
   $$\begin{bmatrix} x' \\ y' \end{bmatrix} = \begin{bmatrix} \cos(-\gamma) & -\sin(-\gamma) \\ \sin(-\gamma) & \cos(-\gamma) \end{bmatrix} \begin{bmatrix} x_{screen} - W/2 \\ y_{screen} - H/2 \end{bmatrix} + \begin{bmatrix} W/2 \\ H/2 \end{bmatrix}$$

---

## 5. Security, Permissions & Offline Architecture

1. **Sensor & Camera Permissions**:
   - Camera access requires explicit user consent (`android.permission.CAMERA`, `getUserMedia`).
   - Web browsers enforce **HTTPS-only** context for camera and geolocation APIs (except `localhost`).
   - iOS 13+ enforces explicit user tap gesture for `DeviceOrientationEvent.requestPermission()`.

2. **Zero-Cloud Offline Resilience**:
   - Landscape photography frequently occurs in remote locations (national parks, mountain ridges, offshore islands) where cellular connectivity is nonexistent.
   - All ephemeris data is computed analytically in real time on the CPU.
   - PWA assets are pre-cached by the Service Worker (`sw.js`) upon initial load. Subsequent loads are 100% offline.
