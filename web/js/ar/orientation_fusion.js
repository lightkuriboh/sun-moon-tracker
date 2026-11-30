/**
 * orientation_fusion.js - High-Performance Sensor Fusion & Orientation Engine for AR
 *
 * Fuses high-rate gyroscope readings with absolute compass references using:
 * 1. Single-source-of-truth sensor selection (AbsoluteOrientationSensor -> deviceorientationabsolute -> iOS webkitCompassHeading)
 * 2. 3D Camera-forward vector heading comparison (eliminating Euler gimbal & pitch coupling artifacts)
 * 3. Strict tilt & motion gating with slow exponential filter (freezing yaw during high pitch)
 * 4. Magnetic declination integration for true astronomical North alignment
 * 5. Adaptive quaternion SLERP smoothing with stationary deadband
 * 6. Detailed diagnostics and diagnostic logging for ?debug=1
 */

import {
    quatIdentity,
    quatFromAxisAngle,
    quatMultiply,
    quatInverse,
    quatSlerp,
    quatNormalize,
    quatFromW3CEuler,
    quatFromHeadingPitch,
    quatGetHeadingPitchRoll,
    shortestAngleDeg
} from './quat.js';

const DEG2RAD = Math.PI / 180.0;
const RAD2DEG = 180.0 / Math.PI;

export class OrientationFusion {
    constructor() {
        // Sensor state
        this.gyroAvailable = false;
        this.compassAvailable = false;
        this.compassAccuracy = null; // degrees (null if unknown)
        this.activeSource = 'none'; // 'generic-sensor' | 'dev-orient-absolute' | 'ios-compass' | 'relative' | 'manual'
        
        // Calibration & magnetic declination
        this.calibrationOffset = 0.0; // Manual user adjustment degrees
        this.declination = 0.0;       // Magnetic declination (deg) from location
        
        // Raw sensor readings
        this._rawAlpha = 0.0;
        this._rawBeta = 90.0; // Default upright portrait
        this._rawGamma = 0.0;
        this._lastEventTime = 0;
        this._eventCount = 0;
        this._eventRateHz = 0;
        this._lastRateCheckTime = (typeof performance !== 'undefined') ? performance.now() : Date.now();
        this._screenAngle = 0;

        // Yaw Complementary Filter
        this._yawOffset = 0.0; // Degrees added to relative yaw around Earth Z
        this._yawOffsetInitialized = false;
        this._yawFilterTau = 10.0; // Slow correction time constant (seconds)
        this._yawInitCount = 0;
        this._prevHeading = 180.0;
        this._angularVelocityH = 0.0; // Est. heading angular velocity in deg/s

        // Quaternions
        this._targetQuat = quatFromHeadingPitch(180, 10);
        this._currentQuat = quatFromHeadingPitch(180, 10);
        this._invCurrentQuat = quatInverse(this._currentQuat);
        this._initializedFirstQuat = false;
        this._prevTargetQuat = null;
        this._lastTargetQuatTime = 0;

        // Adaptive smoothing parameters (responsive tracking with calm stationary hold)
        this._smoothTauMin = 0.015; // 15ms during fast intentional motion
        this._smoothTauMax = 0.100; // 100ms when stationary (eliminates hand shake without sluggishness)
        this._deadbandDeg = 0.08;   // Angular threshold to eliminate static jitter
        this._lastUpdateTime = (typeof performance !== 'undefined') ? performance.now() : Date.now();

        // Derived Euler readouts (for HUD and UI)
        this.heading = 180.0;
        this.pitch = 10.0;
        this.roll = 0.0;
        this.deviceTilt = 80.0;
        this.compassHeading = 180.0;

        // Manual drag fallback (when sensors unavailable or desktop)
        this.manualHeading = 180.0;
        this.manualPitch = 10.0;

        // Generic Sensor API instance
        this._absoluteSensor = null;

        // Diagnostics ring buffer (records last 30s of telemetry for ?debug=1)
        this._diagLog = [];
        this._diagLogMax = 600; // ~10-20 seconds at 30-60Hz

        // Event handler bindings
        this._boundOrientationHandler = (e) => this.handleDeviceOrientation(e);
        this._boundOrientationAbsoluteHandler = (e) => this.handleDeviceOrientationAbsolute(e);
        this._boundScreenAngleHandler = () => this.updateScreenAngle();

        this.updateScreenAngle();
        if (typeof window !== 'undefined') {
            window.addEventListener('orientationchange', this._boundScreenAngleHandler);
            if (window.screen?.orientation) {
                window.screen.orientation.addEventListener('change', this._boundScreenAngleHandler);
            }
        }
        if (typeof document !== 'undefined' && typeof document.addEventListener === 'function') {
            document.addEventListener('visibilitychange', () => {
                if (document.hidden) {
                    this._yawInitCount = 0;
                } else {
                    const now = (typeof performance !== 'undefined') ? performance.now() : Date.now();
                    this._lastUpdateTime = now;
                    this._lastTargetQuatTime = now;
                    this._angularVelocityH = 0.0;
                }
            });
        }
    }

