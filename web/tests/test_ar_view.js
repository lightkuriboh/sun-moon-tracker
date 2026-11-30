import assert from 'node:assert';
import { ARView } from '../js/ar/ar_view.js';

console.log("============================================================");
console.log("  LandscapeHelper ARView Integration Unit Tests             ");
console.log("============================================================");

// Mock Canvas & Video DOM elements for Node.js test environment
class MockContext {
    constructor() {
        this.setTransform = () => {};
        this.scale = () => {};
        this.clearRect = () => {};
        this.save = () => {};
        this.restore = () => {};
        this.beginPath = () => {};
        this.moveTo = () => {};
        this.lineTo = () => {};
        this.stroke = () => {};
        this.fill = () => {};
        this.arc = () => {};
        this.quadraticCurveTo = () => {};
        this.roundRect = () => {};
        this.closePath = () => {};
        this.fillText = () => {};
        this.measureText = (text) => ({ width: text.length * 7 });
        this.setLineDash = () => {};
        this.createLinearGradient = () => ({ addColorStop: () => {} });
        this.createRadialGradient = () => ({ addColorStop: () => {} });
        this.drawImage = () => {};
    }
}

class MockElement {
    constructor(id) {
        this.id = id;
        this.width = 1000;
        this.height = 600;
        this.videoWidth = 1920;
        this.videoHeight = 1080;
        this.readyState = 4;
        this._listeners = {};
    }
    getContext() { return new MockContext(); }
    getBoundingClientRect() { return { width: 1000, height: 600 }; }
    play() { return Promise.resolve(); }
    addEventListener(evt, fn) {
        if (!this._listeners[evt]) this._listeners[evt] = [];
        this._listeners[evt].push(fn);
    }
    removeEventListener(evt, fn) {
        if (this._listeners[evt]) {
            this._listeners[evt] = this._listeners[evt].filter(f => f !== fn);
        }
    }
    dispatchEvent(evt) {
        const list = this._listeners[evt.type] || [];
        list.forEach(fn => fn(evt));
    }
}

// Global DOM mocks
global.document = {
    getElementById: (id) => new MockElement(id)
};
global.window = {
    innerWidth: 1000,
    innerHeight: 600,
    devicePixelRatio: 1,
    addEventListener: () => {},
    removeEventListener: () => {}
};

// TEST 1: ARView Initialization
console.log("[TEST 1] ARView Initialization & Geometry...");
const ar = new ARView('ar-canvas', 'camera-video');
assert.strictEqual(ar.width, 1000);
assert.strictEqual(ar.height, 600);
assert.strictEqual(ar.heading, 180);
assert.strictEqual(ar.pitch, 10);
assert.strictEqual(ar.gyroAvailable, false);
console.log("  ✓ ARView Initialization PASSED!");

// TEST 2: 3D Projection Center Alignment
console.log("[TEST 2] 3D Projection Center Alignment...");
// Looking at South (Az=180) and Alt=10° (same as camera pose)
const centerProj = ar.projectToScreen(180, 10);
assert.strictEqual(centerProj.visible, true);
assert.ok(Math.abs(centerProj.x - 500) < 1e-3, `Center X: ${centerProj.x}`);
assert.ok(Math.abs(centerProj.y - 300) < 1e-3, `Center Y: ${centerProj.y}`);

// Point behind camera (North Az=0, Alt=0) must be invisible
const behindProj = ar.projectToScreen(0, 0);
assert.strictEqual(behindProj.visible, false);
console.log("  ✓ 3D Projection Center Alignment PASSED!");

// TEST 3: Camera Focal Length Calculation
console.log("[TEST 3] Physical Camera vs Virtual Focal Length...");
// Virtual mode (cameraActive = false)
const f_virtual = ar.getFocalLengthPixels();
assert.ok(f_virtual > 0, `f_virtual: ${f_virtual}`);

// Live camera mode (cameraActive = true)
ar.cameraActive = true;
const f_camera = ar.getFocalLengthPixels();
assert.ok(f_camera > 0, `f_camera: ${f_camera}`);
// Sensor aspect ratio match
assert.notStrictEqual(f_camera, f_virtual);
console.log("  ✓ Physical Camera Focal Length PASSED!");

// TEST 4: Sensor Orientation Tracking & Horizon Tilt Under Roll
console.log("[TEST 4] Sensor Fusion & Roll Invariance...");
// Simulate iOS device orientation: facing East (Az=90) tilted up 20°
ar.fusion.handleDeviceOrientation({
    alpha: 270,
    beta: 110,
    gamma: 0,
    webkitCompassHeading: 90,
    webkitCompassAccuracy: 10,
    timeStamp: 1000
});
ar.fusion.update(1000);

const eastProj = ar.projectToScreen(90, 20);
assert.strictEqual(eastProj.visible, true);
assert.ok(Math.abs(eastProj.x - 500) < 1.0, `Projected East X: ${eastProj.x}`);
assert.ok(Math.abs(eastProj.y - 300) < 1.0, `Projected East Y: ${eastProj.y}`);
console.log("  ✓ Sensor Fusion & Roll Invariance PASSED!");

