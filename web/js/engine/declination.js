/**
 * declination.js - Earth Magnetic Declination Calculation Engine
 *
 * Implements full degree-12 spherical harmonic geomagnetic field synthesis
 * using the official NOAA/BGS World Magnetic Model (WMM-2025, public domain,
 * epoch 2025.0–2030.0) on the WGS-84 ellipsoid with secular variation.
 *
 * Returns positive values for East declination (magnetic north is East of true north)
 * and negative values for West declination.
 */

const DEG2RAD = Math.PI / 180.0;
const RAD2DEG = 180.0 / Math.PI;
const MAX_DEG = 12;

// Official NOAA/BGS WMM-2025 Gauss coefficients [n, m, g_nm, h_nm, dg_nm, dh_nm]
// Units: nT and nT/yr; Epoch: 2025.0 (Release: 2024-11-13)
const WMM2025_COEFFS = [
    [1,  0, -29351.8,     0.0,  12.0,   0.0],
    [1,  1,  -1410.8,  4545.4,   9.7, -21.5],
    [2,  0,  -2556.6,     0.0, -11.6,   0.0],
    [2,  1,   2951.1, -3133.6,  -5.2, -27.7],
    [2,  2,   1649.3,  -815.1,  -8.0, -12.1],
    [3,  0,   1361.0,     0.0,  -1.3,   0.0],
    [3,  1,  -2404.1,   -56.6,  -4.2,   4.0],
    [3,  2,   1243.8,   237.5,   0.4,  -0.3],
    [3,  3,    453.6,  -549.5, -15.6,  -4.1],
    [4,  0,    895.0,     0.0,  -1.6,   0.0],
    [4,  1,    799.5,   278.6,  -2.4,  -1.1],
    [4,  2,     55.7,  -133.9,  -6.0,   4.1],
    [4,  3,   -281.1,   212.0,   5.6,   1.6],
    [4,  4,     12.1,  -375.6,  -7.0,  -4.4],
    [5,  0,   -233.2,     0.0,   0.6,   0.0],
    [5,  1,    368.9,    45.4,   1.4,  -0.5],
    [5,  2,    187.2,   220.2,   0.0,   2.2],
    [5,  3,   -138.7,  -122.9,   0.6,   0.4],
    [5,  4,   -142.0,    43.0,   2.2,   1.7],
    [5,  5,     20.9,   106.1,   0.9,   1.9],
    [6,  0,     64.4,     0.0,  -0.2,   0.0],
    [6,  1,     63.8,   -18.4,  -0.4,   0.3],
    [6,  2,     76.9,    16.8,   0.9,  -1.6],
    [6,  3,   -115.7,    48.8,   1.2,  -0.4],
    [6,  4,    -40.9,   -59.8,  -0.9,   0.9],
    [6,  5,     14.9,    10.9,   0.3,   0.7],
    [6,  6,    -60.7,    72.7,   0.9,   0.9],
    [7,  0,     79.5,     0.0,   0.0,   0.0],
    [7,  1,    -77.0,   -48.9,  -0.1,   0.6],
    [7,  2,     -8.8,   -14.4,  -0.1,   0.5],
    [7,  3,     59.3,    -1.0,   0.5,  -0.8],
    [7,  4,     15.8,    23.4,  -0.1,   0.0],
    [7,  5,      2.5,    -7.4,  -0.8,  -1.0],
    [7,  6,    -11.1,   -25.1,  -0.8,   0.6],
    [7,  7,     14.2,    -2.3,   0.8,  -0.2],
    [8,  0,     23.2,     0.0,  -0.1,   0.0],
    [8,  1,     10.8,     7.1,   0.2,  -0.2],
    [8,  2,    -17.5,   -12.6,   0.0,   0.5],
    [8,  3,      2.0,    11.4,   0.5,  -0.4],
    [8,  4,    -21.7,    -9.7,  -0.1,   0.4],
    [8,  5,     16.9,    12.7,   0.3,  -0.5],
    [8,  6,     15.0,     0.7,   0.2,  -0.6],
    [8,  7,    -16.8,    -5.2,   0.0,   0.3],
    [8,  8,      0.9,     3.9,   0.2,   0.2],
    [9,  0,      4.6,     0.0,   0.0,   0.0],
    [9,  1,      7.8,   -24.8,  -0.1,  -0.3],
    [9,  2,      3.0,    12.2,   0.1,   0.3],
    [9,  3,     -0.2,     8.3,   0.3,  -0.3],
    [9,  4,     -2.5,    -3.3,  -0.3,   0.3],
    [9,  5,    -13.1,    -5.2,   0.0,   0.2],
    [9,  6,      2.4,     7.2,   0.3,  -0.1],
    [9,  7,      8.6,    -0.6,  -0.1,  -0.2],
    [9,  8,     -8.7,     0.8,   0.1,   0.4],
    [9,  9,    -12.9,    10.0,  -0.1,   0.1],
    [10, 0,     -1.3,     0.0,   0.1,   0.0],
    [10, 1,     -6.4,     3.3,   0.0,   0.0],
    [10, 2,      0.2,     0.0,   0.1,   0.0],
    [10, 3,      2.0,     2.4,   0.1,  -0.2],
    [10, 4,     -1.0,     5.3,   0.0,   0.1],
    [10, 5,     -0.6,    -9.1,  -0.3,  -0.1],
    [10, 6,     -0.9,     0.4,   0.0,   0.1],
    [10, 7,      1.5,    -4.2,  -0.1,   0.0],
    [10, 8,      0.9,    -3.8,  -0.1,  -0.1],
    [10, 9,     -2.7,     0.9,   0.0,   0.2],
    [10, 10,    -3.9,    -9.1,   0.0,   0.0],
    [11, 0,      2.9,     0.0,   0.0,   0.0],
    [11, 1,     -1.5,     0.0,   0.0,   0.0],
    [11, 2,     -2.5,     2.9,   0.0,   0.1],
    [11, 3,      2.4,    -0.6,   0.0,   0.0],
    [11, 4,     -0.6,     0.2,   0.0,   0.1],
    [11, 5,     -0.1,     0.5,  -0.1,   0.0],
    [11, 6,     -0.6,    -0.3,   0.0,   0.0],
    [11, 7,     -0.1,    -1.2,   0.0,   0.1],
    [11, 8,      1.1,    -1.7,  -0.1,   0.0],
    [11, 9,     -1.0,    -2.9,   0.1,   0.0],
    [11, 10,    -0.2,    -1.8,  -0.1,   0.0],
    [11, 11,     2.6,    -2.3,  -0.1,   0.0],
    [12, 0,     -2.0,     0.0,   0.0,   0.0],
    [12, 1,     -0.2,    -1.3,   0.0,   0.0],
    [12, 2,      0.3,     0.7,   0.0,   0.0],
    [12, 3,      1.2,     1.0,   0.0,  -0.1],
    [12, 4,     -1.3,    -1.4,   0.0,   0.1],
    [12, 5,      0.6,     0.0,   0.0,   0.0],
    [12, 6,      0.6,     0.6,   0.1,   0.0],
    [12, 7,      0.5,    -0.1,   0.0,   0.0],
    [12, 8,     -0.1,     0.8,   0.0,   0.0],
    [12, 9,     -0.4,     0.1,   0.0,   0.0],
    [12, 10,    -0.2,    -1.0,  -0.1,   0.0],
    [12, 11,    -1.3,     0.1,   0.0,   0.0],
    [12, 12,    -0.7,     0.2,  -0.1,  -0.1]
];

