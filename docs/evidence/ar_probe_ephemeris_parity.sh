#!/usr/bin/env bash
# Evidence probe E3 - proves the web JS astronomy engine and cpp_core agree numerically,
# i.e. the AR line errors are NOT caused by the ephemeris layer.
#
# Run from the repo root:   bash docs/evidence/ar_probe_ephemeris_parity.sh
# Requires: c++ (clang/gcc, C++17) and node >= 18.
set -euo pipefail
cd "$(dirname "$0")/../.."

TMP="$(mktemp -d)"
cat > "$TMP/cmp.cpp" <<'EOF'
#include <cstdio>
#include <initializer_list>
#include "landscape_engine_c.h"
int main() {
  const double lat = 21.03, lon = 105.85, off = 7;
  for (int h : {0, 6, 9, 12, 15, 18, 21}) {
    auto s = landscape_calculate_sun_position(2026, 10, 11, h, 0, 0, off, lat, lon);
    auto m = landscape_calculate_moon_position(2026, 10, 11, h, 0, 0, off, lat, lon);
    std::printf("%02d sun %.2f %.2f moon %.2f %.2f\n", h, s.azimuth, s.altitude, m.azimuth, m.altitude);
  }
}
EOF
c++ -std=c++17 -Icpp_core/include "$TMP/cmp.cpp" cpp_core/src/landscape_engine.cpp cpp_core/src/landscape_engine_c.cpp -o "$TMP/cmp"
"$TMP/cmp" > "$TMP/cpp.txt"

node --input-type=module -e "
import {AstronomyEngine as A} from './web/js/engine/astronomy.js';
for (const h of [0,6,9,12,15,18,21]) {
  const jd = A.calculateJulianDate(2026,10,11,h,0,0,7);
  const s = A.calculateSunPosition(jd,21.03,105.85), m = A.calculateMoonPosition(jd,21.03,105.85);
  console.log(String(h).padStart(2,'0'),'sun',s.azimuth.toFixed(2),s.altitude.toFixed(2),'moon',m.azimuth.toFixed(2),m.altitude.toFixed(2));
}" > "$TMP/js.txt"

echo "--- cpp_core ---"; cat "$TMP/cpp.txt"
echo "--- web JS   ---"; cat "$TMP/js.txt"
if diff -q "$TMP/cpp.txt" "$TMP/js.txt" >/dev/null; then echo "RESULT: identical to 2 decimals"; else echo "RESULT: DIFFERENT"; exit 1; fi
rm -rf "$TMP"
