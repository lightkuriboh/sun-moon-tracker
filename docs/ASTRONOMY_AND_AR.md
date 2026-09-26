# Astronomical Algorithms & AR Projection Guide

This document details the mathematical algorithms and projection geometry implemented across the **C++ Core Engine** (`cpp_core/`), the **Flutter Mobile App** (`mobile_app/`), and the **Web PWA** (`web/`).

---

## 1. Astronomical Coordinate System & Algorithms

All ephemeris calculations follow the standard references:
- **Jean Meeus**, *Astronomical Algorithms* (2nd Edition, Willmann-Bell).
- **NOAA**, *Solar Calculation Methodology* (Earth System Research Laboratories).

### 1.1 Time & Epoch Conversion

Calculations operate internally on **Julian Days (JD)** and Julian Centuries $T$ elapsed since the standard epoch **J2000.0** (2000 January 1.5 TD = JD 2451545.0):

$$JD = \lfloor 365.25(Y + 4716) \rfloor + \lfloor 30.6001(M + 1) \rfloor + D + B - 1524.5 + \frac{h + m/60 + s/3600 - \Delta_{UTC}}{24}$$

where $B = 2 - A + \lfloor A / 4 \rfloor$ and $A = \lfloor Y / 100 \rfloor$.

$$T = \frac{JD - 2451545.0}{36525.0}$$

---

### 1.2 Solar Position & Ephemeris

1. **Geometric Mean Longitude of the Sun ($L_0$)**:
   $$L_0 = 280.46646^\circ + 36000.76983^\circ T + 0.0003032^\circ T^2 \pmod{360^\circ}$$

2. **Mean Anomaly of the Sun ($M$)**:
   $$M = 357.52911^\circ + 35999.05029^\circ T - 0.0001537^\circ T^2$$

3. **Equation of the Center ($C$)**:
   $$C = (1.914602^\circ - 0.004817^\circ T) \sin M + (0.019993^\circ - 0.000101^\circ T) \sin 2M + 0.000289^\circ \sin 3M$$

4. **Sun True Longitude ($\odot$) & Apparent Longitude ($\lambda$)**:
   $$\lambda_{true} = L_0 + C$$
   $$\lambda = \lambda_{true} - 0.00569^\circ - 0.00478^\circ \sin(125.04^\circ - 1934.136^\circ T)$$

5. **Obliquity of the Ecliptic ($\epsilon$)**:
   $$\epsilon_0 = 23.439291^\circ - 0.0130042^\circ T - 0.00000016^\circ T^2 + 0.000000504^\circ T^3$$
   $$\epsilon = \epsilon_0 + 0.00256^\circ \cos(125.04^\circ - 1934.136^\circ T)$$

6. **Right Ascension ($\alpha$) & Declination ($\delta$)**:
   $$\alpha = \text{atan2}(\cos\epsilon \sin\lambda, \, \cos\lambda)$$
   $$\delta = \arcsin(\sin\epsilon \sin\lambda)$$

7. **Greenwich & Local Sidereal Time ($LST$)**:
   $$\theta_0 = 280.46061837^\circ + 360.98564736629^\circ (JD - 2451545.0) + 0.000387933^\circ T^2$$
   $$LST = \theta_0 + \text{Longitude}$$
   $$H = LST - \alpha \quad \text{(Hour Angle)}$$

8. **Horizontal Coordinates (Azimuth & Altitude)**:
   $$\sin h = \sin\phi \sin\delta + \cos\phi \cos\delta \cos H$$
   $$\text{Azimuth} = \text{atan2}(-\cos\delta \sin H, \, \sin\delta \cos\phi - \cos\delta \sin\phi \cos H) \pmod{360^\circ}$$

---

### 1.3 Photographic Light Slots & Twilight Definitions

Landscape photographers plan shoots around distinct solar elevation thresholds:

| Light Phase | Sun Altitude Angle ($h$) | Visual Characteristics & Photo Advice |
|---|---|---|
| **Daylight** | $h > +6.0^\circ$ | Strong directional light. Harsh contrast at noon (use CPL / ND filters). |
| **Golden Hour (Evening)** | $+6.0^\circ \ge h \ge -4.0^\circ$ | Warm amber/honey glow, long shadows, soft contrast, rim lighting. |
| **Sunset / Sunrise** | $h = -0.833^\circ$ | Disc touches the horizon ($16'$ radius $+ 34'$ standard atmospheric refraction). |
| **Blue Hour (Evening)** | $-4.0^\circ > h \ge -6.0^\circ$ | Deep cobalt/indigo sky, equal balance with artificial city lighting. |
| **Civil Twilight** | $0^\circ > h \ge -6.0^\circ$ | Horizon clearly visible; bright stars and planets appear. |
| **Nautical Twilight** | $-6.0^\circ > h \ge -12.0^\circ$ | Terrestrial horizon fades; general outlines visible. |
| **Astronomical Twilight**| $-12.0^\circ > h \ge -18.0^\circ$ | Sky glow fades into complete darkness. |
| **Dark Sky (Astro)** | $h < -18.0^\circ$ | Optimal window for Milky Way, faint nebulae, and star trails. |