    setDeclination(declinationDeg) {
        if (typeof declinationDeg === 'number' && !isNaN(declinationDeg)) {
            this.declination = declinationDeg;
        }
    }

    updateScreenAngle() {
        if (typeof window === 'undefined') return;
        if (window.screen?.orientation?.angle !== undefined) {
            this._screenAngle = window.screen.orientation.angle;
        } else if (typeof window.orientation === 'number') {
            this._screenAngle = window.orientation;
        } else {
            this._screenAngle = 0;
        }
    }

    async requestPermission() {
        // iOS 13+ permission flow
        if (typeof DeviceOrientationEvent !== 'undefined' &&
            typeof DeviceOrientationEvent.requestPermission === 'function') {
            try {
                const response = await DeviceOrientationEvent.requestPermission();
                if (response === 'granted') {
                    this.attachListeners();
                    return true;
                }
                console.warn("DeviceOrientation permission not granted:", response);
                return false;
            } catch (err) {
                console.warn("DeviceOrientation permission error:", err);
                return false;
            }
        } else {
            // Android / Standard Browsers: attach deviceorientationabsolute and deviceorientation
            this.attachListeners();
            return true;
        }
    }

    async _tryInitGenericSensors() {
        return false;
    }

    _stopGenericSensor() {
        if (this._absoluteSensor) {
            try { this._absoluteSensor.stop(); } catch (_) {}
            this._absoluteSensor = null;
        }
    }

    handleOrientationSensorReading(sensorQuat) {
        this._onGenericSensorReading(sensorQuat);
    }

    _onGenericSensorReading(sensorQuat) {
        if (!sensorQuat || sensorQuat.length < 4) return;
        this._recordEventHz();

        // AbsoluteOrientationSensor gives [x, y, z, w] representing device screen frame to East-North-Up Earth frame
        // Coordinate conversion: Sensor screen frame has X right, Y up, Z front (out of screen).
        // Camera frame (OpenCV): X right, Y down, Z forward (out back).
        // Rotation: 180° around X axis = [1, 0, 0, 0].
        const qScreenDev = [sensorQuat[0], sensorQuat[1], sensorQuat[2], sensorQuat[3]];
        
        // Apply magnetic declination + user calibration offset around Earth Z
        // Note: Earth Z points Up in ENU, so clockwise heading change requires negative Z rotation
        const totalYawDeg = this.declination + this.calibrationOffset;
        let qTarget;
        if (Math.abs(totalYawDeg) > 0.01) {
            const qYaw = quatFromAxisAngle([0, 0, 1], - totalYawDeg * DEG2RAD);
            const qAligned = quatMultiply(qYaw, qScreenDev);
            qTarget = quatMultiply(qAligned, [1, 0, 0, 0]);
        } else {
            qTarget = quatMultiply(qScreenDev, [1, 0, 0, 0]);
        }

        this._targetQuat = quatNormalize(qTarget);
        this._updateAngularSpeed();
    }

    attachListeners() {
        if (this._listenersAttached || typeof window === 'undefined') return;
        this._listenersAttached = true;

        // Listen for deviceorientationabsolute (Standard on Android Chrome for absolute North)
        window.addEventListener('deviceorientationabsolute', this._boundOrientationAbsoluteHandler, true);
        // General deviceorientation (iOS or relative fallback)
        window.addEventListener('deviceorientation', this._boundOrientationHandler, true);
    }

