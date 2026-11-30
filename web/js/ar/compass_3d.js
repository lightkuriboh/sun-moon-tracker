/**
 * Compass3D - 3D Celestial Compass Sphere Engine for Web PWA
 * Direct parity with Flutter Mobile App Compass3DView (mobile_app/lib/views/compass_3d_view.dart).
 * 
 * Renders an interactive 3D celestial sphere:
 * - When pitch = 0 (phone flat or 'Snap Flat' clicked): Top-down orthographic 2D compass view.
 * - When pitch > 0: Smoothly transitions into 3D perspective celestial sphere.
 * - Displays ground compass disc with N/E/S/W and tick marks, altitude circles, 
 *   3D Sun trajectory with hourly markers, 3D Moon trajectory with phase,
 *   direction needle, and live gyro/touch drag controls.
 */

// Precomputed static unit-sphere geometry (zero per-frame trig for horizon, parallels & ticks)
const DEG2RAD = Math.PI / 180.0;
const STATIC_HORIZON_XY = (() => {
    const out = [];
    for (let a = 0; a <= 360; a += 4) {
        const r = a * DEG2RAD;
        out.push(Math.sin(r), Math.cos(r));
    }
    return new Float64Array(out);
})();
const STATIC_ALT_PARALLELS = [30, 60].map(alt => {
    const altR = alt * DEG2RAD;
    const cosAlt = Math.cos(altR);
    const sinAlt = Math.sin(altR);
    const out = [];
    for (let a = 0; a <= 360; a += 6) {
        const r = a * DEG2RAD;
        out.push(cosAlt * Math.sin(r), cosAlt * Math.cos(r), sinAlt);
    }
    return new Float64Array(out);
});
const STATIC_TICKS = (() => {
    const out = [];
    for (let a = 0; a < 360; a += 15) {
        const r = a * DEG2RAD;
        out.push({
            a,
            ux: Math.sin(r),
            uy: Math.cos(r),
            isCardinal: (a % 90 === 0),
            isMajor: (a % 45 === 0)
        });
    }
    return out;
})();

export class Compass3D {
    constructor(canvasId = 'compass-3d-canvas', fusion = null) {
        this.canvas = (typeof canvasId === 'string')
            ? ((typeof document !== 'undefined') ? document.getElementById(canvasId) : null)
            : canvasId;
        this.ctx = this.canvas ? this.canvas.getContext('2d') : null;
        this.fusion = fusion;

        // View angles (degrees)
        this.heading = 0.0; // 0 = North, 90 = East
        this.pitch = 28.0;  // 0 = top-down flat, 90 = side profile
        this.roll = 0.0;

        // Cached per-frame rotation trig & pose dirty-tracking
        this._trigHeading = NaN;
        this._trigPitch = NaN;
        this._trigRoll = NaN;
        this._cosH = 1.0; this._sinH = 0.0;
        this._cosP = 1.0; this._sinP = 0.0;
        this._cosR = 1.0; this._sinR = 0.0;
        this._pitchFactor = 0.0;
        this._lastPoseDrawn = null;
        this._sphereGrad = null;
        this._discGrad = null;

        // Interaction state
        this.followSensors = true;
        this.isDragging = false;
        this._dragStartX = 0;
        this._dragStartY = 0;
        this._startHeading = 0;
        this._startPitch = 0;

        // Ephemeris Data
        this.sunPosition = null;
        this.moonPosition = null;
        this.sunTrajectory = [];
        this.moonTrajectory = [];
        this.moonPhase = null;

        // Visibility toggles
        this.showSun = true;
        this.showMoon = true;

        // Canvas dimensions
        this.width = 340;
        this.height = 340;

        if (this.canvas) {
            this.initEvents();
            this.resize();
        }
    }

