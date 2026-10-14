import assert from 'node:assert';
import { CometEngine, COMETS_CATALOG } from '../js/engine/comets.js';
import { StellarEngine, BRIGHT_STARS_CATALOG } from '../js/engine/stellars.js';
import { isAndroidPlatform } from '../js/ui/app.js';

console.log("============================================================");
console.log("  LandscapeHelper Celestial Ephemeris Unit Tests            ");
console.log("============================================================");

function testCometEngine() {
    console.log("[TEST 1] Major Comets Catalog & Position Calculation...");
    assert.strictEqual(COMETS_CATALOG.length, 4, "Catalog has 4 major comets");
    for (const c of COMETS_CATALOG) {
        assert.ok(c.id, "Comet has id");
        assert.ok(c.name, "Comet has name");
        assert.ok(c.type, "Comet has type");
        assert.ok(c.perihelionDate, "Comet has perihelion date");
        assert.ok(typeof c.perihelionDistAu === 'number', "Comet has perihelion distance in AU");
        assert.ok(typeof c.peakMagnitude === 'number', "Comet has peak magnitude");
    }

    const date = new Date(2024, 9, 14); // Oct 14, 2024
    const comets = CometEngine.calculateAll(date, 20, 0, 7.0, 21.0285, 105.8542);
    assert.strictEqual(comets.length, 4, "Calculated 4 comets");

    const c2023 = comets.find(c => c.info.id === 'c2023_a3');
    assert.ok(c2023, "C/2023 A3 found");
    assert.ok(c2023.azimuth >= 0 && c2023.azimuth < 360, "Azimuth in [0, 360)");
    assert.ok(c2023.altitude >= -90 && c2023.altitude <= 90, "Altitude in [-90, 90]");
    assert.strictEqual(c2023.isAboveHorizon, c2023.altitude > 0);
    console.log("  ✓ Comet engine calculations PASSED!");
}

function testStellarEngine() {
    console.log("[TEST 2] Bright Stars Catalog & Position Calculation...");
    assert.strictEqual(BRIGHT_STARS_CATALOG.length, 6, "Catalog has 6 bright stars");
    for (const s of BRIGHT_STARS_CATALOG) {
        assert.ok(s.id, "Star has id");
        assert.ok(s.name, "Star has name");
        assert.ok(s.constellation, "Star has constellation");
        assert.ok(typeof s.raHours === 'number', "Star has raHours");
        assert.ok(typeof s.decDeg === 'number', "Star has decDeg");
        assert.ok(typeof s.magnitude === 'number', "Star has magnitude");
    }

    const date = new Date(2024, 9, 14);
    const stars = StellarEngine.calculateAll(date, 22, 0, 7.0, 21.0285, 105.8542);
    assert.strictEqual(stars.length, 6, "Calculated 6 stars");

    const polaris = stars.find(s => s.info.id === 'polaris');
    assert.ok(polaris, "Polaris found");
    // In Hanoi (lat ~21°N), Polaris altitude should be very close to observer latitude (~21°)
    assert.ok(Math.abs(polaris.altitude - 21.0) < 5.0, `Polaris altitude ~21° in Hanoi, got ${polaris.altitude.toFixed(1)}°`);
    assert.strictEqual(polaris.isAboveHorizon, true, "Polaris is above horizon in northern hemisphere");
    console.log("  ✓ Stellar engine calculations PASSED!");
}

function testAndroidPlatformDetection() {
    console.log("[TEST 3] Android Platform Detection Oracle...");

    // Test Android user agent
    const pixel8 = "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36";
    assert.strictEqual(isAndroidPlatform(pixel8), true, "Pixel 8 detected as Android");

    // Test Samsung Galaxy user agent
    const samsung = "Mozilla/5.0 (Linux; Android 13; SM-S918B) AppleWebKit/537.36";
    assert.strictEqual(isAndroidPlatform(samsung), true, "Samsung S23 detected as Android");

    // Test iPhone user agent
    const iphone = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15";
    assert.strictEqual(isAndroidPlatform(iphone), false, "iPhone detected as NOT Android");

    // Test Desktop Chrome user agent
    const winChrome = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36";
    assert.strictEqual(isAndroidPlatform(winChrome), false, "Windows Chrome detected as NOT Android");

    // Test macOS Safari user agent
    const macSafari = "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15";
    assert.strictEqual(isAndroidPlatform(macSafari), false, "macOS Safari detected as NOT Android");

    console.log("  ✓ Android platform detection PASSED!");
}

testCometEngine();
testStellarEngine();
testAndroidPlatformDetection();

console.log("\nAll Celestial Ephemeris unit tests completed successfully!\n");