    detachListeners() {
        if (!this._listenersAttached || typeof window === 'undefined') return;
        this._listenersAttached = false;
        this._stopGenericSensor();
        window.removeEventListener('deviceorientationabsolute', this._boundOrientationAbsoluteHandler, true);
        window.removeEventListener('deviceorientation', this._boundOrientationHandler, true);
    }

    _recordEventHz() {
        this._eventCount++;
        const now = (typeof performance !== 'undefined') ? performance.now() : Date.now();
        if (now - this._lastRateCheckTime >= 1000) {
            this._eventRateHz = Math.round((this._eventCount * 1000) / (now - this._lastRateCheckTime));
            this._eventCount = 0;
            this._lastRateCheckTime = now;
        }
    }

    /**
     * Handler for Android Chrome deviceorientationabsolute.
     * Takes precedence over relative deviceorientation to prevent frame-flipping.
     */
    handleDeviceOrientationAbsolute(e) {
        if (e.alpha === null || e.beta === null || e.gamma === null) return;
        this._recordEventHz();
        this.activeSource = 'dev-orient-absolute';
        this.gyroAvailable = true;
        this.compassAvailable = true;
        this.compassAccuracy = 10.0;

        // In W3C DeviceOrientation / deviceorientationabsolute:
        // e.alpha represents counter-clockwise rotation around +Z (0°=North, 90°=West, 180°=South, 270°=East).
        // quatFromW3CEuler natively expects counter-clockwise rotation around +Z.
        this._rawAlpha = (e.alpha % 360.0 + 360.0) % 360.0;
        this._rawBeta = e.beta;
        this._rawGamma = e.gamma;

        // In deviceorientationabsolute, alpha is referenced directly to magnetic North.
        // Yaw offset combines magnetic declination and user calibration offset.
        this._yawOffset = this.declination + this.calibrationOffset;
        this._yawOffsetInitialized = true;

        this._computeTargetQuat();
    }