    _ensureTrigCache() {
        if (this._trigHeading !== this.heading) {
            const hR = this.heading * DEG2RAD;
            this._cosH = Math.cos(hR);
            this._sinH = Math.sin(hR);
            this._trigHeading = this.heading;
        }
        if (this._trigPitch !== this.pitch) {
            const pR = this.pitch * DEG2RAD;
            this._cosP = Math.cos(pR);
            this._sinP = Math.sin(pR);
            this._pitchFactor = 0.15 * (this.pitch / 90.0);
            this._trigPitch = this.pitch;
        }
        if (this._trigRoll !== this.roll) {
            const rR = this.roll * DEG2RAD;
            this._cosR = Math.cos(rR);
            this._sinR = Math.sin(rR);
            this._trigRoll = this.roll;
        }
    }

    _rebuildGradients() {
        if (!this.ctx) return;
        const cx = this.width * 0.5;
        const cy = this.height * 0.5;
        const radius = Math.min(this.width, this.height) * 0.40;
        const sphereGrad = this.ctx.createRadialGradient(cx, cy, radius * 0.1, cx, cy, radius * 1.05);
        sphereGrad.addColorStop(0, 'rgba(15, 23, 42, 0.4)');
        sphereGrad.addColorStop(0.85, 'rgba(15, 23, 42, 0.8)');
        sphereGrad.addColorStop(1, 'rgba(30, 41, 59, 0.6)');
        this._sphereGrad = sphereGrad;

        const discGrad = this.ctx.createRadialGradient(cx, cy, 0, cx, cy, radius);
        discGrad.addColorStop(0, 'rgba(30, 41, 59, 0.5)');
        discGrad.addColorStop(1, 'rgba(15, 23, 42, 0.7)');
        this._discGrad = discGrad;
    }

    initEvents() {
        if (!this.canvas) return;

        // Pointer / touch drag interaction
        this.canvas.addEventListener('pointerdown', (e) => {
            if (this.fusion && typeof this.fusion.requestPermission === 'function') {
                this.fusion.requestPermission();
            }
            this.isDragging = true;
            this.followSensors = false;
            this._dragStartX = e.clientX;
            this._dragStartY = e.clientY;
            this._startHeading = this.heading;
            this._startPitch = this.pitch;
            this.canvas.setPointerCapture?.(e.pointerId);
            this.dispatchStateChange();
        });

        window.addEventListener('pointermove', (e) => {
            if (!this.isDragging) return;
            const dx = e.clientX - this._dragStartX;
            const dy = e.clientY - this._dragStartY;

            // Horizontal drag rotates heading (azimuth)
            let newH = (this._startHeading - dx * 0.5) % 360.0;
            if (newH < 0) newH += 360.0;
            this.heading = newH;

            // Vertical drag tilts pitch (0 = flat top-down, 85 = maximum side view)
            let newP = Math.max(0.0, Math.min(85.0, this._startPitch + dy * 0.4));
            this.pitch = newP;

            this.draw();
            this.dispatchStateChange();
        });

        const stopDrag = () => {
            if (this.isDragging) {
                this.isDragging = false;
                this.dispatchStateChange();
            }
        };

        this.canvas.addEventListener('pointerup', stopDrag);
        this.canvas.addEventListener('pointercancel', stopDrag);
        if (typeof window !== 'undefined') {
            window.addEventListener('pointerup', stopDrag);
            window.addEventListener('pointercancel', stopDrag);
        }
    }

    resize() {
        if (!this.canvas) return;
        const rect = this.canvas.getBoundingClientRect();
        const dpr = Math.min(2.0, (typeof window !== 'undefined' && window.devicePixelRatio) || 1);
        this.width = rect.width || 340;
        this.height = rect.height || 340;
        this.canvas.width = Math.round(this.width * dpr);
        this.canvas.height = Math.round(this.height * dpr);
        if (this.ctx) {
            this.ctx.setTransform(1, 0, 0, 1, 0, 0);
            this.ctx.scale(dpr, dpr);
            this._rebuildGradients();
        }
        this._lastPoseDrawn = null;
        this.draw();
    }

