#!/usr/bin/env bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${SCRIPT_DIR}"

echo "=========================================================="
echo "      cpp_core - Unit Test Coverage Suite (Target: 90%+)  "
echo "=========================================================="

CXX="${CXX:-$(command -v clang++ 2>/dev/null || command -v g++ 2>/dev/null || echo c++)}"
echo "Using C++ compiler: $CXX"

# 1. Clean previous coverage artifacts
rm -f *.gcda *.gcno *.gcov src/*.gcda src/*.gcno src/*.gcov *.o test_engine_cov test_comp_cov

# 2. Compile source files with coverage flags
"$CXX" -std=c++17 -Wall -Wextra -O0 --coverage -fprofile-arcs -ftest-coverage -Iinclude -c src/landscape_engine.cpp -o landscape_engine.o
"$CXX" -std=c++17 -Wall -Wextra -O0 --coverage -fprofile-arcs -ftest-coverage -Iinclude -c src/landscape_engine_c.cpp -o landscape_engine_c.o

# 3. Link test binaries with coverage instrumentation
"$CXX" -std=c++17 -Wall -Wextra -O0 --coverage -fprofile-arcs -ftest-coverage -Iinclude landscape_engine.o landscape_engine_c.o tests/test_engine.cpp -o test_engine_cov
"$CXX" -std=c++17 -Wall -Wextra -O0 --coverage -fprofile-arcs -ftest-coverage -Iinclude landscape_engine.o landscape_engine_c.o tests/test_comprehensive.cpp -o test_comp_cov

# 4. Execute test suites
echo ""
echo "Running test suites..."
./test_engine_cov
./test_comp_cov

# 5. Run gcov and parse coverage
echo ""
echo "Generating coverage report with gcov..."
gcov -o . landscape_engine.o landscape_engine_c.o > /dev/null 2>&1

python3 -c '
import sys, re

files = [
    ("src/landscape_engine.cpp", "landscape_engine.cpp.gcov"),
    ("src/landscape_engine_c.cpp", "landscape_engine_c.cpp.gcov")
]

total_lines = 0
hit_lines = 0

print("")
header_file = "Source File"
header_lines = "Lines Hit / Total"
header_cov = "Coverage"
header_status = "Status"
print(f"{header_file:<35} {header_lines:<20} {header_cov:<10} {header_status}")
print("-" * 75)

for src_name, gcov_file in files:
    src_total = 0
    src_hit = 0
    try:
        with open(gcov_file, "r") as f:
            for line in f:
                parts = line.split(":", 2)
                if len(parts) >= 2:
                    count_str = parts[0].strip()
                    if count_str == "-":
                        continue
                    elif count_str == "#####":
                        src_total += 1
                    else:
                        try:
                            c = int(count_str)
                            src_total += 1
                            if c > 0:
                                src_hit += 1
                        except ValueError:
                            pass
    except FileNotFoundError:
        print(f"Error: {gcov_file} not found")
        sys.exit(1)

    pct = (src_hit / src_total * 100) if src_total > 0 else 0
    status = "✅ PASS" if pct >= 90.0 else "❌ FAIL"
    ratio_str = f"{src_hit} / {src_total}"
    print(f"{src_name:<35} {ratio_str:<20} {pct:6.2f}%    {status}")
    total_lines += src_total
    hit_lines += src_hit

overall_pct = (hit_lines / total_lines * 100) if total_lines > 0 else 0
print("-" * 75)
overall_status = "✅ PASS (>= 90%)" if overall_pct >= 90.0 else "❌ FAIL (< 90%)"
overall_ratio = f"{hit_lines} / {total_lines}"
title_overall = "OVERALL CPP_CORE"
print(f"{title_overall:<35} {overall_ratio:<20} {overall_pct:6.2f}%    {overall_status}")
print("")

if overall_pct < 90.0:
    sys.exit(1)
'

# Clean up intermediate binaries and gcov files
rm -f *.o test_engine_cov test_comp_cov *.gcov