    /**
     * Handler for deviceorientation (iOS or relative fallback).
     */
    handleDeviceOrientation(e) {
        // If an absolute source (Generic Sensor or deviceorientationabsolute) is active,
        // IGNORE relative events to prevent alternating reference frames and jitter!
        if (this.activeSource === 'generic-sensor' || this.activeSource === 'dev-orient-absolute') {
            return;
        }

        if (e.alpha === null && e.beta === null && e.gamma === null && e.webkitCompassHeading === undefined) {
            return;
        }
        this._recordEventHz();
        this.gyroAvailable = true;

        const now = (typeof performance !== 'undefined') ? performance.now() : Date.now();
        const dt = (this._lastEventTime > 0) ? Math.max(0.001, (now - this._lastEventTime) / 1000.0) : 0.016;
        this._lastEventTime = now;

        this._rawAlpha = (e.alpha !== null && !isNaN(e.alpha)) ? e.alpha : 0;
        this._rawBeta = (e.beta !== null && !isNaN(e.beta)) ? e.beta : 90;
        this._rawGamma = (e.gamma !== null && !isNaN(e.gamma)) ? e.gamma : 0;

        const isIOS = (e.webkitCompassHeading !== undefined && e.webkitCompassHeading !== null && !isNaN(e.webkitCompassHeading));

        if (isIOS) {
            this.activeSource = 'ios-compass';
            this.compassAvailable = true;
            this.compassAccuracy = (typeof e.webkitCompassAccuracy === 'number') ? e.webkitCompassAccuracy : 15.0;

            // Compute raw relative camera quaternion with zero yaw offset
            const qW3C = quatFromW3CEuler(this._rawAlpha, this._rawBeta, this._rawGamma);
            const qScreen = quatFromAxisAngle([0, 0, 1], -this._screenAngle * DEG2RAD);
            const qRawCam = quatMultiply(quatMultiply(qW3C, qScreen), [1, 0, 0, 0]);
            const relEuler = quatGetHeadingPitchRoll(qRawCam);
            // Seamless relative heading reference: matches webkitCompassHeading whether phone is held upright or flat
            const relRefHeading = relEuler.compassHeading;

            // Track angular velocity of camera rotation
            const dH = shortestAngleDeg(this.compassHeading, this._prevHeading);
            this._prevHeading = this.compassHeading;
            const instantSpeed = Math.abs(dH) / dt;
            this._angularVelocityH = this._angularVelocityH * 0.8 + instantSpeed * 0.2;

            // Measured true heading: webkitCompassHeading + screen rotation + user trim
            // Note: On iOS, WebKit's webkitCompassHeading is ALREADY True North when location is authorized.
            // Do NOT add this.declination here to prevent double-correcting magnetic declination!
            const measCompassHeading = (e.webkitCompassHeading + this._screenAngle + this.calibrationOffset + 3600.0) % 360.0;
            
            // True yaw offset is the angular difference between measured heading and relative reference heading
            const currentDelta = shortestAngleDeg(measCompassHeading, relRefHeading);

            if (!this._yawOffsetInitialized) {
                // Initial sample snaps to compass
                this._yawOffset = currentDelta;
                this._yawOffsetInitialized = true;
                this._yawInitTime = now;
            } else {
                // Strict Gating:
                // When phone is flat (deviceTilt < 35°), phone acts as a classic horizontal compass disc.
                // Magnetometer tilt compensation is in its optimal state, so ALWAYS allow calibration update!
                // When phone is upright, gate if user pitches high up into sky (>35°) or rolls heavily (>25°).
                const isFlat = (this.deviceTilt < 35.0);
                const pitchModerate = isFlat || (Math.abs(this.pitch) <= 35.0);
                const rollModerate = isFlat || (Math.abs(this.roll) <= 25.0);
                const motionStable = (this._angularVelocityH < 25.0);
                const accuracyGood = (this.compassAccuracy <= 30.0);

                if (pitchModerate && rollModerate && motionStable && accuracyGood) {
                    const diff = shortestAngleDeg(currentDelta, this._yawOffset);
                    const effectiveTau = (now - (this._yawInitTime || now) < 2000) ? 0.8 : this._yawFilterTau;
                    // Continuous damping: if difference is large (>25°), dampen heavily with smaller slew factor instead of dropping completely
                    const slewFactor = (Math.abs(diff) < 25.0) ? 1.0 : (25.0 / Math.abs(diff));
                    const alphaFilter = (1.0 - Math.exp(-dt / effectiveTau)) * slewFactor;
                    this._yawOffset = (this._yawOffset + diff * alphaFilter + 360.0) % 360.0;
                }
            }
        } else if (e.absolute) {
            this.activeSource = 'dev-orient-absolute';
            this.compassAvailable = true;
            this.compassAccuracy = 10.0;
            this._rawAlpha = (e.alpha % 360.0 + 360.0) % 360.0;
            this._rawBeta = e.beta;
            this._rawGamma = e.gamma;
            this._yawOffset = this.declination + this.calibrationOffset;
            this._yawOffsetInitialized = true;
        } else {
            this.activeSource = 'relative';
            if (!this._yawOffsetInitialized) {
                this._yawOffset = this.calibrationOffset;
                this._yawOffsetInitialized = true;
            }
        }

        this._computeTargetQuat();
    }

    _computeTargetQuat() {
        if (!this.gyroAvailable) {
            // Desktop manual pose
            this.activeSource = 'manual';
            this._targetQuat = quatFromHeadingPitch(this.manualHeading, this.manualPitch);
            this._updateAngularSpeed();
            return;
        }

        // A. Base W3C quaternion from raw sensor angles
        const qW3C = quatFromW3CEuler(this._rawAlpha, this._rawBeta, this._rawGamma);

        // B. Apply calibrated Yaw Offset around Earth Z (East-North-Up vertical axis)
        const qYaw = quatFromAxisAngle([0, 0, 1], - this._yawOffset * DEG2RAD);
        const qAligned = quatMultiply(qYaw, qW3C);

        // C. Apply Screen Orientation rotation around screen normal Z
        const qScreen = quatFromAxisAngle([0, 0, 1], -this._screenAngle * DEG2RAD);
        const qScreenDev = quatMultiply(qAligned, qScreen);

        // D. Transform from screen/device frame to camera frame (180° around X axis)
        const qCamToDev = [1, 0, 0, 0];
        this._targetQuat = quatNormalize(quatMultiply(qScreenDev, qCamToDev));
        this._updateAngularSpeed();
    }