    setData({ sunPosition, moonPosition, sunTrajectory, moonTrajectory, moonPhase }) {
        if (sunPosition !== undefined) this.sunPosition = sunPosition;
        if (moonPosition !== undefined) this.moonPosition = moonPosition;
        if (sunTrajectory !== undefined) this.sunTrajectory = sunTrajectory || [];
        if (moonTrajectory !== undefined) this.moonTrajectory = moonTrajectory || [];
        if (moonPhase !== undefined) this.moonPhase = moonPhase;
        this._lastPoseDrawn = null;
        this.draw();
    }

    setPose(heading, tilt, roll) {
        if (this.followSensors && !this.isDragging) {
            const nextHeading = ((heading % 360.0) + 360.0) % 360.0;
            const nextPitch = (tilt !== undefined)
                ? Math.max(0.0, Math.min(85.0, Math.abs(tilt)))
                : this.pitch;
            let nextRoll = this.roll;
            if (roll !== undefined) {
                const rollAtten = (nextPitch < 5.0) ? 0.0 : ((nextPitch < 20.0) ? (nextPitch - 5.0) / 15.0 : 1.0);
                nextRoll = roll * rollAtten;
            }

            // Skip redundant canvas redraw when device is stationary (<0.05° change)
            if (this._lastPoseDrawn) {
                let dH = Math.abs(nextHeading - this._lastPoseDrawn.h);
                if (dH > 180.0) dH = 360.0 - dH;
                const dP = Math.abs(nextPitch - this._lastPoseDrawn.p);
                const dR = Math.abs(nextRoll - this._lastPoseDrawn.r);
                if (dH < 0.05 && dP < 0.05 && dR < 0.05) {
                    return;
                }
            }

            this.heading = nextHeading;
            this.pitch = nextPitch;
            this.roll = nextRoll;
            this.draw();
            this.dispatchStateChange();
        }
    }

    snapFlat() {
        this.followSensors = false;
        this.pitch = 0.0;
        this.roll = 0.0;
        this.draw();
        this.dispatchStateChange();
    }

    toggleSensorFollow() {
        this.followSensors = !this.followSensors;
        if (this.followSensors && this.fusion) {
            this.heading = (this.fusion.compassHeading !== undefined) ? this.fusion.compassHeading : this.fusion.heading;
            this.pitch = (this.fusion.deviceTilt !== undefined) ? Math.min(85.0, this.fusion.deviceTilt) : 28.0;
        }
        this.draw();
        this.dispatchStateChange();
    }

    dispatchStateChange() {
        if (this.onStateChange) {
            this.onStateChange({
                heading: this.heading,
                pitch: this.pitch,
                roll: this.roll,
                followSensors: this.followSensors,
                isFlat: this.pitch < 2.0
            });
        }
    }

    /**
     * Converts spherical horizontal coordinates (Azimuth, Altitude) to 3D world vector (East, North, Up)
     * and transforms into screen space using heading, pitch, and roll.
     * Direct mathematical parity with Flutter Compass3DPainter._projectToScreen.
     */
    projectToScreen(azDeg, altDeg, center, radius) {
        center = center || { x: this.width / 2, y: this.height / 2 };
        radius = radius !== undefined ? radius : Math.min(this.width, this.height) * 0.42;

        const azR = azDeg * Math.PI / 180.0;
        const altR = altDeg * Math.PI / 180.0;

        // World ENU coordinates
        const x0 = Math.cos(altR) * Math.sin(azR); // East
        const y0 = Math.cos(altR) * Math.cos(azR); // North
        const z0 = Math.sin(altR);                 // Up

        return this.transformVec(x0, y0, z0, center, radius);
    }

