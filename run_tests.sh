#!/usr/bin/env bash
set -e

echo "=========================================================="
echo "        Stellar Vista - Comprehensive Test Suite          "
echo "=========================================================="

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# 1. Test C++ Astronomical Engine
echo ""
echo "[1/3] Building & Running C++ Engine Test Suites..."
cd "${SCRIPT_DIR}/cpp_core"
CXX="${CXX:-$(command -v clang++ 2>/dev/null || command -v g++ 2>/dev/null || echo c++)}"
echo "Using C++ compiler: $CXX"

"$CXX" -std=c++17 -Wall -Wextra -Iinclude src/landscape_engine.cpp src/landscape_engine_c.cpp tests/test_engine.cpp -o test_engine
./test_engine

"$CXX" -std=c++17 -Wall -Wextra -Iinclude src/landscape_engine.cpp src/landscape_engine_c.cpp tests/test_comprehensive.cpp -o test_comprehensive
./test_comprehensive

LIB_EXT="so"
if [[ "$OSTYPE" == "darwin"* ]]; then
    LIB_EXT="dylib"
fi
"$CXX" -std=c++17 -shared -fPIC -Iinclude src/landscape_engine.cpp src/landscape_engine_c.cpp -o "liblandscape_engine.${LIB_EXT}"
echo "✓ C++ Core Engine & C ABI verified successfully!"

# 2. Test Web App / PWA Unit Tests
echo ""
echo "[2/3] Running Web PWA JavaScript Engine & AR Projection Unit Tests..."
cd "${SCRIPT_DIR}/web"
node tests/test_astronomy.js
node tests/test_field_kit.js
node tests/test_feature_gate.js
node tests/test_i18n.js
node tests/test_meteor_shower.js
node tests/test_celestial_ephemeris.js
node tests/test_quat.js
node tests/test_orientation_fusion.js
node tests/test_declination.js
node tests/test_sky_sphere.js
node tests/test_ar_view.js
node tests/test_compass_3d.js
node tests/test_golden_vectors.js
echo "✓ Web PWA test suites (astronomy, field kit, feature gate, i18n, meteor shower, celestial ephemeris, quat, fusion, declination, sky sphere, ar view, compass 3d, golden vectors) verified successfully!"

# 3. Test Flutter Mobile App
echo ""
echo "[3/3] Running Flutter Mobile App Analyzer & Test Suite..."
cd "${SCRIPT_DIR}/mobile_app"
flutter analyze
flutter test

echo ""
echo "=========================================================="
echo "   🎉 ALL STELLAR VISTA SUITES PASSED FLAWLESSLY!         "
echo "=========================================================="
