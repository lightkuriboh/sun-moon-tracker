/**
 * Evidence probe E1 - W3C DeviceOrientation (Euler) yaw sign + iOS compass-fusion simulation.
 *
 * Run from the repo root:   node docs/evidence/ar_probe_euler_sign.mjs
 * Exit code 0 = all checks pass, 1 = at least one check fails.
 *
 * ORACLE (derived by hand from the W3C DeviceOrientation spec, NOT from this repo's code):
 *   Phone upright in portrait, back camera looking at compass azimuth H (clockwise from north)
 *   and elevation P above the horizon, absolute frame:
 *       alpha = (360 - H) mod 360     (alpha grows COUNTER-clockwise seen from above)
 *       beta  = 90 + P
 *       gamma = 0
 *   => the camera heading reported by the app MUST equal H and pitch MUST equal P.
 *
 * Before the fix (commit 5d327b4 negated alpha in web/js/ar/quat.js) heading is mirrored:
 *   H=90 (East) is reported as 270 (West).
 */

// Controllable clock so the sensor-fusion filters see realistic dt values.
let NOW = 0;
Object.defineProperty(globalThis, 'performance', { value: { now: () => NOW }, configurable: true });

const quat = await import('../../web/js/ar/quat.js');
const { OrientationFusion } = await import('../../web/js/ar/orientation_fusion.js');

const norm360 = (x) => ((x % 360) + 360) % 360;
const angDiff = (a, b) => { let d = norm360(a - b); return d > 180 ? d - 360 : d; };
let failures = 0;
const check = (name, ok, detail) => {
    console.log(`${ok ? 'PASS' : 'FAIL'}  ${name}${detail ? '  -> ' + detail : ''}`);
    if (!ok) failures++;
};

// ---------------------------------------------------------------- Check 1: pure math
console.log('\n[1] quatFromW3CEuler + camera frame vs analytic oracle (absolute alpha)');
for (const [H, P] of [[0, 0], [90, 0], [180, 0], [270, 0], [90, 30], [225, 60]]) {
    const q = quat.quatMultiply(quat.quatFromW3CEuler(norm360(360 - H), 90 + P, 0), [1, 0, 0, 0]);
    const e = quat.quatGetHeadingPitchRoll(q);
    check(`truth H=${H} P=${P}`,
        Math.abs(angDiff(e.heading, H)) < 0.01 && Math.abs(e.pitch - P) < 0.01,
        `reported H=${e.heading.toFixed(1)} P=${e.pitch.toFixed(1)}`);
}

// ---------------------------------------------------------------- Check 2: iOS fusion
// iOS: alpha is relative to an ARBITRARY start heading, webkitCompassHeading is magnetic heading.
console.log('\n[2] iOS path (deviceorientation + webkitCompassHeading) while the user pans right');
function iosRun(label, headingOfTime, pitch, seconds, maxErrDeg) {
    const f = new OrientationFusion();
    NOW = 1000;
    let worst = 0, last = null;
    for (let i = 0; i <= seconds * 60; i++) {
        NOW += 1000 / 60;
        const H = headingOfTime(i / 60);
        f.handleDeviceOrientation({
            alpha: norm360(137 - H),          // arbitrary reference 137 deg
            beta: 90 + pitch, gamma: 0,
            webkitCompassHeading: norm360(H),
        });
        f.update(NOW);
        if (i > 30) worst = Math.max(worst, Math.abs(angDiff(f.heading, H)));
        last = { truth: norm360(H), shown: f.heading };
    }
    check(label, worst <= maxErrDeg,
        `worst error ${worst.toFixed(1)} deg (limit ${maxErrDeg}); end truth=${last.truth.toFixed(0)} shown=${last.shown.toFixed(0)}`);
}
iosRun('stationary facing East', () => 90, 0, 4, 1.0);
iosRun('pan right 5 deg/s', (s) => 90 + 5 * s, 0, 6, 3.0);
iosRun('pan right 20 deg/s', (s) => 90 + 20 * s, 0, 6, 5.0);

// ---------------------------------------------------------------- Check 3: Android AbsoluteOrientationSensor
// Build the quaternion that a spec-compliant sensor reports for the same pose:
// q = Rz(+alpha) * Rx(beta)   (screen frame -> ENU), order [x,y,z,w].
console.log('\n[3] Android AbsoluteOrientationSensor path (math sanity, spec-style quaternion)');
const D2R = Math.PI / 180;
for (const [H, P, decl] of [[90, 0, 0], [270, 30, 0], [180, 60, 0], [90, 0, -10]]) {
    const q = quat.quatMultiply(
        quat.quatFromAxisAngle([0, 0, 1], (360 - H) * D2R),
        quat.quatFromAxisAngle([1, 0, 0], (90 + P) * D2R));
    const f = new OrientationFusion();
    NOW = 1000;
    f.setDeclination(decl);
    f._onGenericSensorReading(q);
    f.update(NOW); f.update(NOW + 16);
    const expectedHeading = norm360(H + decl);   // true = magnetic + east declination
    check(`truth magnetic H=${H} P=${P} declination=${decl}`,
        Math.abs(angDiff(f.heading, expectedHeading)) < 0.05 && Math.abs(f.pitch - P) < 0.05,
        `reported H=${f.heading.toFixed(1)} P=${f.pitch.toFixed(1)} (expected H=${expectedHeading})`);
}

console.log(failures ? `\n${failures} check(s) FAILED` : '\nAll checks passed');
process.exit(failures ? 1 : 0);
