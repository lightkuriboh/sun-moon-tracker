#!/usr/bin/env bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${SCRIPT_DIR}"

echo "=========================================================="
echo "    mobile_app - Unit Test Coverage Suite (Target: 90%+)  "
echo "=========================================================="

# 1. Run Flutter tests with coverage flag
echo "Running Flutter test suite with coverage..."
flutter test --coverage

if [[ ! -f "coverage/lcov.info" ]]; then
    echo "Error: coverage/lcov.info was not generated!"
    exit 1
fi

# 2. Parse coverage report with Python
python3 -c '
import sys

lcov_file = "coverage/lcov.info"
lines_found = 0
lines_hit = 0
per_file = {}
current_file = None

with open(lcov_file, "r") as f:
    for line in f:
        line = line.strip()
        if line.startswith("SF:"):
            current_file = line[3:]
            per_file[current_file] = {"found": 0, "hit": 0}
        elif line.startswith("DA:"):
            parts = line[3:].split(",")
            per_file[current_file]["found"] += 1
            if int(parts[1]) > 0:
                per_file[current_file]["hit"] += 1
        elif line.startswith("LF:"):
            lines_found += int(line[3:])
        elif line.startswith("LH:"):
            lines_hit += int(line[3:])

print("")
header_file = "Dart File"
header_lines = "Lines Hit / Total"
header_cov = "Coverage"
header_status = "Status"
print(f"{header_file:<45} {header_lines:<20} {header_cov:<10} {header_status}")
print("-" * 85)

for path, counts in sorted(per_file.items(), key=lambda x: (x[1]["hit"] / x[1]["found"] if x[1]["found"] else 0)):
    f_total = counts["found"]
    f_hit = counts["hit"]
    f_pct = (f_hit / f_total * 100) if f_total else 0
    status = "✅ PASS" if f_pct >= 90.0 else "⚠️ BELOW 90%"
    ratio_str = f"{f_hit} / {f_total}"
    print(f"{path:<45} {ratio_str:<20} {f_pct:6.2f}%    {status}")

overall_pct = (lines_hit / lines_found * 100) if lines_found else 0
print("-" * 85)
overall_status = "✅ PASS (>= 90%)" if overall_pct >= 90.0 else "❌ FAIL (< 90%)"
overall_ratio = f"{lines_hit} / {lines_found}"
title_overall = "OVERALL MOBILE_APP"
print(f"{title_overall:<45} {overall_ratio:<20} {overall_pct:6.2f}%    {overall_status}")
print("")

if overall_pct < 90.0:
    print(f"FAILED: Overall coverage {overall_pct:.2f}% is below target 90.00%!")
    sys.exit(1)
else:
    print(f"SUCCESS: Overall coverage {overall_pct:.2f}% meets target 90.00%+!")
'