    _updateAngularSpeed(timestamp) {
        const now = (typeof timestamp === 'number') ? timestamp : ((typeof performance !== 'undefined') ? performance.now() : Date.now());
        if (this._prevTargetQuat && this._lastTargetQuatTime > 0) {
            const dt = Math.max(0.001, (now - this._lastTargetQuatTime) / 1000.0);
            const dot = Math.abs(
                this._prevTargetQuat[0] * this._targetQuat[0] +
                this._prevTargetQuat[1] * this._targetQuat[1] +
                this._prevTargetQuat[2] * this._targetQuat[2] +
                this._prevTargetQuat[3] * this._targetQuat[3]
            );
            const angleDeg = 2.0 * Math.acos(Math.min(1.0, dot)) * 180.0 / Math.PI;
            const instantSpeed = angleDeg / dt;
            this._angularVelocityH = this._angularVelocityH * 0.7 + instantSpeed * 0.3;
        }
        this._prevTargetQuat = [...this._targetQuat];
        this._lastTargetQuatTime = now;
    }

    /**
     * Called once per frame in requestAnimationFrame to smoothly interpolate
     * the camera orientation quaternion using adaptive time-based SLERP.
     */
    update(currentTime) {
        const now = currentTime || ((typeof performance !== 'undefined') ? performance.now() : Date.now());
        const dt = Math.max(0.001, Math.min(0.1, (now - this._lastUpdateTime) / 1000.0));
        this._lastUpdateTime = now;

        if (!this._initializedFirstQuat) {
            this._currentQuat = [...this._targetQuat];
            this._initializedFirstQuat = true;
        } else {
            // Adaptive SLERP smoothing based on estimated angular velocity:
            // Slower filter (more smoothing) when stationary to eliminate hand tremble;
            // Faster filter (near-instant response) during intentional camera sweeps.
            const speedT = Math.min(1.0, Math.max(0.0, (this._angularVelocityH - 3.0) / 25.0));
            const dynamicTau = this._smoothTauMax + (this._smoothTauMin - this._smoothTauMax) * speedT;
            const slerpT = 1.0 - Math.exp(-dt / dynamicTau);

            this._currentQuat = quatSlerp(this._currentQuat, this._targetQuat, slerpT);
        }

        this._invCurrentQuat = quatInverse(this._currentQuat);

        // Update derived Euler angles for HUD and UI
        const euler = quatGetHeadingPitchRoll(this._currentQuat);
        
        // Static deadband filter: ignore tiny sub-0.1° noise if camera is held still
        if (Math.abs(shortestAngleDeg(euler.heading, this.heading)) > this._deadbandDeg || this._angularVelocityH > 1.5) {
            this.heading = euler.heading;
        }
        if (Math.abs(euler.pitch - this.pitch) > this._deadbandDeg || this._angularVelocityH > 1.5) {
            this.pitch = euler.pitch;
        }
        if (Math.abs(euler.roll - this.roll) > this._deadbandDeg || this._angularVelocityH > 1.5) {
            this.roll = euler.roll;
        }

        this.deviceTilt = euler.deviceTilt;
        this.compassHeading = euler.compassHeading;

        // Record diagnostic sample for ?debug=1
        if (this._diagLog.length >= this._diagLogMax) {
            this._diagLog.shift();
        }
        this._diagLog.push({
            t: Math.round(now),
            src: this.activeSource,
            h: parseFloat(this.heading.toFixed(1)),
            p: parseFloat(this.pitch.toFixed(1)),
            r: parseFloat(this.roll.toFixed(1)),
            tilt: parseFloat(this.deviceTilt.toFixed(1)),
            ch: parseFloat(this.compassHeading.toFixed(1)),
            yawOff: parseFloat(this._yawOffset.toFixed(1)),
            acc: this.compassAccuracy
        });
    }

    /**
     * Nudge yaw offset manually (e.g. from user drag or calibration slider).
     */
    nudgeYaw(deltaHeadingDeg) {
        if (typeof deltaHeadingDeg !== 'number' || isNaN(deltaHeadingDeg)) return;
        if (this.gyroAvailable) {
            this.calibrationOffset = (this.calibrationOffset + deltaHeadingDeg + 3600.0) % 360.0;
            if (this.activeSource === 'ios-compass') {
                this._yawOffset = (this._yawOffset + deltaHeadingDeg + 3600.0) % 360.0;
            } else {
                this._yawOffset = this.declination + this.calibrationOffset;
            }
            this._computeTargetQuat();
        } else {
            this.manualHeading = (this.manualHeading + deltaHeadingDeg + 360.0) % 360.0;
            this._computeTargetQuat();
        }
    }