    transformVec(x0, y0, z0, center, radius) {
        if (Array.isArray(x0)) {
            const arr = x0;
            x0 = arr[0];
            y0 = arr[1];
            z0 = arr[2];
        }
        center = center || { x: this.width / 2, y: this.height / 2 };
        radius = radius !== undefined ? radius : Math.min(this.width, this.height) * 0.42;

        this._ensureTrigCache();

        // 1. Azimuth heading rotation around Z-axis (North aligns with heading)
        const x1 = x0 * this._cosH - y0 * this._sinH;
        const y1 = x0 * this._sinH + y0 * this._cosH;
        const z1 = z0;

        // 2. Pitch tilt around X-axis
        const x2 = x1;
        const y2 = y1 * this._cosP + z1 * this._sinP;
        const z2 = -y1 * this._sinP + z1 * this._cosP;

        // 3. Roll rotation around line of sight
        const x3 = x2 * this._cosR - y2 * this._sinR;
        const y3 = x2 * this._sinR + y2 * this._cosR;
        const z3 = z2;

        // Top-down / weak perspective mapping
        const pFactor = 1.0 / (1.0 + (1.0 - z3) * this._pitchFactor);
        const sx = center.x + x3 * radius * pFactor;
        const sy = center.y - y3 * radius * pFactor;
        const isBehind = z3 < -0.15;
        const visible = true;

        return { x: sx, y: sy, z: z3, isBehind: isBehind, visible: visible, 0: x3, 1: y3, 2: z3 };
    }

