# LandscapeHelper — Operating, Build & Configuration Guide

This guide details how to build, configure, operate, and troubleshoot **LandscapeHelper** across its three core modules: the **Web App (PWA)**, the **Flutter Mobile App**, and the **C++ Core Engine**.

---

## Table of Contents

1. [Quick Environment Prerequisites](#1-quick-environment-prerequisites)
2. [Operating the Web Application (PWA)](#2-operating-the-web-application-pwa)
   - [Local Development & LAN Testing](#21-local-development--lan-testing)
   - [Enabling Camera & Sensors Over LAN (HTTPS)](#22-enabling-camera--sensors-over-lan-https)
   - [PWA Installation on Mobile](#23-pwa-installation-on-mobile)
   - [Operating the Interactive UI](#24-operating-the-interactive-ui)
3. [Building & Operating the C++ Core Engine](#3-building--operating-the-c-core-engine)
   - [Compiling with Clang++](#31-compiling-with-clang)
   - [Building with CMake](#32-building-with-cmake)
   - [Cross-Compiling for Android NDK](#33-cross-compiling-for-android-ndk)
4. [Building & Operating the Flutter Mobile App](#4-building--operating-the-flutter-mobile-app)
   - [Project Structure & Native CMake Link](#41-project-structure--native-cmake-link)
   - [Running on Android Device](#42-running-on-android-device)
   - [Building Release APK / AppBundle](#43-building-release-apk--appbundle)
5. [Running Unit & Integration Test Suites](#5-running-unit--integration-test-suites)
   - [Unified Test Runner (`run_tests.sh`)](#51-unified-test-runner-run_testssh)
   - [Running C++ Core Unit Tests](#52-running-c-core-unit-tests)
   - [Running Web PWA Unit Tests (Node.js & In-Browser)](#53-running-web-pwa-unit-tests-nodejs--in-browser)
   - [Running Flutter Mobile App Unit & Widget Tests](#54-running-flutter-mobile-app-unit--widget-tests)
   - [Code Coverage Generation & Inspection Guide](#55-code-coverage-generation--inspection-guide)
   - [Automated Testing in CI/CD](#56-automated-testing-in-cicd)
6. [Field Calibration & Photographic Operations](#6-field-calibration--photographic-operations)
   - [Compass Sensor Calibration in the Field](#61-compass-sensor-calibration-in-the-field)
   - [Magnetic Declination Correction](#62-magnetic-declination-correction)
   - [Planning Golden Hour & Moon Alignments](#63-planning-golden-hour--moon-alignments)
7. [Troubleshooting FAQ](#7-troubleshooting-faq)

---

## 1. Quick Environment Prerequisites

| Tool | Recommended Version | Verification Command |
|---|---|---|
| **Clang / Clang++** | $\ge 14.0$ (C++17 support) | `clang++ --version` |
| **Node.js** | $\ge 18.0$ | `node -v` |
| **Python** | $\ge 3.8$ (for local HTTP server) | `python3 --version` |
| **Flutter** | $\ge 3.10$ | `flutter --version` |
| **Android SDK** | $\ge 34.0$ (with NDK $\ge 25$) | `adb --version` |

---

## 2. Operating the Web Application (PWA)

### 2.1 Local Development & LAN Testing

To run the web app locally, start a static server pointing to the `web/` directory:

```bash
cd /Users/phamngochieu/workspace/personal_projects/landscape_helper/web

# Option A: Built-in Python server (Default port 8085)
python3 -m http.server 8085

# Option B: Node / npx
npx serve . -p 8085
```

Navigate to:
- **Desktop Browser**: `http://localhost:8085`

---

### 2.2 Enabling Camera & Sensors Over LAN (HTTPS)

Modern mobile browsers (Chrome on Android, Safari on iOS) **strictly enforce** that `getUserMedia` (camera) and `DeviceOrientationEvent` (compass/gyro) require a **Secure Context (HTTPS)** unless accessing `localhost`.

If accessing from a mobile phone over local Wi-Fi (e.g., `http://192.168.1.50:8085`), the camera toggle will fail unless HTTPS is enabled.

#### Method 1: Using `local-ssl-proxy` (Fastest)
```bash
# 1. Install local-ssl-proxy
npm install -g local-ssl-proxy

# 2. In one terminal, run the python server on port 8085
python3 -m http.server 8085 --directory web

# 3. In second terminal, tunnel port 8085 to HTTPS port 8443
local-ssl-proxy --source 8443 --target 8085
```
Open `https://<YOUR-IP>:8443` on your mobile phone and accept the self-signed certificate warning.

#### Method 2: Chrome Android Port Forwarding via USB
1. Connect Android phone to your computer via USB with **USB Debugging** enabled.
2. In Chrome on your computer, navigate to: `chrome://inspect/#devices`.
3. Click **Port forwarding...** and map port `8085` to `localhost:8085`.
4. On your mobile phone Chrome, navigate to `http://localhost:8085`! Chrome treats `localhost` as a secure context, giving full access to camera and sensors without HTTPS certificates.

---

### 2.3 PWA Installation on Mobile

LandscapeHelper includes a Web App Manifest (`manifest.webmanifest`) and Service Worker (`sw.js`).

1. **Android (Chrome)**:
   - Open the web app.
   - Tap the three-dot menu `⋮` and select **Add to Home screen** or **Install App**.
   - An icon will appear on your home screen; tapping it opens LandscapeHelper full-screen without URL bars.
2. **iOS (Safari)**:
   - Open the web app in Safari.
   - Tap the **Share** button (box with upward arrow).
   - Scroll down and tap **Add to Home Screen**.
3. **Offline Field Test**:
   - Once opened once, toggle Airplane Mode (no Wi-Fi, no cellular).
   - Reload the app. All calculations, cards, dial, and simulated AR sky will function seamlessly.

---

### 2.4 Operating the Interactive UI

```
+-------------------------------------------------------------------------------+
|  ☀️ LandscapeHelper                      [ 📷 AR Sky ] [ 📊 Ephem ] [ 🧭 Dial ]
+-------------------------------------------------------------------------------+
|  Date: [ ◀ ] [ 2026-09-25 ] [ ▶ ] [ Today ]  |  Location: [ 📍 GPS ] [ City ▾ ]
+-------------------------------------------------------------------------------+
|  Filter: [ ☀️🌙 Both ] [ ☀️ Sun Only ] [ 🌙 Moon Only ]                       |
+-------------------------------------------------------------------------------+
|                                                                               |
|                            AR SKY CAMERA VIEWPORT                             |
|          - Drag anywhere to pan 360° azimuth & tilt altitude                  |
|          - Camera Button: Toggles live camera feed                            |
|          - Floating HUD Filter Chips: [☀️ Sun] [🌙 Moon]                      |
|          - Compass Tape (top): Real-time heading (N, NE, E, SE, S, SW, W, NW) |
|          - Golden Curve: Sun 24-hour arc with hourly timestamps               |
|          - Cyan Curve: Moon 24-hour arc with moon phase disc                  |
|                                                                               |
+-------------------------------------------------------------------------------+
|  ⏱️ 14:30 [ ▶️ Play 24h ] [ Now ]  Filter: [ Both ] [ ☀️ Sun ] [ 🌙 Moon ]    |
|  [======================●===================================================] |
|  💡 Prime Golden Hour: Warm amber light with long cinematic shadows           |
+-------------------------------------------------------------------------------+
```

1. **Date Selection**:
   - Use the calendar picker or `◀` / `▶` buttons to plan future shoots (e.g., checking where the full moon will rise next month).
   - Tap **Today** to reset to the current date.
2. **Location Selection**:
   - Tap **📍 GPS Auto** to request browser geolocation.
   - Or choose from curated photography presets (Hanoi, Mt. Fuji, Reykjavik, Banff, Paris, London, New York, San Francisco, Sydney, Patagonia).
   - Or tap `⚙️` to enter custom latitude and longitude coordinates.
3. **Celestial Path Visibility & Overlap Decluttering**:
   - When the Sun and Moon traverse similar azimuth/altitude corridors (e.g. around equinoxes/new moon), their trajectory lines, timestamps, and body discs can overlap.
   - Use the **Quick Filter Bar** (`☀️🌙 Both`, `☀️ Sun Only`, `🌙 Moon Only`) or the **AR HUD Chips** to isolate either trajectory.
   - Toggling off a celestial body completely hides its 3D AR trajectory curve, current disc, and dims its 2D overhead dial representation.
4. **Milky Way Display Modes & Opacity**:
   - The AR Sky View declutters the center viewfinder by removing intrusive reticles, allowing an unobstructed astrophotography composition.
   - Tap the Milky Way mode chip to switch between **🌌 Virtual** (photographic celestial panorama rendered with realistic opacity and interstellar dust lanes) and **🟣 Purple Line** (clean vector galactic spine).
   - In Virtual mode, tap the opacity chip (`✨ 65%`) to cycle brightness from subtle (35%) to vivid (100%) against live camera feeds.
5. **24-Hour Time Scrubber**:
   - Drag the slider from left ($00:00$) to right ($24:00$).
   - Watch the active celestial bodies move continuously along their celestial arcs.
   - Tap **▶️ Play 24h** to run an automated timelapse preview.
6. **View Switching**:
   - **AR Sky View**: Visual 3D camera projection with floating HUD filter chips.
   - **Ephemeris Times**: High-density numerical cards (Sunrise, Sunset, Golden Hours, Blue Hours, Moon Phase %, Twilights).
   - **360° Solar Dial**: Overhead 2D circular compass rose showing angles of rising and setting, selectively rendering enabled bodies.

---

## 3. Building & Operating the C++ Core Engine

The C++ Core Engine (`cpp_core/`) is written in pure **C++17** and has **zero external third-party dependencies**.

### 3.1 Compiling with Clang++

```bash
cd /Users/phamngochieu/workspace/personal_projects/landscape_helper/cpp_core

# 1. Compile and run test suite
clang++ -std=c++17 -Wall -Wextra -Iinclude \
    src/landscape_engine.cpp \
    src/landscape_engine_c.cpp \
    tests/test_engine.cpp \
    -o test_engine

./test_engine

# 2. Build shared dynamic library (.dylib on macOS, .so on Linux)
clang++ -std=c++17 -shared -fPIC -O3 -Iinclude \
    src/landscape_engine.cpp \
    src/landscape_engine_c.cpp \
    -o liblandscape_engine.dylib
```

---

### 3.2 Building with CMake

```bash
cd /Users/phamngochieu/workspace/personal_projects/landscape_helper/cpp_core

mkdir -p build && cd build
cmake .. -DCMAKE_BUILD_TYPE=Release
cmake --build .

# Run test binary
./test_engine
```

---

### 3.3 Cross-Compiling for Android NDK

To manually build shared libraries for Android target architectures:

```bash
export ANDROID_NDK_HOME=/Users/phamngochieu/Library/Android/sdk/ndk/25.1.8937393 # adjust version
cd /Users/phamngochieu/workspace/personal_projects/landscape_helper/cpp_core

for ABI in arm64-v8a armeabi-v7a x86_64; do
  mkdir -p build_android_${ABI} && cd build_android_${ABI}
  cmake .. \
    -DCMAKE_TOOLCHAIN_FILE=${ANDROID_NDK_HOME}/build/cmake/android.toolchain.cmake \
    -DANDROID_ABI=${ABI} \
    -DANDROID_PLATFORM=android-24 \
    -DCMAKE_BUILD_TYPE=Release
  cmake --build .
  cd ..
done
```

*(Note: The Flutter Gradle build automatically invokes this via `externalNativeBuild`)*.

---

## 4. Building & Operating the Flutter Mobile App

### 4.1 Project Structure & Native CMake Link

The Android configuration in `mobile_app/android/app/build.gradle.kts` automatically links the native C++ engine:

```kotlin
externalNativeBuild {
    cmake {
        path = file("../CMakeLists.txt")
    }
}
```

The C library name `liblandscape_engine.so` is packaged inside the APK.

---

### 4.2 Running on Android Device

1. Connect Android device with USB debugging enabled. Verify with:
   ```bash
   adb devices
   ```
2. Run the application:
   ```bash
   cd /Users/phamngochieu/workspace/personal_projects/landscape_helper/mobile_app
   flutter run -d <device_id>
   ```

---

### 4.3 Building Release APK / AppBundle

```bash
cd /Users/phamngochieu/workspace/personal_projects/landscape_helper/mobile_app

# 1. Clean and get dependencies
flutter clean
flutter pub get

# 2. Build Release APK (universal or split per ABI)
flutter build apk --release

# Output path:
# build/app/outputs/flutter-apk/app-release.apk

# 3. Build Google Play App Bundle (AAB)
flutter build appbundle --release
# Output path:
# build/app/outputs/bundle/release/app-release.aab
```

---

## 5. Running Unit & Integration Test Suites

LandscapeHelper includes a comprehensive test suite verifying astronomical precision, projection geometry, and UI widget behaviors across all platforms.

### 5.1 Unified Test Runner (`run_tests.sh`)

The root directory contains a unified bash test runner that compiles and executes all test suites across C++, Web, and Flutter in under 10 seconds:

```bash
cd /Users/phamngochieu/workspace/personal_projects/landscape_helper

# Execute entire suite
./run_tests.sh
```

**Expected Output**:
- `[1/3]`: Compiles and executes C++ unit tests (`test_engine` and `test_comprehensive`), builds shared `.dylib`/`.so`.
- `[2/3]`: Executes Web PWA astronomy and AR projection geometry tests in Node.js.
- `[3/3]`: Runs `flutter analyze` and all 18 Flutter unit and widget tests.
- Final summary: `🎉 ALL LANDSCAPEHELPER SUITES PASSED FLAWLESSLY!`.

---

### 5.2 Running C++ Core Unit Tests

The C++ test suites verify numerical ephemeris accuracy against standard USNO and NOAA reference points:

```bash
cd /Users/phamngochieu/workspace/personal_projects/landscape_helper/cpp_core

# Run basic astronomical test suite (5 tests)
./test_engine

# Run comprehensive edge case test suite (7 suites)
./test_comprehensive
```

**Coverage**:
* Julian Day calculation: Gregorian calendar leap years (2024-02-29), non-leap centuries (1900 vs 2000), UTC offsets (-10 to +14), and Unix timestamp conversion roundtrips.
* Solstices & Equinoxes: Northern vs. Southern hemisphere daylight inversion (London vs. Sydney).
* Extreme Latitudes: Polar Day / Midnight Sun and Polar Night in Tromsø, Norway (69.65°N).
* Photometric light thresholds: Chronological ordering of Astronomical Dawn $\to$ Nautical Dawn $\to$ Civil Dawn $\to$ Golden Hour $\to$ Sunrise.
* Lunar Ephemeris: 30-day continuous cycle testing, distance bounds ($350,000\text{ km} \le r \le 415,000\text{ km}$), illumination monotonically cycling $0.0 \to 1.0 \to 0.0$.
* C ABI Buffer Safety: Memory bounds protection against array overflows and defense against null pointer inputs.

---

### 5.3 Running Web PWA Unit Tests (Node.js & In-Browser)

The Web tier provides two ways to run tests:

#### Method A: Command-Line (via Node.js)
```bash
cd /Users/phamngochieu/workspace/personal_projects/landscape_helper/web
node tests/test_astronomy.js
```

#### Method B: Interactive In-Browser Runner
Start your local server (`python3 -m http.server 8085` inside `web/`) and navigate to:
```
http://localhost:8085/tests/test_runner.html
```
This runs the full suite in the active browser engine, displaying visual pass/fail badges.

**Coverage**:
* 1:1 mathematical parity with the C++ engine.
* 24-hour continuous trajectory sampling (97 points at 15-minute intervals).
* Contextual photography advice classification logic.
* **3D Spherical to Screen Pinhole Camera Projection Geometry**: Asserts that when the device points at Azimuth $180^\circ$ and Pitch $10^\circ$, a celestial body at $(180^\circ, 10^\circ)$ projects precisely to the screen center `(width/2, height/2)`; asserts that objects behind the camera ($|\Delta Az| > 95^\circ$) are marked non-visible; and verifies seamless angular wrap-around ($359^\circ \leftrightarrow 1^\circ$).

---

### 5.4 Running Flutter Mobile App Unit & Widget Tests

```bash
cd mobile_app

# 1. Verify code formatting and lint rules (must report 0 issues)
flutter analyze

# 2. Run all unit and widget tests
flutter test

# 3. Run a specific test file
flutter test test/models_test.dart
flutter test test/engine_test.dart
flutter test test/sensor_service_test.dart
flutter test test/feature_gate_service_test.dart
flutter test test/i18n_test.dart
flutter test test/field_kit_test.dart
flutter test test/meteor_shower_test.dart
flutter test test/timeline_scrubber_test.dart
flutter test test/ephemeris_cards_test.dart
flutter test test/celestial_dial_test.dart
flutter test test/ar_projection_test.dart
```

**Coverage**:
* `models_test.dart`: Validates immutability, data types, and value retention across all models.
* `engine_test.dart`: Validates `LandscapeEngineBridge` calculations and pure Dart fallback parity.
* `sensor_service_test.dart`: Validates 3-stage adaptive sensor smoothing filter (jitter gate, adaptive EMA, velocity damping) and subscription ref-counting.
* `feature_gate_service_test.dart`: Validates feature registry loading, enable/disable checks, and reactive listener streams.
* `i18n_test.dart`: Validates 5-language localization completeness (`en`, `zh-TW`, `zh-CN`, `vi`, `ja`).
* `field_kit_test.dart`: Validates 7 photography and outdoor tools (FOV, Focus Stacking, Night Exposure NPF/500, ND Filter, Moon Size, Sun Terrain, Distance & Bearing).
* `meteor_shower_test.dart`: Validates 12 major annual meteor showers, radiant horizontal coordinates, and moon illumination rate attenuation.
* `timeline_scrubber_test.dart`: Simulates user drag gestures on the time scrubber slider, verifies play/pause button state toggles, and tests the "Now" snap button.
* `ephemeris_cards_test.dart`: Tests rendering of solar times, golden/blue hours, custom moon phase painter, and twilight tables.
* `celestial_dial_test.dart`: Validates the 2D overhead solar rose CustomPainter and cardinal legend markers.
* `ar_projection_test.dart`: Tests `ARCameraView` custom paint overlays, Virtual textured Milky Way projection with opacity adjustment, Purple Line mode toggle, meteor shower overlays, and pan drag gestures.

---

### 5.5 Code Coverage Generation & Inspection Guide (Target: 90%+)

LandscapeHelper strictly enforces a **$\ge 90\%$ unit test line coverage requirement** across both the native C++ calculation engine and the Flutter mobile application.

Dedicated automated coverage run scripts are provided for each individual module and as a unified multi-module runner.

#### 1. Unified Multi-Module Coverage Runner (`run_coverage.sh`)

To execute coverage analysis across all modules and verify compliance with the 90%+ target in a single command:

```bash
# From the repository root
./run_coverage.sh
```

**What it runs**:
1. Compiles and executes C++ core test suites with `gcov` instrumentation, verifying $\ge 90\%$ line coverage.
2. Runs Flutter mobile app unit and widget test suites with `--coverage` and LCOV analysis, verifying $\ge 90\%$ line coverage.
3. Exits with return code `0` on success, or non-zero if any module fails to reach 90%.

---

#### 2. C++ Core Coverage Runner (`cpp_core/run_coverage.sh`)

To measure C++ Core Engine line coverage:

```bash
cd cpp_core
./run_coverage.sh
```

**Technical Workflow**:
- Cleans prior coverage counters and object files (`*.gcda`, `*.gcno`, `*.gcov`).
- Compiles `src/landscape_engine.cpp` and `src/landscape_engine_c.cpp` with `-O0 --coverage -fprofile-arcs -ftest-coverage`.
- Links and runs both `tests/test_engine.cpp` and `tests/test_comprehensive.cpp`.
- Executes `gcov` and parses exact line coverage per source file.

**Current Coverage Status**:
- `src/landscape_engine.cpp`: **96.96%** (383 / 395 lines)
- `src/landscape_engine_c.cpp`: **100.00%** (93 / 93 lines)
- **Overall C++ Core Coverage**: **97.54%** (476 / 488 lines) ✅ **PASS (>= 90%)**

---

#### 3. Flutter Mobile App Coverage Runner (`mobile_app/run_coverage.sh`)

To measure Flutter Mobile App line coverage:

```bash
cd mobile_app
./run_coverage.sh
```

**Technical Workflow**:
- Executes `flutter test --coverage`, generating `mobile_app/coverage/lcov.info`.
- Evaluates line coverage across all 21 library and widget files.
- Prints a structured report table with line counts, percentages, and pass/warn badges.
- Asserts that overall project coverage meets $\ge 90.00\%$.

**Current Coverage Status**:
- `lib/models/*`: **100.00%**
- `lib/l10n/*`: **100.00%**
- `lib/views/constellation_picker_sheet.dart`: **99.01%**
- `lib/views/compass_3d_view.dart`: **98.42%**
- `lib/services/sky_sphere_service.dart`: **98.32%**
- `lib/views/ephemeris_cards_view.dart`: **97.85%**
- `lib/views/field_kit_view.dart`: **96.77%**
- `lib/services/sensor_service.dart`: **96.72%**
- `lib/engine/engine_ffi.dart`: **96.86%**
- `lib/views/timeline_scrubber.dart`: **96.43%**
- `lib/views/celestial_dial_view.dart`: **100.00%**
- **Overall Mobile App Coverage**: **92.48%** (3,506 / 3,791 lines) ✅ **PASS (>= 90%)**

---

#### 4. HTML Visual Inspection (Optional)
If `lcov` is installed on your workstation (`brew install lcov` or `sudo apt install lcov`):

```bash
cd mobile_app
genhtml coverage/lcov.info -o coverage/html
open coverage/html/index.html   # macOS
xdg-open coverage/html/index.html  # Linux
```

#### 5. Continuous Compliance Policy
- Any new business logic, mathematical algorithm, or state service must include behavior-driven unit tests.
- Pull requests and local commits must pass `./run_tests.sh` and `./run_coverage.sh` achieving $\ge 90\%$ coverage.

---

### 5.6 Automated Testing in CI/CD

To integrate LandscapeHelper into GitHub Actions or GitLab CI, execute `run_tests.sh` in your pipeline configuration:

```yaml
# Example GitHub Actions snippet (.github/workflows/test.yml)
jobs:
  test:
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with:
          channel: 'stable'
      - name: Run Test Suite
        run: |
          chmod +x run_tests.sh
          ./run_tests.sh
```

---

## 6. Field Calibration & Photographic Operations

### 6.1 Compass Sensor Calibration in the Field

Smartphones use a built-in magnetometer to measure the Earth's magnetic field. Magnetometers are susceptible to magnetic distortion caused by:
- Metal watch bands or camera bodies.
- Car bodies, reinforced concrete observation decks, and metal railings.
- Power transmission lines.

**Calibration Gesture**:
When arriving at a shoot location, hold the phone in your hand and move it smoothly in a **figure-8 motion** three or four times through the air. This forces the device's sensor fusion algorithm to recalibrate the magnetometer's offset matrix.

---

### 6.2 Magnetic Declination Correction

The true astronomical North differs from Magnetic North depending on geographic location (Magnetic Declination).
LandscapeHelper provides a **Compass Calibration Offset Slider** directly in the AR HUD:
- Range: $-30^\circ$ to $+30^\circ$.
- If you notice the projected solar arc is slightly shifted relative to visible landmarks, adjust this slider by a few degrees until the real Sun disc aligns with the AR crosshair.

---

### 6.3 Planning Golden Hour & Moon Alignments

1. **Finding Sun Alignment**:
   - Set the date to your planned excursion.
   - Scrub to the evening Golden Hour (e.g. $17: 30$).
   - Aim the AR camera toward your target mountain peak.
   - Look at the hourly time pills on the golden trajectory. The time label intersecting the peak tells you the exact minute the Sun will set behind that landmark.
2. **Full Moon Alignments**:
   - Check the **Ephemeris Times** tab for the countdown to the **Next Full Moon**.
   - Select that date and view the Moonrise time and azimuth.
   - Point your phone in that azimuth direction during twilight to frame the rising Moon behind foreground objects.

---

## 7. Troubleshooting FAQ

### Q1: The AR Camera view shows a black screen or permissions error.
- **Web**: Camera requires HTTPS when accessed over the network (or `localhost` for local testing). Ensure you granted browser camera permission.
- **Android**: Ensure `android.permission.CAMERA` was granted. Check `Settings > Apps > LandscapeHelper > Permissions`.

### Q2: On iPhone Safari, the AR view does not rotate when I move my phone.
- iOS requires user permission to access motion sensors.
- Tap the **Enable Gyroscope** or **Enable Live AR Camera** button on screen. Safari will prompt: *"LandscapeHelper would like to access motion and orientation"*. Tap **Allow**.

### Q3: How do I test the app if I don't have a camera or gyro (e.g., Desktop Mac/PC)?
- LandscapeHelper automatically falls back to **360° Drag Mode**.
- Click and drag anywhere on the canvas to rotate the azimuth ($360^\circ$) and drag up/down to tilt the altitude.

### Q4: How do I verify that calculations match official NOAA reference tables?
- Run the unit test suite:
  ```bash
  ./run_tests.sh
  ```
  The test suite asserts that equinox sunrises, solar noon elevations, and lunar distances match US Naval Observatory (USNO) and NOAA standards to within $< 0.1^\circ$.
