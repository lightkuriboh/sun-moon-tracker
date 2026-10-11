/**
 * Evidence probe E2 - accuracy of web/js/engine/declination.js (truncated degree-3 harmonic model).
 *
 * Run from the repo root:   node docs/evidence/ar_probe_declination.mjs
 *
 * IMPORTANT: the "reference" values below are APPROXIMATE (+-0.7 deg) figures recalled from the
 * NOAA/BGS WMM-2025 calculators; they are NOT authoritative. Their only purpose is to show that the
 * current implementation is off by several degrees at some sites. Before relying on any number,
 * replace this table with the official WMM2025 test values (WMM2025_TestValues.txt shipped in the
 * NOAA WMM coefficient package) - see docs/AR_IMPLEMENTATION_PLAN.md task GEO-1.
 */
import { getDeclination } from '../../web/js/engine/declination.js';

const sites = [
    // name,        lat,    lon,     approx reference declination (deg, east positive)
    ['Hanoi',        21.03,  105.85,  -1.3],
    ['Singapore',     1.35,  103.82,   0.0],
    ['Ho Chi Minh',  10.80,  106.70,  -0.8],
    ['Tokyo',        35.68,  139.70,  -7.7],
    ['Beijing',      39.90,  116.40,  -6.8],
    ['New York',     40.71,  -74.00, -12.8],
    ['San Francisco',37.77, -122.40,  12.9],
    ['London',       51.50,   -0.12,   1.0],
    ['Sydney',      -33.87,  151.20,  12.7],
];
const when = new Date('2026-10-11');
let worst = 0;
for (const [name, lat, lon, ref] of sites) {
    const v = getDeclination(lat, lon, when);
    const err = v - ref;
    worst = Math.max(worst, Math.abs(err));
    console.log(`${name.padEnd(14)} model=${v.toFixed(1).padStart(6)}  ref~${ref.toFixed(1).padStart(6)}  err=${err.toFixed(1).padStart(5)}`);
}
console.log(`\nworst absolute error ~ ${worst.toFixed(1)} deg  (target after GEO-1: < 0.5 deg vs official test values)`);