    draw() {
        if (!this.ctx) return;
        this._ensureTrigCache();
        this._lastPoseDrawn = { h: this.heading, p: this.pitch, r: this.roll };

        const ctx = this.ctx;
        const w = this.width;
        const h = this.height;
        const cx = w * 0.5;
        const cy = h * 0.5;
        const center = { x: cx, y: cy };
        const radius = Math.min(w, h) * 0.40;

        if (!this._sphereGrad || !this._discGrad) {
            this._rebuildGradients();
        }

        ctx.clearRect(0, 0, w, h);

        // 1. Outer Celestial Sphere Wireframe / Glow (cached radial gradient)
        ctx.save();
        ctx.fillStyle = this._sphereGrad;
        ctx.beginPath();
        ctx.arc(cx, cy, radius * 1.02, 0, 2 * Math.PI);
        ctx.fill();

        ctx.strokeStyle = 'rgba(255, 255, 255, 0.12)';
        ctx.lineWidth = 1.2;
        ctx.stroke();
        ctx.restore();

        // 2. Altitude Parallels (30° and 60° precomputed unit-sphere rings — zero trig)
        if (this.pitch > 3.0) {
            ctx.save();
            ctx.strokeStyle = 'rgba(255, 255, 255, 0.08)';
            ctx.setLineDash([3, 4]);
            ctx.lineWidth = 1.0;

            for (let rIdx = 0; rIdx < STATIC_ALT_PARALLELS.length; ++rIdx) {
                const ring = STATIC_ALT_PARALLELS[rIdx];
                ctx.beginPath();
                for (let i = 0; i < ring.length; i += 3) {
                    const pt = this.transformVec(ring[i], ring[i + 1], ring[i + 2], center, radius);
                    if (i === 0) ctx.moveTo(pt.x, pt.y);
                    else ctx.lineTo(pt.x, pt.y);
                }
                ctx.closePath();
                ctx.stroke();
            }
            ctx.restore();
        }

        // 3. Ground Horizon Disc (alt = 0°, precomputed unit ring — zero trig)
        ctx.save();
        ctx.beginPath();
        for (let i = 0; i < STATIC_HORIZON_XY.length; i += 2) {
            const pt = this.transformVec(STATIC_HORIZON_XY[i], STATIC_HORIZON_XY[i + 1], 0.0, center, radius);
            if (i === 0) ctx.moveTo(pt.x, pt.y);
            else ctx.lineTo(pt.x, pt.y);
        }
        ctx.closePath();

        ctx.fillStyle = this._discGrad;
        ctx.fill();

        ctx.strokeStyle = 'rgba(148, 163, 184, 0.4)';
        ctx.lineWidth = 1.5;
        ctx.stroke();
        ctx.restore();

        // 4. Compass Tick Marks & Cardinal Directions (precomputed unit ticks)
        ctx.save();
        ctx.font = 'bold 11px system-ui, -apple-system, sans-serif';
        ctx.textAlign = 'center';
        ctx.textBaseline = 'middle';

        for (let i = 0; i < STATIC_TICKS.length; ++i) {
            const tk = STATIC_TICKS[i];
            const pOuter = this.transformVec(tk.ux, tk.uy, 0.0, center, radius);
            const tickInnerR = tk.isCardinal ? 0.88 : (tk.isMajor ? 0.92 : 0.95);
            const pInner = this.transformVec(tk.ux, tk.uy, 0.0, center, radius * tickInnerR);

            ctx.strokeStyle = tk.isCardinal ? 'rgba(255, 255, 255, 0.7)' : 'rgba(255, 255, 255, 0.25)';
            ctx.lineWidth = tk.isCardinal ? 2.0 : 1.0;
            ctx.beginPath();
            ctx.moveTo(pOuter.x, pOuter.y);
            ctx.lineTo(pInner.x, pInner.y);
            ctx.stroke();

            if (tk.isCardinal) {
                const pLabel = this.transformVec(tk.ux, tk.uy, 0.0, center, radius * 0.78);
                let text = 'N';
                let col = '#f43f5e';
                if (tk.a === 90) { text = 'E'; col = '#ffffff'; }
                else if (tk.a === 180) { text = 'S'; col = '#ffb703'; }
                else if (tk.a === 270) { text = 'W'; col = '#ffffff'; }

                ctx.fillStyle = col;
                ctx.fillText(text, pLabel.x, pLabel.y);
            }
        }
        ctx.restore();

        // 5. Sun Trajectory Arc (3D path in celestial dome)
        if (this.showSun && this.sunTrajectory.length > 1) {
            this._drawTrajectoryArc(this.sunTrajectory, center, radius, '#ffb703', 'rgba(251, 133, 0, 0.35)', true);
        }

        // 6. Moon Trajectory Arc (3D path in celestial dome)
        if (this.showMoon && this.moonTrajectory.length > 1) {
            this._drawTrajectoryArc(this.moonTrajectory, center, radius, '#38bdf8', 'rgba(56, 189, 248, 0.35)', false);
        }

        // 7. Current Sun Marker
        if (this.showSun && this.sunPosition) {
            this._drawCelestialBody(this.sunPosition.azimuth, this.sunPosition.altitude, center, radius, 'sun');
        }

        // 8. Current Moon Marker
        if (this.showMoon && this.moonPosition) {
            this._drawCelestialBody(this.moonPosition.azimuth, this.moonPosition.altitude, center, radius, 'moon');
        }

        // 9. Center Zenith Marker (when pitch > 5°)
        if (this.pitch > 5.0) {
            const pZenith = this.projectToScreen(0, 90, center, radius);
            ctx.save();
            ctx.fillStyle = 'rgba(255, 255, 255, 0.4)';
            ctx.beginPath();
            ctx.arc(pZenith.x, pZenith.y, 2.5, 0, 2 * Math.PI);
            ctx.fill();
            ctx.font = '9px system-ui';
            ctx.fillStyle = 'rgba(255, 255, 255, 0.5)';
            ctx.fillText('Zenith', pZenith.x, pZenith.y - 7);
            ctx.restore();
        }

        // 10. Center Pointer Needle / Heading reference line
        ctx.save();
        const pHeading = this.projectToScreen(0, 0, center, radius * 0.95);
        ctx.strokeStyle = '#f43f5e';
        ctx.lineWidth = 1.8;
        ctx.beginPath();
        ctx.moveTo(cx, cy);
        ctx.lineTo(pHeading.x, pHeading.y);
        ctx.stroke();

        ctx.fillStyle = '#f43f5e';
        ctx.beginPath();
        ctx.arc(cx, cy, 3, 0, 2 * Math.PI);
        ctx.fill();
        ctx.restore();
    }