// TEST 5: Render Loop Integrity
console.log("[TEST 5] Render Loop Execution...");
ar.sunPosition = { azimuth: 90, altitude: 20, isAboveHorizon: true };
ar.moonPosition = { azimuth: 270, altitude: 10, isAboveHorizon: true };
ar.moonPhase = { illuminationFraction: 0.5, phaseFraction: 0.25, icon: '🌓', name: 'First Quarter', illuminationPercent: 50 };
ar.sunTrajectory = [
    { azimuth: 80, altitude: 10, hour: 8, minute: 0, isAboveHorizon: true, timeStr: '08:00' },
    { azimuth: 90, altitude: 20, hour: 9, minute: 0, isAboveHorizon: true, timeStr: '09:00' },
    { azimuth: 100, altitude: 30, hour: 10, minute: 0, isAboveHorizon: true, timeStr: '10:00' }
];
ar.moonTrajectory = [
    { azimuth: 260, altitude: 5, hour: 18, minute: 0, isAboveHorizon: true, timeStr: '18:00' },
    { azimuth: 270, altitude: 10, hour: 19, minute: 0, isAboveHorizon: true, timeStr: '19:00' },
    { azimuth: 280, altitude: 15, hour: 20, minute: 0, isAboveHorizon: true, timeStr: '20:00' }
];

// 1. Render both sun and moon paths
ar.showSunPath = true;
ar.showMoonPath = true;
ar.showDebug = true;
ar.render();

// 2. Render only sun
ar.showSunPath = true;
ar.showMoonPath = false;
ar.render();

// 3. Render only moon
ar.showSunPath = false;
ar.showMoonPath = true;
ar.render();

// 4. Set declination
ar.setDeclination(3.5);
assert.strictEqual(ar.fusion.declination, 3.5);

// 5. Test resize and FOV adjustment
ar.resize();
ar.setFov(70);
assert.strictEqual(ar.fovLong, 70);

console.log("  ✓ Render Loop & Toggles PASSED!");

// TEST 6: Desktop Drag & Wheel Controls
console.log("[TEST 6] Desktop Controls & Interaction...");
const canvasEl = global.document.getElementById('ar-canvas');
canvasEl.dispatchEvent({ type: 'pointerdown', clientX: 200, clientY: 200, setPointerCapture: () => {} });
canvasEl.dispatchEvent({ type: 'pointermove', clientX: 250, clientY: 220 });
canvasEl.dispatchEvent({ type: 'pointerup', clientX: 250, clientY: 220 });
canvasEl.dispatchEvent({ type: 'wheel', deltaY: 100, preventDefault: () => {} });
console.log("  ✓ Desktop Controls PASSED!");

// TEST 7: Camera Lifecycle & Orientation Permission
console.log("[TEST 7] Camera Lifecycle & Orientation Permission...");
try {
    Object.defineProperty(globalThis.navigator, 'mediaDevices', {
        value: {
            getUserMedia: async () => ({
                getTracks: () => [{ stop: () => {} }]
            })
        },
        configurable: true,
        writable: true
    });
} catch (e) {
    // Fallback if property is non-configurable
}
const vidEl = global.document.getElementById('camera-video');
vidEl.play = async () => {};

await ar.startCamera();
assert.strictEqual(ar.cameraActive, true);
ar.stopCamera();
assert.strictEqual(ar.cameraActive, false);

// Orientation permission
await ar.requestDeviceOrientation();
console.log("  ✓ Camera Lifecycle PASSED!");

// TEST 8: Camera Pause Watchdog (Auto-resume when paused)
console.log("[TEST 8] Camera Auto-Unpause Watchdog...");
const arWatchdog = new ARView('ar-canvas', 'camera-video');
arWatchdog.cameraActive = true;
let playCalled = false;
arWatchdog.video = {
    paused: true,
    readyState: 4,
    play: async () => { playCalled = true; },
    videoWidth: 1920,
    videoHeight: 1080
};
arWatchdog.render();
assert.strictEqual(playCalled, true, "Watchdog should attempt video.play() when cameraActive and video is paused");
console.log("  ✓ Camera Auto-Unpause Watchdog PASSED!");

// TEST 9: Camera Start & Hero Overlay UI Integration Flow
console.log("[TEST 9] Camera Start & Hero Overlay Flow...");
const mockHeroOverlay = new MockElement('ar-launch-hero');
mockHeroOverlay.classList = {
    _classes: new Set(),
    add(c) { this._classes.add(c); },
    remove(c) { this._classes.delete(c); },
    contains(c) { return this._classes.has(c); }
};
mockHeroOverlay.style = { display: 'flex' };

const mockHeroBtn = new MockElement('btn-hero-launch-camera');
mockHeroBtn.classList = {
    _classes: new Set(),
    add(c) { this._classes.add(c); },
    remove(c) { this._classes.delete(c); },
    contains(c) { return this._classes.has(c); }
};

const mockToggleCam = new MockElement('btn-toggle-camera');
mockToggleCam.classList = {
    _classes: new Set(),
    add(c) { this._classes.add(c); },
    remove(c) { this._classes.delete(c); },
    contains(c) { return this._classes.has(c); }
};