    /**
     * Explicitly set manual calibration trim offset (in degrees).
     */
    setCalibrationOffset(offsetDeg) {
        if (typeof offsetDeg !== 'number' || isNaN(offsetDeg)) return;
        const clamped = ((offsetDeg % 360.0) + 360.0) % 360.0;
        const diff = shortestAngleDeg(clamped, this.calibrationOffset);
        this.calibrationOffset = clamped;
        if (this.activeSource === 'ios-compass') {
            this._yawOffset = ((this._yawOffset + diff + 3600.0) % 360.0);
        } else {
            this._yawOffset = this.declination + this.calibrationOffset;
        }
        this._computeTargetQuat();
    }

    /**
     * Resets manual calibration trim offset to 0°.
     */
    resetCalibration() {
        this.setCalibrationOffset(0.0);
    }

    /**
     * One-tap manual alignment: aligns camera heading to a known celestial azimuth (e.g. Sun or Moon).
     */
    alignToAzimuth(targetAzimuthDeg) {
        if (typeof targetAzimuthDeg !== 'number' || isNaN(targetAzimuthDeg)) return;
        const diff = shortestAngleDeg(targetAzimuthDeg, this.heading);
        this.nudgeYaw(diff);
    }

    /**
     * Returns categorized compass accuracy status and metadata.
     */
    getCompassAccuracyInfo() {
        if (!this.compassAvailable) {
            return { level: 'unreliable', label: 'Uncalibrated / Unavailable', color: '#ef4444' };
        }
        if (this.compassAccuracy === null) {
            return { level: 'unknown', label: 'Unknown Accuracy', color: '#94a3b8' };
        }
        if (this.compassAccuracy <= 15) {
            return { level: 'high', label: 'High Accuracy (Calibrated)', color: '#10b981' };
        }
        if (this.compassAccuracy <= 25) {
            return { level: 'medium', label: 'Medium Accuracy', color: '#f59e0b' };
        }
        if (this.compassAccuracy <= 35) {
            return { level: 'low', label: 'Low Accuracy (Needs calibration)', color: '#fb923c' };
        }
        return { level: 'unreliable', label: 'Unreliable (Wave phone in figure-8)', color: '#ef4444' };
    }

    setManualPose(headingDeg, pitchDeg) {
        this.manualHeading = (headingDeg + 360.0) % 360.0;
        this.manualPitch = Math.max(-85.0, Math.min(85.0, pitchDeg));
        this._computeTargetQuat();
    }

    getQuaternion() {
        return this._currentQuat;
    }

    getInverseQuaternion() {
        return this._invCurrentQuat;
    }

    getDiagnostics() {
        return {
            source: this.activeSource,
            hz: this._eventRateHz,
            heading: this.heading,
            pitch: this.pitch,
            roll: this.roll,
            deviceTilt: this.deviceTilt,
            compassHeading: this.compassHeading,
            yawOffset: this._yawOffset,
            declination: this.declination,
            calibOffset: this.calibrationOffset,
            compassAccuracy: this.compassAccuracy,
            angularSpeed: this._angularVelocityH,
            rawAlpha: this._rawAlpha,
            rawBeta: this._rawBeta,
            rawGamma: this._rawGamma
        };
    }

    exportDiagLogCSV() {
        if (!this._diagLog.length) return "time,src,heading,pitch,roll,yawOffset,acc\n";
        const rows = ["time,src,heading,pitch,roll,yawOffset,acc"];
        for (const item of this._diagLog) {
            rows.push(`${item.t},${item.src},${item.h},${item.p},${item.r},${item.yawOff},${item.acc || ''}`);
        }
        return rows.join("\n");
    }

    reset() {
        this._yawOffsetInitialized = false;
        this._yawInitCount = 0;
        this._initializedFirstQuat = false;
        this._prevTargetQuat = null;
        this._lastTargetQuatTime = 0;
        this._angularVelocityH = 0.0;
        this._lastUpdateTime = (typeof performance !== 'undefined') ? performance.now() : Date.now();
    }
}