---

### 1.4 Lunar Coordinates & Phase Calculation

1. **Topocentric Parallax Correction**:
   The Moon is only $\sim 384,400\text{ km}$ from Earth. Horizontal parallax $\pi_0 \approx 57'$ shifts the apparent position depending on observer location on Earth's surface:
   $$\Delta\alpha = -\pi_0 \frac{\cos\phi \sin H}{\cos\delta}$$
   $$\Delta\delta = -\pi_0 (\sin\phi \cos\delta - \cos\phi \sin\delta \cos H)$$

2. **Synodic Cycle & Illumination**:
   The synodic month is $29.530588853\text{ days}$. Phase angle $\theta_{phase} = 2\pi \cdot \text{fraction}$.
   $$\text{Illumination Fraction } k = \frac{1 - \cos\theta_{phase}}{2} \in [0.0, 1.0]$$

---

## 2. Augmented Reality (AR) 3D Projection Engine

The AR view overlays the 3D celestial sphere onto the 2D video feed or simulated sky dome in real time.

```
       Zenith (+90°)
            |
            |   (Az, Alt) Object
            |     /
            |    /
            |   /  Elev (Alt)
            |  /
Observer ---+------- Horizon (0°)
            \
             \ Azimuth (Compass)
              \
             North (0°)
```

### 2.1 Spherical to Screen Pinhole Camera Model

Given:
- Device Heading $\psi \in [0^\circ, 360^\circ)$ (Compass azimuth)
- Device Pitch $\theta \in [-90^\circ, +90^\circ]$ (Tilt from horizon)
- Device Roll $\gamma$ (Rotation around camera optical axis)
- Camera Horizontal Field of View $FOV_x \approx 65.0^\circ$
- Screen dimensions $W \times H$

1. Compute delta angles relative to the camera line of sight:
   $$\Delta Az = (Az - \psi) \pmod{360^\circ} \quad \in [-180^\circ, +180^\circ]$$
   $$\Delta Alt = Alt - \theta$$

2. Check visibility:
   $$|\Delta Az| \le 95^\circ \quad \text{and} \quad |\Delta Alt| \le 85^\circ$$

3. Pinhole projection:
   $$x_{screen} = \frac{W}{2} + \tan(\Delta Az) \cdot \frac{W / 2}{\tan(FOV_x / 2)}$$
   $$y_{screen} = \frac{H}{2} - \tan(\Delta Alt) \cdot \frac{H / 2}{\tan(FOV_y / 2)}$$

4. Apply Roll Rotation Matrix:
   $$\begin{bmatrix} x' \\ y' \end{bmatrix} = \begin{bmatrix} \cos(-\gamma) & -\sin(-\gamma) \\ \sin(-\gamma) & \cos(-\gamma) \end{bmatrix} \begin{bmatrix} x_{screen} - W/2 \\ y_{screen} - H/2 \end{bmatrix} + \begin{bmatrix} W/2 \\ H/2 \end{bmatrix}$$

---

## 3. Platform Parity Matrix

| Feature | C++ Engine (`cpp_core`) | Web PWA (`web`) | Flutter Mobile (`mobile_app`) |
|---|---|---|---|
| **Astronomical Calculation** | C++17 Jean Meeus / NOAA | Isomorphic JS Engine | Zero-Copy `dart:ffi` + Fallback |
| **AR Camera View** | N/A (Computation only) | `getUserMedia` + Canvas | CameraX / AVFoundation + CustomPainter |
| **Sensor Fusion** | N/A | `DeviceOrientation` (Compass + Pitch) | `FlutterCompass` + Accelerometer |
| **360° Gyro / Touch Drag** | N/A | Supported (Desktop & Fallback) | Supported (PanGesture) |
| **24-Hour Time Scrubber** | API Function | Interactive Range Slider + Play/Pause | Custom Slider + Timelapse Timer |
| **Offline Capability** | Native Library | Service Worker (`sw.js`) Cache | Fully Offline Native App |
| **Presets & GPS** | Coordinate struct | Geolocation API + 11 Presets | `geolocator` + Presets |