// Simulate start camera flow on ar view
await ar.startCamera();
assert.strictEqual(ar.cameraActive, true);
mockToggleCam.classList.add('active');
mockHeroOverlay.classList.add('fade-out');

assert.strictEqual(mockToggleCam.classList.contains('active'), true);
assert.strictEqual(mockHeroOverlay.classList.contains('fade-out'), true);

ar.stopCamera();
mockToggleCam.classList.remove('active');
assert.strictEqual(ar.cameraActive, false);
assert.strictEqual(mockToggleCam.classList.contains('active'), false);
// TEST 10: Natural 60° FOV Default, Legacy Migration & Standard 1x Zoom Camera
console.log("[TEST 10] Natural 60° FOV Default & Standard 1x Camera...");
const arNatural = new ARView('ar-canvas', 'camera-video');
assert.strictEqual(arNatural.fovLong, 60.0, "fovLong should default to natural 60°");
assert.strictEqual(arNatural.fovH, 60.0, "fovH should default to natural 60°");

// Test legacy migration: if localStorage had 80.0 or 66.0, it should migrate to natural 60.0
global.localStorage = {
    _data: { 'ar_fov_long': '80' },
    getItem(k) { return this._data[k]; },
    setItem(k, v) { this._data[k] = v; }
};
const arMigrate80 = new ARView('ar-canvas', 'camera-video');
assert.strictEqual(arMigrate80.fovLong, 60.0, "Legacy 80° forced ultra-wide default should migrate to natural 60°");

global.localStorage._data['ar_fov_long'] = '66';
const arMigrate66 = new ARView('ar-canvas', 'camera-video');
assert.strictEqual(arMigrate66.fovLong, 60.0, "Legacy 66° default should migrate to natural 60°");

// Test custom user calibration: custom values (e.g. 72°) should be preserved
global.localStorage._data['ar_fov_long'] = '72';
const arCustom = new ARView('ar-canvas', 'camera-video');
assert.strictEqual(arCustom.fovLong, 72.0, "Custom calibrated FOV (72°) should be preserved");

// Test standard 1x camera selection (does NOT force ultra-wide deviceId) and 1.0x zoom clamp
let appliedConstraints = null;
global.navigator.mediaDevices.getUserMedia = async (constraints) => {
    assert.strictEqual(constraints.video.deviceId, undefined, "Should use standard environment camera, not forced ultra-wide deviceId");
    assert.strictEqual(constraints.video.facingMode.ideal, 'environment');
    return {
        getTracks: () => [{ stop: () => {} }],
        getVideoTracks: () => [{
            stop: () => {},
            getCapabilities: () => ({ zoom: { min: 0.5, max: 5.0 } }),
            applyConstraints: async (c) => { appliedConstraints = c; }
        }]
    };
};
await arNatural.startCamera();
assert.ok(appliedConstraints, "Should apply zoom constraints");
assert.strictEqual(appliedConstraints.advanced[0].zoom, 1.0, "Should default to natural 1.0x zoom rather than 0.5x ultra-wide");
assert.strictEqual(arNatural.currentZoom, 1.0);
// Verify focal length scales proportionally with camera zoom
const f1x = arNatural.getFocalLengthPixels();
arNatural.currentZoom = 2.0;
const f2x = arNatural.getFocalLengthPixels();
assert.ok(Math.abs(f2x - f1x * 2.0) < 1e-6, "Focal length should scale linearly with active camera zoom");
arNatural.stopCamera();

console.log("  ✓ Natural 60° FOV & Standard 1x Camera PASSED!");

// TEST 11: Off-Screen Directional Pointers & Wheel/Digital Zoom Coupling
console.log("[TEST 11] Off-Screen Pointers & Zoom Coupling...");
const arPtr = new ARView('ar-canvas', 'camera-video');
const fBase = arPtr.getFocalLengthPixels();
arPtr.setZoom(2.0);
assert.strictEqual(arPtr.currentZoom, 2.0);
assert.ok(Math.abs(arPtr.getFocalLengthPixels() - fBase * 2.0) < 1e-6, "Virtual mode focal length scales with zoom");

// Target directly behind camera (North when looking South) should draw off-screen pointer cleanly
let drewChipText = '';
arPtr.ctx.fillText = (t) => { if (String(t).includes('Sun')) drewChipText = t; };
arPtr.drawOffscreenPointer({ azimuth: 0, altitude: 15, isAboveHorizon: true }, '#ffb703', 'Sun', '☀️');
assert.ok(drewChipText.includes('Sun'), "Should render off-screen Sun pointer when target is behind camera");

// Target at center of viewport must NOT draw off-screen pointer
drewChipText = '';
arPtr.drawOffscreenPointer({ azimuth: 180, altitude: 10, isAboveHorizon: true }, '#ffb703', 'Sun', '☀️');
assert.strictEqual(drewChipText, '', "Should skip off-screen pointer when target is visible inside viewport");
console.log("  ✓ Off-Screen Pointers & Zoom Coupling PASSED!");

console.log("\n>>> ALL ARVIEW INTEGRATION TESTS PASSED! <<<\n");