    _drawTrajectoryArc(points, center, radius, strokeCol, glowCol, isSun) {
        const ctx = this.ctx;
        ctx.save();

        // Separate above horizon and below horizon
        ctx.lineWidth = 2.2;
        ctx.strokeStyle = strokeCol;
        ctx.beginPath();

        let started = false;
        points.forEach((pt, i) => {
            const p = this.projectToScreen(pt.azimuth, pt.altitude, center, radius);
            if (!started) {
                ctx.moveTo(p.x, p.y);
                started = true;
            } else {
                ctx.lineTo(p.x, p.y);
            }
        });
        ctx.stroke();

        // Hourly Tick Markers
        points.forEach(pt => {
            if (pt.hour % 2 === 0 && pt.minute === 0) {
                const p = this.projectToScreen(pt.azimuth, pt.altitude, center, radius);
                ctx.fillStyle = pt.isAboveHorizon ? strokeCol : 'rgba(148, 163, 184, 0.5)';
                ctx.beginPath();
                ctx.arc(p.x, p.y, pt.isAboveHorizon ? 2.5 : 1.8, 0, 2 * Math.PI);
                ctx.fill();

                if (pt.isAboveHorizon && this.pitch > 8) {
                    ctx.font = '8px system-ui';
                    ctx.fillStyle = 'rgba(255, 255, 255, 0.6)';
                    ctx.fillText(`${pt.hour}h`, p.x, p.y - 6);
                }
            }
        });

        ctx.restore();
    }

    _drawCelestialBody(az, alt, center, radius, type) {
        const ctx = this.ctx;
        const pt = this.projectToScreen(az, alt, center, radius);
        const ptGround = this.projectToScreen(az, 0, center, radius);
        const isAbove = alt >= 0;

        ctx.save();

        // Altitude projection line down to ground disc
        ctx.strokeStyle = isAbove ? 'rgba(255, 255, 255, 0.35)' : 'rgba(255, 255, 255, 0.15)';
        ctx.setLineDash([2, 3]);
        ctx.lineWidth = 1.0;
        ctx.beginPath();
        ctx.moveTo(pt.x, pt.y);
        ctx.lineTo(ptGround.x, ptGround.y);
        ctx.stroke();

        // Footprint circle on ground plane
        ctx.fillStyle = isAbove ? (type === 'sun' ? 'rgba(251, 133, 0, 0.4)' : 'rgba(56, 189, 248, 0.4)') : 'rgba(255,255,255,0.1)';
        ctx.beginPath();
        ctx.arc(ptGround.x, ptGround.y, 2.5, 0, 2 * Math.PI);
        ctx.fill();

        if (type === 'sun') {
            // Sun Body with glow
            const radGrad = ctx.createRadialGradient(pt.x, pt.y, 2, pt.x, pt.y, 14);
            radGrad.addColorStop(0, '#ffffff');
            radGrad.addColorStop(0.3, '#ffb703');
            radGrad.addColorStop(1, 'rgba(251, 133, 0, 0)');
            ctx.fillStyle = radGrad;
            ctx.beginPath();
            ctx.arc(pt.x, pt.y, 14, 0, 2 * Math.PI);
            ctx.fill();

            ctx.fillStyle = '#ffb703';
            ctx.beginPath();
            ctx.arc(pt.x, pt.y, 6, 0, 2 * Math.PI);
            ctx.fill();

            ctx.fillStyle = '#ffffff';
            ctx.beginPath();
            ctx.arc(pt.x, pt.y, 2.5, 0, 2 * Math.PI);
            ctx.fill();
        } else {
            // Moon Body
            const radGrad = ctx.createRadialGradient(pt.x, pt.y, 2, pt.x, pt.y, 12);
            radGrad.addColorStop(0, '#ffffff');
            radGrad.addColorStop(0.4, '#38bdf8');
            radGrad.addColorStop(1, 'rgba(56, 189, 248, 0)');
            ctx.fillStyle = radGrad;
            ctx.beginPath();
            ctx.arc(pt.x, pt.y, 12, 0, 2 * Math.PI);
            ctx.fill();

            ctx.fillStyle = '#e2e8f0';
            ctx.beginPath();
            ctx.arc(pt.x, pt.y, 5, 0, 2 * Math.PI);
            ctx.fill();
        }

        ctx.restore();
    }
}
