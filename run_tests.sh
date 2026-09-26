#!/usr/bin/env bash
set -e

echo "=========================================================="
echo "      LandscapeHelper - Comprehensive Test Suite          "
echo "=========================================================="

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# 1. Test C++ Astronomical Engine
echo ""
echo "[1/3] Building & Running C++ Engine Test Suites..."
cd "${SCRIPT_DIR}/cpp_core"
clang++ -std=c++17 -Wall -Wextra -Iinclude src/landscape_engine.cpp src/landscape_engine_c.cpp tests/test_engine.cpp -o test_engine
./test_engine

clang++ -std=c++17 -Wall -Wextra -Iinclude src/landscape_engine.cpp src/landscape_engine_c.cpp tests/test_comprehensive.cpp -o test_comprehensive
./test_comprehensive

clang++ -std=c++17 -shared -fPIC -Iinclude src/landscape_engine.cpp src/landscape_engine_c.cpp -o liblandscape_engine.dylib
echo "✓ C++ Core Engine & C ABI verified successfully!"

# 2. Test Web App / PWA Unit Tests
echo ""
echo "[2/3] Running Web PWA JavaScript Engine & AR Projection Unit Tests..."
cd "${SCRIPT_DIR}/web"
node tests/test_astronomy.js
echo "✓ Web Astronomical Engine & AR Projection verified successfully!"

# 3. Test Flutter Mobile App
echo ""
echo "[3/3] Running Flutter Mobile App Analyzer & Test Suite..."
cd "${SCRIPT_DIR}/mobile_app"
flutter analyze
flutter test

echo ""
echo "=========================================================="
echo "   🎉 ALL LANDSCAPEHELPER SUITES PASSED FLAWLESSLY!       "
echo "=========================================================="
