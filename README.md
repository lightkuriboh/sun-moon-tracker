# LandscapeHelper — Sun & Moon AR Ephemeris Tracker

A high-precision ephemeris and augmented reality (AR) camera application designed for landscape photographers and outdoor adventurers. Inspired by iOS photography companion apps like *LandscapeHelper*, *PhotoPills*, and *Sun Surveyor*, it enables you to track the exact rising, setting, and celestial paths of both the **Sun** and the **Moon** in real-time or at any scrubbed time of day.

---

## Architecture Overview

LandscapeHelper is engineered as a clean, cross-platform monorepo:

```
landscape_helper/
├── cpp_core/             # High-precision C++17 astronomical calculation engine
│   ├── include/          # landscape_engine.hpp & C ABI (landscape_engine_c.h)
│   ├── src/              # Jean Meeus & NOAA algorithms implementation
│   ├── tests/            # Astronomical accuracy unit tests
│   └── CMakeLists.txt    # Shared & static library build configuration
├── web/                  # Modern Progressive Web App (PWA)
│   ├── index.html        # Semantic HTML5 with glassmorphic astronomical HUD
│   ├── css/style.css     # Dark astronomical design system with glowing accents
│   ├── js/engine/        # High-precision JavaScript astronomical calculation engine
│   ├── js/ar/            # AR camera stream & 3D spherical projection engine
│   ├── js/ui/            # Time scrubber, GPS, presets & UI controller
│   ├── sw.js             # Service Worker for offline field use
│   └── manifest.webmanifest
├── mobile_app/           # Cross-platform Flutter mobile application (Android / iOS)
│   ├── lib/engine/       # Zero-copy dart:ffi native bridge to C++ engine
│   ├── lib/views/        # AR camera view, 24h scrubber, cards, 360° dial
│   ├── android/          # Native Android NDK / CMake integration
│   └── pubspec.yaml
├── docs/                 # Mathematical & projection specifications
└── run_tests.sh          # Unified test runner across all platforms
```

---

## Key Features

1. **Augmented Reality (AR) Camera Sky View**:
   * Overlays the live camera stream (`getUserMedia` / CameraX) with a 3D spherical projection of the celestial dome.
   * Renders the **Sun Arc** (daylight path from sunrise to sunset) with hour tags (`06:00`, `08:00`, `10:00`, `12:00`, `14:00`, `16:00`, `18:00`).
   * Renders the **Moon Arc** (lunar trajectory across the sky).
   * Displays the artificial horizon line ($0^\circ$), pitch ladder ($\pm 15^\circ, \pm 30^\circ, \pm 45^\circ$), and a 360° compass heading tape.
   * **Virtual Sky Dome Fallback**: If camera permission is unavailable or running on a desktop, smoothly switches to a touch/mouse-draggable 360° virtual celestial dome.

2. **Golden Hour & Blue Hour Photography Guidance**:
   * Automatic calculation of **Morning Golden Hour** (Sun $-4^\circ$ to $+6^\circ$).
   * Automatic calculation of **Evening Golden Hour** (Sun $+6^\circ$ to $-4^\circ$).
   * **Magic Blue Hour** (Sun $-4^\circ$ to $-6^\circ$).
   * Civil ($-6^\circ$), Nautical ($-12^\circ$), and Astronomical ($-18^\circ$) twilights.
   * Contextual real-time photographic tips updating dynamically as you scrub through the day.

3. **Interactive 24-Hour Time Scrubber**:
   * Scrub through all 1,440 minutes of any selected date.
   * Real-time projection updates: watch the Sun and Moon move smoothly across the landscape and horizon.
   * **24-Hour Timelapse Mode**: Animated playback at high speed to plan compositions and shadow angles.
   * Quick "Now" button to snap back to real-time.

4. **Moon Ephemeris & Phase Visualizer**:
   * High-accuracy lunar ephemeris with topocentric parallax correction.
   * Realistic phase canvas rendering (illuminated crescent/gibbous terminator).
   * Illumination percentage, Moon age in days, and countdown to Next Full Moon and New Moon.
   * Moonrise, Moonset, and Meridian Transit times.

5. **360° Overhead Celestial Compass Dial**:
   * 2D overhead solar rose showing azimuth angles of Sunrise, Sunset, Moonrise, Moonset, and real-time solar/lunar markers.

6. **Offline Capability in Remote Wilderness (PWA & Native)**:
   * Built-in Service Worker (`sw.js`) caches all assets for offline use on mountains, coastlines, and remote photo locations with zero cell reception.

---

## Quick Start

### 1. Run Complete Test Suite
Run the unified test script to verify the C++ engine, Web engine parity, and Flutter mobile app:

```bash
./run_tests.sh
```

---

### 2. Run the Web App / PWA
Serve the `web/` directory with any static HTTP server:

```bash
# Using Python
python3 -m http.server 8085 --directory web

# Or using Node / npx
npx serve web -p 8085
```

Open `http://localhost:8085` in any modern desktop or mobile browser. On mobile devices, tap "Add to Home Screen" to install it as a standalone PWA.

---

### 3. Build & Run the C++ Engine
```bash
cd cpp_core
clang++ -std=c++17 -Wall -Wextra -Iinclude src/landscape_engine.cpp src/landscape_engine_c.cpp tests/test_engine.cpp -o test_engine
./test_engine

# Build shared library for FFI
clang++ -std=c++17 -shared -fPIC -Iinclude src/landscape_engine.cpp src/landscape_engine_c.cpp -o liblandscape_engine.dylib
```

---

### 4. Run the Flutter Mobile App
```bash
cd mobile_app
flutter pub get
flutter analyze
flutter test

# Run on connected Android device or desktop
flutter run
```

---

## Documentation & Engineering Specifications

Comprehensive technical and operational documentation is located in [`docs/`](docs/):

* **[System Design Document](docs/DESIGN_DOC.md)** (`docs/DESIGN_DOC.md`): Architectural topology, multi-platform parity, zero-copy FFI bridge, sensor fusion, and UX principles.
* **[Operating, Build & Configuration Guide](docs/OPERATING_GUIDE.md)** (`docs/OPERATING_GUIDE.md`): Step-by-step instructions for running PWA over LAN with HTTPS, building Android release APKs, cross-compiling C++ NDK binaries, field compass calibration, and troubleshooting.
* **[Astronomical & AR Projection Guide](docs/ASTRONOMY_AND_AR.md)** (`docs/ASTRONOMY_AND_AR.md`): Mathematical formulations for Julian dates, NOAA solar coordinates, topocentric lunar parallax, twilight thresholds, and 3D pinhole camera AR projection matrix.