/**
 * Computes magnetic declination (degrees) at given geodetic latitude, longitude,
 * date/decimal year, and optional WGS-84 altitude in km.
 *
 * @param {number} latDeg - Geographic latitude (-90 to +90 degrees)
 * @param {number} lonDeg - Geographic longitude (-180 to +180 degrees, East positive)
 * @param {Date|number} [date] - Optional Date or decimal year (e.g. 2027.5)
 * @param {number} [altKm=0.0] - Altitude above WGS-84 ellipsoid in km
 * @returns {number} Magnetic declination in degrees [-180, +180]
 */
export function getDeclination(latDeg, lonDeg, date = new Date(), altKm = 0.0) {
    if (typeof latDeg !== 'number' || typeof lonDeg !== 'number' ||
        !Number.isFinite(latDeg) || !Number.isFinite(lonDeg) || !Number.isFinite(altKm)) {
        return 0.0;
    }

    let decimalYear = 2026.0;
    if (date instanceof Date && !isNaN(date.getTime())) {
        const y = date.getUTCFullYear();
        const startOfYear = Date.UTC(y, 0, 1);
        const startOfNext = Date.UTC(y + 1, 0, 1);
        decimalYear = y + (date.getTime() - startOfYear) / (startOfNext - startOfYear);
    } else if (typeof date === 'number' && Number.isFinite(date)) {
        decimalYear = date;
    }

    const latClamped = Math.max(-89.99, Math.min(89.99, latDeg));
    const dt = Math.max(-5.0, Math.min(10.0, decimalYear - 2025.0));

    // WGS-84 ellipsoid constants (km)
    const A_WGS = 6378.137;
    const F_WGS = 1.0 / 298.257223563;
    const E2_WGS = F_WGS * (2.0 - F_WGS);
    const A_REF = 6371.2;

    const phi = latClamped * DEG2RAD;
    const lam = lonDeg * DEG2RAD;
    const sinPhi = Math.sin(phi);
    const cosPhi = Math.cos(phi);

    const rc = A_WGS / Math.sqrt(1.0 - E2_WGS * sinPhi * sinPhi);
    const xp = (rc + altKm) * cosPhi;
    const zp = (rc * (1.0 - E2_WGS) + altKm) * sinPhi;
    const r = Math.hypot(xp, zp);
    const sinPhiGc = zp / r;
    const cosPhiGc = xp / r;

    // Schmidt quasi-normalized associated Legendre functions P[n][m] and dP/d(phi_gc)
    const P = Array.from({ length: MAX_DEG + 1 }, () => new Float64Array(MAX_DEG + 1));
    const dP = Array.from({ length: MAX_DEG + 1 }, () => new Float64Array(MAX_DEG + 1));
    P[0][0] = 1.0;

    for (let n = 1; n <= MAX_DEG; n++) {
        for (let m = 0; m <= n; m++) {
            if (m === n) {
                P[n][m] = cosPhiGc * P[n - 1][m - 1];
                dP[n][m] = cosPhiGc * dP[n - 1][m - 1] - sinPhiGc * P[n - 1][m - 1];
                if (n > 1) {
                    const s = Math.sqrt((2 * n - 1) / (2 * n));
                    P[n][m] *= s;
                    dP[n][m] *= s;
                }
            } else if (m === n - 1) {
                const s = Math.sqrt(2 * n - 1);
                P[n][m] = s * sinPhiGc * P[n - 1][m];
                dP[n][m] = s * (sinPhiGc * dP[n - 1][m] + cosPhiGc * P[n - 1][m]);
            } else {
                const denom = (n - m) * (n + m);
                const k1 = Math.sqrt(((2 * n - 1) * (2 * n - 1)) / denom);
                const k2 = Math.sqrt(((n - 1 - m) * (n - 1 + m)) / denom);
                P[n][m] = k1 * sinPhiGc * P[n - 1][m] - k2 * P[n - 2][m];
                dP[n][m] = k1 * (sinPhiGc * dP[n - 1][m] + cosPhiGc * P[n - 1][m]) - k2 * dP[n - 2][m];
            }
        }
    }

    const cosM = new Float64Array(MAX_DEG + 1);
    const sinM = new Float64Array(MAX_DEG + 1);
    cosM[0] = 1.0;
    sinM[0] = 0.0;
    cosM[1] = Math.cos(lam);
    sinM[1] = Math.sin(lam);
    for (let m = 2; m <= MAX_DEG; m++) {
        cosM[m] = cosM[m - 1] * cosM[1] - sinM[m - 1] * sinM[1];
        sinM[m] = sinM[m - 1] * cosM[1] + cosM[m - 1] * sinM[1];
    }

    const ratio = A_REF / r;
    const rpow = new Float64Array(MAX_DEG + 1);
    rpow[0] = ratio * ratio;
    for (let n = 1; n <= MAX_DEG; n++) {
        rpow[n] = rpow[n - 1] * ratio;
    }

    let bxGc = 0.0;
    let byGc = 0.0;
    let bzGc = 0.0;

    for (let i = 0; i < WMM2025_COEFFS.length; i++) {
        const c = WMM2025_COEFFS[i];
        const n = c[0];
        const m = c[1];
        const gnm = c[2] + dt * c[4];
        const hnm = c[3] + dt * c[5];
        const cTerm = gnm * cosM[m] + hnm * sinM[m];
        const sTerm = gnm * sinM[m] - hnm * cosM[m];
        const rp = rpow[n];

        bxGc -= rp * cTerm * dP[n][m];
        if (Math.abs(cosPhiGc) > 1e-10) {
            byGc += rp * m * sTerm * P[n][m] / cosPhiGc;
        }
        bzGc -= rp * (n + 1) * cTerm * P[n][m];
    }

    // Rotate geocentric field components to geodetic local tangent frame
    const psi = Math.atan2(sinPhiGc, cosPhiGc) - phi;
    const bx = bxGc * Math.cos(psi) - bzGc * Math.sin(psi);
    const by = byGc;

    return Math.atan2(by, bx) * RAD2DEG;
}
