/**
 * ARView - Augmented Reality Camera & Celestial Sky Projection Engine
 * Projects Sun and Moon trajectories onto live video stream or 360° virtual dome
 * with quaternion sensor fusion, true 3D pinhole camera projection, and SLERP smoothing.
 */

import { OrientationFusion } from './orientation_fusion.js';
import { quatRotate, enuVectorFromAzAlt, shortestAngleDeg } from './quat.js';
import { SkySphere } from './sky_sphere.js';

export class ARView {
    constructor(canvasId, videoId) {
        this.canvas = (typeof document !== 'undefined' && canvasId) ? document.getElementById(canvasId) : null;
        this.ctx = this.canvas ? this.canvas.getContext('2d') : null;
        this.video = (typeof document !== 'undefined' && videoId) ? document.getElementById(videoId) : null;

        // State
        this.cameraActive = false;
        this.stream = null;
        this.facingMode = 'environment'; // Back camera
        this.currentZoom = 1.0;
        this._cameraZoomMin = 0.75;
        this._cameraZoomMax = 4.0;
        this._cameraTrack = null;
        this._skyGrad = null;
        this._activePointers = new Map();
        this._pinchStartDist = 0;
        this._pinchStartZoom = 1.0;

        // Sensor Fusion Engine & Cached Static Sky Sphere
        this.fusion = new OrientationFusion();
        this.skySphere = new SkySphere();
        this._cachedSunTrajRef = null;
        this._cachedMoonTrajRef = null;

        // Base Camera Field of View (natural standard 1x lens ~60° long edge matching human-eye perspective)
        this.fovH = 60.0;
        let savedFov = 60.0;
        if (typeof localStorage !== 'undefined') {
            const stored = parseFloat(localStorage.getItem('ar_fov_long'));
            // Migrate legacy 80° (forced ultra-wide) and 66° defaults to natural 60°; preserve custom calibrations
            if (!isNaN(stored) && stored >= 40 && stored <= 90) {
                savedFov = (stored === 80.0 || stored === 66.0) ? 60.0 : stored;
            }
        }
        this.fovLong = savedFov;

        // Manual drag fallback (when gyro or camera is inactive/desktop)
        this.isDragging = false;
        this.lastPointerX = 0;
        this.lastPointerY = 0;

        // Overlays visibility
        this.showSunPath = true;
        this.showMoonPath = true;
        this.showGrid = true;
        this.showTimeLabels = true;
        this.showDebug = (typeof window !== 'undefined' && window.location?.search?.includes('debug=1'));

        // Ephemeris data to render
        this.sunPosition = null;
        this.moonPosition = null;
        this.moonPhase = null;
        this.sunTrajectory = [];
        this.moonTrajectory = [];
        this.currentTimeStr = "--:--";

        this.initEvents();
        this.resize();

        if (typeof window !== 'undefined') {
            window.addEventListener('resize', () => this.resize());
            if (window.visualViewport) {
                window.visualViewport.addEventListener('resize', () => this.resize());
            }
        }
        if (typeof ResizeObserver !== 'undefined' && this.canvas?.parentElement) {
            this.resizeObserver = new ResizeObserver(() => this.resize());
            this.resizeObserver.observe(this.canvas.parentElement);
        }
    }

    setDeclination(declinationDeg) {
        this.fusion.setDeclination(declinationDeg);
    }

    setFov(fovDeg) {
        if (typeof fovDeg === 'number' && fovDeg >= 40 && fovDeg <= 90) {
            this.fovLong = fovDeg;
            this.fovH = fovDeg;
            if (typeof localStorage !== 'undefined') {
                localStorage.setItem('ar_fov_long', fovDeg.toString());
            }
        }
    }

    exportDiagnosticsCSV() {
        return this.fusion.exportDiagLogCSV();
    }

    // Dynamic Getters/Setters for compatibility with UI callers
    get heading() { return this.fusion.heading; }
    set heading(val) { this.fusion.manualHeading = val; }

    get pitch() { return this.fusion.pitch; }
    set pitch(val) { this.fusion.manualPitch = val; }

    get roll() { return this.fusion.roll; }
    get deviceTilt() { return this.fusion.deviceTilt; }
    get compassHeading() { return this.fusion.compassHeading; }

    get gyroAvailable() { return this.fusion.gyroAvailable; }
    get compassUnavailable() { return !this.fusion.compassAvailable; }

    get calibrationOffset() { return this.fusion.calibrationOffset; }
    set calibrationOffset(val) { this.fusion.setCalibrationOffset(val); }

    alignToAzimuth(targetAzimuthDeg) {
        this.fusion.alignToAzimuth(targetAzimuthDeg);
    }

    nudgeCalibration(deltaDeg) {
        this.fusion.nudgeYaw(deltaDeg);
    }

    resetCalibration() {
        this.fusion.resetCalibration();
    }

    getCompassAccuracyInfo() {
        return this.fusion.getCompassAccuracyInfo();
    }

    get showSun() { return this.showSunPath; }
    set showSun(val) { this.showSunPath = val; }
    get showMoon() { return this.showMoonPath; }
    set showMoon(val) { this.showMoonPath = val; }

    initEvents() {
        if (!this.canvas) return;
        // Drag to rotate sky (Desktop / fallback / manual nudge)
        this.canvas.addEventListener('pointerdown', (e) => {
            if (this.showDebug) {
                const rect = this.canvas.getBoundingClientRect();
                const clickX = e.clientX - rect.left;
                const clickY = e.clientY - rect.top;
                if (clickX >= 10 && clickX <= 280 && clickY >= 60 && clickY <= 195) {
                    const csv = this.exportDiagnosticsCSV();
                    if (navigator.clipboard && navigator.clipboard.writeText) {
                        navigator.clipboard.writeText(csv).then(() => {
                            alert("📋 AR Diagnostics CSV copied to clipboard!");
                        }).catch(() => {
                            console.log("AR Diagnostics Log:\n", csv);
                            alert("AR Diagnostics printed to browser console!");
                        });
                    } else {
                        console.log("AR Diagnostics Log:\n", csv);
                        alert("AR Diagnostics printed to browser console!");
                    }
                    return;
                }
            }
            this._activePointers.set(e.pointerId ?? 0, { x: e.clientX, y: e.clientY });
            if (this._activePointers.size === 2) {
                const pts = [...this._activePointers.values()];
                this._pinchStartDist = Math.hypot(pts[1].x - pts[0].x, pts[1].y - pts[0].y);
                this._pinchStartZoom = this.currentZoom || 1.0;
                this.isDragging = false;
                return;
            }
            this.isDragging = true;
            this.lastPointerX = e.clientX;
            this.lastPointerY = e.clientY;
        });

        window.addEventListener('pointermove', (e) => {
            if (this._activePointers.has(e.pointerId ?? 0)) {
                this._activePointers.set(e.pointerId ?? 0, { x: e.clientX, y: e.clientY });
            }
            if (this._activePointers.size === 2 && this._pinchStartDist > 10) {
                const pts = [...this._activePointers.values()];
                const dist = Math.hypot(pts[1].x - pts[0].x, pts[1].y - pts[0].y);
                this.setZoom(this._pinchStartZoom * (dist / this._pinchStartDist));
                return;
            }
            if (!this.isDragging) return;
            const dx = e.clientX - this.lastPointerX;
            const dy = e.clientY - this.lastPointerY;
            this.lastPointerX = e.clientX;
            this.lastPointerY = e.clientY;

            const f_px = this.getFocalLengthPixels();
            // Convert pixel displacement to angular rotation (automatically scaled by zoom via f_px)
            const dHeading = Math.atan2(dx, f_px) * (180.0 / Math.PI);
            const dPitch = Math.atan2(dy, f_px) * (180.0 / Math.PI);

            if (this.fusion.gyroAvailable) {
                // In gyro mode, dragging nudges yaw offset
                this.fusion.nudgeYaw(dHeading);
            } else {
                // In desktop mode, rotate heading and pitch directly
                const newH = (this.fusion.manualHeading - dHeading + 360.0) % 360.0;
                const newP = Math.max(-85.0, Math.min(85.0, this.fusion.manualPitch + dPitch));
                this.fusion.setManualPose(newH, newP);
            }
        });

        const clearPointer = (e) => {
            this._activePointers.delete(e?.pointerId ?? 0);
            if (this._activePointers.size < 2) {
                this._pinchStartDist = 0;
            }
            if (this._activePointers.size === 0) {
                this.isDragging = false;
            }
        };

        window.addEventListener('pointerup', clearPointer);
        window.addEventListener('pointercancel', clearPointer);

        // Desktop mouse-wheel zoom coupled to optical focal length
        this.canvas.addEventListener('wheel', (e) => {
            if (typeof e.preventDefault === 'function') e.preventDefault();
            const factor = e.deltaY < 0 ? 1.1 : 0.91;
            this.setZoom((this.currentZoom || 1.0) * factor);
        }, { passive: false });
    }

    setZoom(zoom) {
        if (typeof zoom !== 'number' || isNaN(zoom)) return;
        const minZ = this.cameraActive ? this._cameraZoomMin : 0.75;
        const maxZ = this.cameraActive ? this._cameraZoomMax : 4.0;
        const clamped = Math.max(minZ, Math.min(maxZ, zoom));
        if (Math.abs(clamped - this.currentZoom) < 0.005) return;
        this.currentZoom = clamped;
        if (this.cameraActive && this._cameraTrack && typeof this._cameraTrack.applyConstraints === 'function') {
            this._cameraTrack.applyConstraints({ advanced: [{ zoom: clamped }] }).catch(() => {});
        }
    }

    resize() {
        if (!this.canvas) return;
        const dpr = Math.min(2.0, (typeof window !== 'undefined' && window.devicePixelRatio) || 1);
        const rect = this.canvas.getBoundingClientRect();
        this.width = rect.width || (typeof window !== 'undefined' ? window.innerWidth : 800);
        this.height = rect.height || (typeof window !== 'undefined' ? window.innerHeight : 600);
        this.canvas.width = Math.round(this.width * dpr);
        this.canvas.height = Math.round(this.height * dpr);
        if (this.ctx) {
            this.ctx.setTransform(1, 0, 0, 1, 0, 0);
            this.ctx.scale(dpr, dpr);
            if (typeof this.ctx.createLinearGradient === 'function') {
                const grad = this.ctx.createLinearGradient(0, 0, 0, this.height);
                grad.addColorStop(0, '#040711');
                grad.addColorStop(0.45, '#0a1428');
                grad.addColorStop(0.55, '#122344');
                grad.addColorStop(1, '#050b14');
                this._skyGrad = grad;
            } else {
                this._skyGrad = null;
            }
        }
    }

    async startCamera() {
        if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
            throw new Error("Camera API not supported on this browser.");
        }

        if (this.stream) {
            this.stopCamera();
        }

        try {
            // Standard 1x back camera matching human-eye perspective (avoid distorted 0.5x ultra-wide)
            const videoConstraints = {
                facingMode: { ideal: this.facingMode },
                width: { ideal: 1280, max: 1920 },
                height: { ideal: 720, max: 1080 }
            };

            this.stream = await navigator.mediaDevices.getUserMedia({
                video: videoConstraints,
                audio: false
            });
            this.video.srcObject = this.stream;
            await this.video.play();
            this.cameraActive = true;
            this.currentZoom = 1.0;

            // Default hardware zoom to natural 1.0x clamped to supported sensor range
            try {
                const track = this.stream.getVideoTracks ? this.stream.getVideoTracks()[0] : null;
                this._cameraTrack = track;
                if (track && track.getCapabilities) {
                    const caps = track.getCapabilities();
                    if (caps && caps.zoom) {
                        const minZ = caps.zoom.min !== undefined ? caps.zoom.min : 1.0;
                        const maxZ = caps.zoom.max !== undefined ? caps.zoom.max : 1.0;
                        this._cameraZoomMin = minZ;
                        this._cameraZoomMax = maxZ;
                        const targetZoom = Math.min(maxZ, Math.max(minZ, 1.0));
                        await track.applyConstraints({
                            advanced: [{ zoom: targetZoom }]
                        });
                        this.currentZoom = targetZoom;
                    }
                }
            } catch (_) {}

            return true;
        } catch (err) {
            console.warn("Camera start failed:", err);
            this.cameraActive = false;
            this._cameraTrack = null;
            this.currentZoom = 1.0;
            throw err;
        }
    }

    stopCamera() {
        if (this.stream) {
            this.stream.getTracks().forEach(t => t.stop());
            this.stream = null;
        }
        if (this.video) {
            this.video.srcObject = null;
        }
        this.cameraActive = false;
        this._cameraTrack = null;
        this.currentZoom = 1.0;
    }

    async requestDeviceOrientation() {
        return await this.fusion.requestPermission();
    }

    /**
     * Computes the optical focal length in canvas pixels.
     * When camera is active, accurately matches the camera's physical sensor
     * aspect ratio, center-crop scale, and zoom multiplier to eliminate drifting.
     */
    getFocalLengthPixels() {
        const vw = this.video?.videoWidth;
        const vh = this.video?.videoHeight;
        const zoom = this.currentZoom || 1.0;

        if (this.cameraActive && vw && vh) {
            // Standard smartphone main lens FOV along the long sensor edge
            const fovMajorRad = (this.fovLong * Math.PI) / 180.0;
            const videoLong = Math.max(vw, vh);
            const f_video = (videoLong * 0.5) / Math.tan(fovMajorRad * 0.5);

            // Scale factor applied during cover-crop onto canvas + active zoom
            const scale = Math.max(this.width / vw, this.height / vh);
            return f_video * scale * zoom;
        }

        // Virtual 360° dome fallback (also scales smoothly with wheel/pinch zoom)
        const fovRad = (this.fovH * Math.PI) / 180.0;
        return ((this.width * 0.5) / Math.tan(fovRad * 0.5)) * zoom;
    }

    /**
     * Project spherical celestial coordinates (Azimuth, Altitude) to Screen (X, Y).
     * Uses true 3D pinhole camera perspective with quaternion rotation.
     *
     * @param {number} azimuth  - Compass azimuth degrees (0=N, 90=E, 180=S, 270=W)
     * @param {number} altitude - Altitude above horizon degrees (-90 to +90)
     * @returns {{ visible: boolean, x: number, y: number, z: number }}
     */
    projectToScreen(azimuth, altitude) {
        // 1. Convert celestial coordinates to 3D unit vector in ENU coordinates
        const vENU = enuVectorFromAzAlt(azimuth, altitude);

        // 2. Rotate into Camera coordinate frame using the inverse camera quaternion
        const invQ = this.fusion.getInverseQuaternion();
        const vCam = quatRotate(invQ, vENU);

        // 3. Camera coordinates (OpenCV pinhole convention):
        // X points right, Y points down, Z points forward (optical axis).
        // A point is visible only if it is in front of the camera plane (Z > 0.02)
        if (vCam[2] <= 0.02) {
            return { visible: false, x: 0, y: 0, z: vCam[2] };
        }

        const f_px = this.getFocalLengthPixels();
        const cx = this.width * 0.5;
        const cy = this.height * 0.5;

        const screenX = cx + f_px * (vCam[0] / vCam[2]);
        const screenY = cy + f_px * (vCam[1] / vCam[2]);

        // Boundary margin for smooth line transitions and pill labels
        const margin = 160;
        const visible = (
            screenX >= -margin && screenX <= this.width + margin &&
            screenY >= -margin && screenY <= this.height + margin
        );

        return { visible, x: screenX, y: screenY, z: vCam[2] };
    }

    drawVideoFrame() {
        const vw = this.video.videoWidth;
        const vh = this.video.videoHeight;
        if (!vw || !vh) {
            this.drawSimulatedSky();
            return;
        }

        // Center-crop "cover" to fill the canvas without aspect ratio distortion
        const videoAspect = vw / vh;
        const canvasAspect = this.width / this.height;
        let sx = 0, sy = 0, sw = vw, sh = vh;

        if (videoAspect > canvasAspect) {
            sw = vh * canvasAspect;
            sx = (vw - sw) * 0.5;
        } else {
            sh = vw / canvasAspect;
            sy = (vh - sh) * 0.5;
        }

        this.ctx.drawImage(this.video, sx, sy, sw, sh, 0, 0, this.width, this.height);
    }

    /**
     * Syncs SkySphere cached ENU trajectory splines when ephemeris data changes.
     */
    _syncSkySphereCache() {
        if (this._cachedSunTrajRef !== this.sunTrajectory ||
            this._cachedMoonTrajRef !== this.moonTrajectory) {
            this._cachedSunTrajRef = this.sunTrajectory;
            this._cachedMoonTrajRef = this.moonTrajectory;
            this.skySphere.updateTrajectories(this.sunTrajectory, this.moonTrajectory);
        }
    }

    /**
     * Rotates a cached ENU Vec3 ({x,y,z}) into camera space using invQ,
     * and strokes a 3D near-plane-clipped polyline with zero per-frame trig.
     */
    _traceClippedCurve(ctx, enuPoints, invQ, f_px, cx, cy) {
        const nearZ = 0.02;
        const maxJump = Math.max(this.width, this.height) * 1.4;
        let prevCam = null;
        let prevDrawn = false;
        let prevSx = 0;
        let prevSy = 0;

        for (let i = 0; i < enuPoints.length; ++i) {
            const p = enuPoints[i];
            const vCam = quatRotate(invQ, [p.x, p.y, p.z]);

            if (prevCam !== null) {
                const z1 = prevCam[2];
                const z2 = vCam[2];
                if (z1 >= nearZ || z2 >= nearZ) {
                    let c1 = prevCam;
                    let c2 = vCam;
                    if (z1 < nearZ) {
                        const t = (nearZ - z1) / (z2 - z1);
                        c1 = [prevCam[0] + t * (vCam[0] - prevCam[0]), prevCam[1] + t * (vCam[1] - prevCam[1]), nearZ];
                        prevDrawn = false;
                    } else if (z2 < nearZ) {
                        const t = (nearZ - z1) / (z2 - z1);
                        c2 = [prevCam[0] + t * (vCam[0] - prevCam[0]), prevCam[1] + t * (vCam[1] - prevCam[1]), nearZ];
                    }

                    const x1 = cx + f_px * (c1[0] / c1[2]);
                    const y1 = cy + f_px * (c1[1] / c1[2]);
                    const x2 = cx + f_px * (c2[0] / c2[2]);
                    const y2 = cy + f_px * (c2[1] / c2[2]);

                    const margin = 240;
                    const inBounds = !(
                        (x1 < -margin && x2 < -margin) ||
                        (x1 > this.width + margin && x2 > this.width + margin) ||
                        (y1 < -margin && y2 < -margin) ||
                        (y1 > this.height + margin && y2 > this.height + margin)
                    );

                    if (inBounds && Math.hypot(x2 - x1, y2 - y1) < maxJump) {
                        if (!prevDrawn || Math.hypot(x1 - prevSx, y1 - prevSy) > 2.0) {
                            ctx.moveTo(x1, y1);
                        }
                        ctx.lineTo(x2, y2);
                        prevDrawn = (z2 >= nearZ);
                        prevSx = x2;
                        prevSy = y2;
                    } else {
                        prevDrawn = false;
                    }
                } else {
                    prevDrawn = false;
                }
            }
            prevCam = vCam;
        }
    }

    render() {
        // Smoothly update orientation quaternion via SLERP
        this.fusion.update();
        this._syncSkySphereCache();

        const ctx = this.ctx;
        ctx.clearRect(0, 0, this.width, this.height);

        // 1. Background video stream or virtual sky dome
        if (this.cameraActive && this.video) {
            // Auto-unpause watchdog: iOS Safari can silently pause the video element when
            // user interactions (like alerts, prompts, modal dialogs, or switching apps) interrupt playback.
            if (this.video.paused) {
                this.video.play().catch(() => {});
            }
            if (this.video.readyState >= 2) {
                this.drawVideoFrame();
            } else {
                this.drawSimulatedSky();
            }
        } else {
            this.drawSimulatedSky();
        }

        // 2. Grid, Horizon, and Cardinal tape
        if (this.showGrid) {
            this.drawHorizonAndPitchLadder();
            this.drawCompassTape();
        }

        // 3. Trajectories (cached SkySphere ENU splines)
        if (this.showSunPath && this.skySphere.sunCurve.length > 0) {
            this.drawTrajectory(this.skySphere.sunCurve, this.skySphere.sunHourlyMarkers, '#ffb703', 'rgba(251, 133, 0, 0.4)', 'sun');
        }

        if (this.showMoonPath && this.skySphere.moonCurve.length > 0) {
            this.drawTrajectory(this.skySphere.moonCurve, this.skySphere.moonHourlyMarkers, '#38bdf8', 'rgba(129, 140, 248, 0.4)', 'moon');
        }

        // 4. Current Sun and Moon discs + off-screen directional pointers
        if (this.showSunPath && this.sunPosition) {
            this.drawSun(this.sunPosition);
            this.drawOffscreenPointer(this.sunPosition, '#ffb703', 'Sun', '☀️');
        }

        if (this.showMoonPath && this.moonPosition && this.moonPhase) {
            this.drawMoon(this.moonPosition, this.moonPhase);
            this.drawOffscreenPointer(this.moonPosition, '#38bdf8', 'Moon', '🌙');
        }

        // 5. Center optical reticle removed per user requirement (unobstructed sky viewport)

        // 6. Diagnostics HUD Overlay (when ?debug=1 or enabled)
        if (this.showDebug) {
            this.drawDebugOverlay();
        }
    }

    drawSimulatedSky() {
        const ctx = this.ctx;
        const horizonProj = this.projectToScreen(this.heading, 0);
        const horizonY = horizonProj.visible ? horizonProj.y : (this.height * 0.5);

        if (!this._skyGrad) {
            const grad = ctx.createLinearGradient(0, 0, 0, this.height);
            grad.addColorStop(0, '#040711');
            grad.addColorStop(0.45, '#0a1428');
            grad.addColorStop(0.55, '#122344');
            grad.addColorStop(1, '#050b14');
            this._skyGrad = grad;
        }
        ctx.fillStyle = this._skyGrad;
        ctx.fillRect(0, 0, this.width, this.height);

        // Ground shading below horizon
        if (horizonY < this.height) {
            const groundGrad = ctx.createLinearGradient(0, Math.max(0, horizonY), 0, this.height);
            groundGrad.addColorStop(0, 'rgba(15, 23, 42, 0.7)');
            groundGrad.addColorStop(1, 'rgba(5, 8, 16, 0.95)');
            ctx.fillStyle = groundGrad;
            ctx.fillRect(0, Math.max(0, horizonY), this.width, this.height - Math.max(0, horizonY));
        }
    }

    drawHorizonAndPitchLadder() {
        const ctx = this.ctx;
        ctx.save();

        const invQ = this.fusion.getInverseQuaternion();
        const f_px = this.getFocalLengthPixels();
        const cx = this.width * 0.5;
        const cy = this.height * 0.5;

        // 1. Static Horizon Ring (0°) from SkySphere cache (zero per-frame trig)
        ctx.beginPath();
        ctx.strokeStyle = 'rgba(56, 189, 248, 0.85)';
        ctx.lineWidth = 2;
        ctx.setLineDash([]);
        this._traceClippedCurve(ctx, this.skySphere.horizonRing, invQ, f_px, cx, cy);
        ctx.stroke();

        const labelAz = (this.heading - 30.0 + 3600.0) % 360.0;
        const hLabelPt = this.projectToScreen(labelAz, 0);
        if (hLabelPt.visible) {
            ctx.fillStyle = 'rgba(56, 189, 248, 0.95)';
            ctx.font = '600 11px system-ui, -apple-system, sans-serif';
            ctx.fillText('HORIZON 0°', Math.max(16, hLabelPt.x), hLabelPt.y - 6);
        }

        // 2. Altitude Parallels from SkySphere cache (solid thin lines eliminate dash crawl)
        ctx.strokeStyle = 'rgba(255, 255, 255, 0.16)';
        ctx.lineWidth = 1;
        for (const ring of this.skySphere.altitudeRings) {
            const p = ring.altitude;
            if (Math.abs(p - this.pitch) > 78) continue;

            ctx.beginPath();
            this._traceClippedCurve(ctx, ring.points, invQ, f_px, cx, cy);
            ctx.stroke();

            if (Math.abs(p) <= 60) {
                const labelPt = this.projectToScreen(labelAz, p);
                if (labelPt.visible) {
                    ctx.fillStyle = 'rgba(255, 255, 255, 0.45)';
                    ctx.font = '500 10px monospace';
                    ctx.fillText(`${p > 0 ? '+' : ''}${p}°`, Math.max(16, labelPt.x), labelPt.y - 4);
                }
            }
        }
        ctx.restore();
    }

    drawCompassTape() {
        const ctx = this.ctx;
        ctx.save();

        const tapeY = 32;
        const directions = [
            { label: 'N', az: 0, major: true, color: '#f43f5e' },
            { label: 'NE', az: 45, major: false },
            { label: 'E', az: 90, major: true, color: '#38bdf8' },
            { label: 'SE', az: 135, major: false },
            { label: 'S', az: 180, major: true, color: '#ffb703' },
            { label: 'SW', az: 225, major: false },
            { label: 'W', az: 270, major: true, color: '#38bdf8' },
            { label: 'NW', az: 315, major: false },
        ];

        const f_px = this.getFocalLengthPixels();
        const cx = this.width * 0.5;

        // Draw ticks every 10 degrees along top compass tape
        for (let az = 0; az < 360; az += 10) {
            const dAz = shortestAngleDeg(az, this.heading);
            if (Math.abs(dAz) > 55.0) continue;

            const x = cx + f_px * Math.tan(dAz * (Math.PI / 180.0));
            if (x < -20 || x > this.width + 20) continue;

            const isMajor = (az % 30 === 0);
            ctx.beginPath();
            ctx.strokeStyle = isMajor ? 'rgba(255, 255, 255, 0.5)' : 'rgba(255, 255, 255, 0.2)';
            ctx.lineWidth = isMajor ? 1.5 : 1;
            ctx.moveTo(x, tapeY);
            ctx.lineTo(x, tapeY + (isMajor ? 12 : 6));
            ctx.stroke();

            if (isMajor && az % 90 !== 0) {
                ctx.fillStyle = 'rgba(255, 255, 255, 0.45)';
                ctx.font = '9px monospace';
                ctx.textAlign = 'center';
                ctx.fillText(`${az}°`, x, tapeY + 22);
            }
        }

        // Draw Cardinal labels
        for (const dir of directions) {
            const dAz = shortestAngleDeg(dir.az, this.heading);
            if (Math.abs(dAz) > 55.0) continue;

            const x = cx + f_px * Math.tan(dAz * (Math.PI / 180.0));
            if (x < -20 || x > this.width + 20) continue;

            ctx.fillStyle = dir.color || '#ffffff';
            ctx.font = dir.major ? 'bold 13px system-ui' : '11px system-ui';
            ctx.textAlign = 'center';
            ctx.fillText(dir.label, x, tapeY - 6);
        }

        // Heading digital readout
        ctx.fillStyle = '#ffffff';
        ctx.font = '600 13px monospace';
        ctx.textAlign = 'center';
        ctx.fillText(`${Math.round(this.heading)}°`, cx, tapeY + 28);

        // Compass status warnings
        if (this.compassUnavailable) {
            ctx.fillStyle = 'rgba(239, 68, 68, 0.9)';
            ctx.font = '600 11px system-ui, sans-serif';
            ctx.fillText('⚠ Drag to Aim / Gyro Calibrating', cx, tapeY + 44);
        } else if (this.fusion.compassAccuracy !== null && this.fusion.compassAccuracy > 25) {
            ctx.fillStyle = 'rgba(251, 146, 60, 0.9)';
            ctx.font = '600 11px system-ui, sans-serif';
            ctx.fillText('⚠ Low Compass Accuracy (Wave in ∞)', cx, tapeY + 44);
        }

        ctx.restore();
    }

    drawTrajectory(curvePoints, markers, colorMain, colorGlow, type) {
        if (!curvePoints || curvePoints.length === 0) return;
        const ctx = this.ctx;
        ctx.save();

        const invQ = this.fusion.getInverseQuaternion();
        const f_px = this.getFocalLengthPixels();
        const cx = this.width * 0.5;
        const cy = this.height * 0.5;

        // 1. Draw smooth 3D clipped curve from cached SkySphere ENU spline
        ctx.beginPath();
        this._traceClippedCurve(ctx, curvePoints, invQ, f_px, cx, cy);

        // Neon Glow Pass (GPU performant: two-stroke pass instead of shadowBlur)
        ctx.strokeStyle = colorGlow;
        ctx.lineWidth = (type === 'sun') ? 7 : 6;
        ctx.stroke();

        // Core Line Pass
        ctx.strokeStyle = colorMain;
        ctx.lineWidth = (type === 'sun') ? 3 : 2.5;
        if (type === 'moon') ctx.setLineDash([6, 5]);
        ctx.stroke();

        // 2. Draw Hourly Time Markers from precomputed ENU vectors (skipping pills colliding with active disc)
        if (this.showTimeLabels && markers && markers.length > 0) {
            ctx.setLineDash([]);
            ctx.font = '600 10px monospace';
            ctx.textAlign = 'center';
            const margin = 120;
            const activeBody = (type === 'sun') ? this.sunPosition : this.moonPosition;
            const bodyProj = activeBody ? this.projectToScreen(activeBody.azimuth, activeBody.altitude) : null;
            for (let i = 0; i < markers.length; ++i) {
                const mk = markers[i];
                const vCam = quatRotate(invQ, [mk.enu.x, mk.enu.y, mk.enu.z]);
                if (vCam[2] <= 0.02) continue;

                const sx = cx + f_px * (vCam[0] / vCam[2]);
                const sy = cy + f_px * (vCam[1] / vCam[2]);
                if (sx < -margin || sx > this.width + margin || sy < -margin || sy > this.height + margin) continue;

                // Tick dot
                ctx.beginPath();
                ctx.arc(sx, sy, 4, 0, 2 * Math.PI);
                ctx.fillStyle = mk.isAboveHorizon ? colorMain : 'rgba(255, 255, 255, 0.4)';
                ctx.fill();

                if (bodyProj && bodyProj.visible && Math.hypot(sx - bodyProj.x, sy - bodyProj.y) < 46) {
                    continue;
                }

                // Pill label
                const label = mk.timeStr;
                const textWidth = ctx.measureText(label).width;

                ctx.fillStyle = 'rgba(15, 23, 42, 0.85)';
                ctx.strokeStyle = colorMain;
                ctx.lineWidth = 1;
                const pillX = sx - textWidth * 0.5 - 4;
                const pillY = sy - 20;

                this.roundRect(ctx, pillX, pillY, textWidth + 8, 15, 4);
                ctx.fill();
                ctx.stroke();

                ctx.fillStyle = '#ffffff';
                ctx.fillText(label, sx, pillY + 11);
            }
        }

        ctx.restore();
    }

    drawSun(sun) {
        const proj = this.projectToScreen(sun.azimuth, sun.altitude);
        if (!proj.visible) return;

        const ctx = this.ctx;
        ctx.save();

        const x = proj.x;
        const y = proj.y;
        const radius = 22;

        // Glowing corona
        const glow = ctx.createRadialGradient(x, y, radius * 0.2, x, y, radius * 3.5);
        glow.addColorStop(0, 'rgba(255, 241, 118, 0.9)');
        glow.addColorStop(0.3, 'rgba(255, 183, 3, 0.55)');
        glow.addColorStop(0.7, 'rgba(251, 133, 0, 0.2)');
        glow.addColorStop(1, 'rgba(251, 133, 0, 0)');
        ctx.fillStyle = glow;
        ctx.beginPath();
        ctx.arc(x, y, radius * 3.5, 0, 2 * Math.PI);
        ctx.fill();

        // Rays
        ctx.strokeStyle = 'rgba(255, 214, 10, 0.6)';
        ctx.lineWidth = 2;
        const rayLen = 10;
        for (let i = 0; i < 8; ++i) {
            const angle = (i * Math.PI) / 4;
            ctx.beginPath();
            ctx.moveTo(x + Math.cos(angle) * (radius + 4), y + Math.sin(angle) * (radius + 4));
            ctx.lineTo(x + Math.cos(angle) * (radius + 4 + rayLen), y + Math.sin(angle) * (radius + 4 + rayLen));
            ctx.stroke();
        }

        // Sun Core Disc
        const sunDisc = ctx.createRadialGradient(x - 5, y - 5, 2, x, y, radius);
        sunDisc.addColorStop(0, '#ffffff');
        sunDisc.addColorStop(0.4, '#fff3b0');
        sunDisc.addColorStop(0.85, '#ffb703');
        sunDisc.addColorStop(1, '#fb8500');
        ctx.fillStyle = sunDisc;
        ctx.beginPath();
        ctx.arc(x, y, radius, 0, 2 * Math.PI);
        ctx.fill();

        // Sun readout tag (clamped inside viewport bounds)
        const tag = `☀️ Sun ${this.currentTimeStr} | Alt ${Math.round(sun.altitude)}°`;
        ctx.font = '600 11px system-ui';
        const tw = ctx.measureText(tag).width;
        const boxW = tw + 16;
        const tagX = Math.max(boxW * 0.5 + 8, Math.min(this.width - boxW * 0.5 - 8, x));
        ctx.fillStyle = 'rgba(15, 23, 42, 0.88)';
        ctx.strokeStyle = '#ffb703';
        ctx.lineWidth = 1;
        this.roundRect(ctx, tagX - boxW * 0.5, y + radius + 14, boxW, 20, 6);
        ctx.fill();
        ctx.stroke();

        ctx.fillStyle = '#ffffff';
        ctx.textAlign = 'center';
        ctx.fillText(tag, tagX, y + radius + 28);

        ctx.restore();
    }

    drawMoon(moon, phase) {
        const proj = this.projectToScreen(moon.azimuth, moon.altitude);
        if (!proj.visible) return;

        const ctx = this.ctx;
        ctx.save();

        const x = proj.x;
        const y = proj.y;
        const radius = 20;

        // Lunar aura
        const glow = ctx.createRadialGradient(x, y, radius * 0.4, x, y, radius * 2.8);
        glow.addColorStop(0, 'rgba(129, 212, 250, 0.6)');
        glow.addColorStop(0.4, 'rgba(56, 189, 248, 0.25)');
        glow.addColorStop(1, 'rgba(56, 189, 248, 0)');
        ctx.fillStyle = glow;
        ctx.beginPath();
        ctx.arc(x, y, radius * 2.8, 0, 2 * Math.PI);
        ctx.fill();

        // Draw Moon disc with accurate phase illumination
        ctx.save();
        ctx.beginPath();
        ctx.arc(x, y, radius, 0, 2 * Math.PI);
        ctx.clip();

        // Dark side background
        ctx.fillStyle = '#1e293b';
        ctx.fill();

        // Illuminated crescent/gibbous
        ctx.fillStyle = '#e2e8f0';
        const illum = phase.illuminationFraction;
        const isWaxing = phase.phaseFraction < 0.5;

        ctx.beginPath();
        if (isWaxing) {
            ctx.arc(x, y, radius, -Math.PI / 2, Math.PI / 2, false);
            const w = radius * (2 * illum - 1);
            ctx.ellipse(x, y, Math.abs(w), radius, 0, Math.PI / 2, -Math.PI / 2, w < 0);
        } else {
            ctx.arc(x, y, radius, Math.PI / 2, -Math.PI / 2, false);
            const w = radius * (2 * illum - 1);
            ctx.ellipse(x, y, Math.abs(w), radius, 0, -Math.PI / 2, Math.PI / 2, w < 0);
        }
        ctx.fill();
        ctx.restore();

        // Moon rim stroke
        ctx.strokeStyle = 'rgba(255, 255, 255, 0.4)';
        ctx.lineWidth = 1.5;
        ctx.beginPath();
        ctx.arc(x, y, radius, 0, 2 * Math.PI);
        ctx.stroke();

        // Moon readout tag (clamped inside viewport bounds)
        const tag = `${phase.icon} ${phase.name} ${phase.illuminationPercent}% | Alt ${Math.round(moon.altitude)}°`;
        ctx.font = '600 11px system-ui';
        const tw = ctx.measureText(tag).width;
        const boxW = tw + 16;
        const tagX = Math.max(boxW * 0.5 + 8, Math.min(this.width - boxW * 0.5 - 8, x));
        ctx.fillStyle = 'rgba(15, 23, 42, 0.88)';
        ctx.strokeStyle = '#38bdf8';
        ctx.lineWidth = 1;
        this.roundRect(ctx, tagX - boxW * 0.5, y + radius + 12, boxW, 20, 6);
        ctx.fill();
        ctx.stroke();

        ctx.fillStyle = '#ffffff';
        ctx.textAlign = 'center';
        ctx.fillText(tag, tagX, y + radius + 26);

        ctx.restore();
    }

    /**
     * Draws a screen-border directional pointer + chevron when a celestial body
     * is outside the viewport. Works accurately even when behind the camera (vCam[2] <= 0).
     */
    drawOffscreenPointer(pos, color, label, icon) {
        const vENU = enuVectorFromAzAlt(pos.azimuth, pos.altitude);
        const invQ = this.fusion.getInverseQuaternion();
        const vCam = quatRotate(invQ, vENU);
        const f_px = this.getFocalLengthPixels();
        const cx = this.width * 0.5;
        const cy = this.height * 0.5;

        if (vCam[2] > 0.05) {
            const px = cx + f_px * (vCam[0] / vCam[2]);
            const py = cy + f_px * (vCam[1] / vCam[2]);
            if (px >= -16 && px <= this.width + 16 && py >= -16 && py <= this.height + 16) {
                return;
            }
        }

        // OpenCV camera frame: +vCam[0] is right, +vCam[1] is down (direct screen direction!)
        const dx = vCam[0];
        const dy = vCam[1];
        const angle = (Math.abs(dx) < 1e-6 && Math.abs(dy) < 1e-6) ? 0.0 : Math.atan2(dy, dx);
        const cosA = Math.cos(angle);
        const sinA = Math.sin(angle);

        const maxRx = Math.max(10, cx - 54);
        const maxRy = Math.max(10, cy - 58);
        const scale = (Math.abs(cosA) * maxRy > Math.abs(sinA) * maxRx)
            ? maxRx / Math.max(1e-6, Math.abs(cosA))
            : maxRy / Math.max(1e-6, Math.abs(sinA));

        const ctx = this.ctx;
        ctx.save();
        const text = `${icon} ${label}`;
        ctx.font = 'bold 11px system-ui, sans-serif';
        const tw = ctx.measureText(text).width;
        const chipW = tw + 18;
        const chipH = 24;

        const posX = Math.max(chipW * 0.5 + 14, Math.min(this.width - chipW * 0.5 - 14, cx + cosA * scale));
        const posY = Math.max(chipH * 0.5 + 16, Math.min(this.height - chipH * 0.5 - 16, cy + sinA * scale));

        // Directional chevron arrow
        const edgeDist = (Math.abs(cosA) * chipH > Math.abs(sinA) * chipW)
            ? (chipW * 0.5) / Math.max(0.25, Math.abs(cosA))
            : (chipH * 0.5) / Math.max(0.25, Math.abs(sinA));
        const tipX = posX + cosA * (edgeDist + 9);
        const tipY = posY + sinA * (edgeDist + 9);
        const baseX = posX + cosA * (edgeDist + 2);
        const baseY = posY + sinA * (edgeDist + 2);
        const perpX = -sinA * 4.5;
        const perpY = cosA * 4.5;

        ctx.fillStyle = color;
        ctx.beginPath();
        ctx.moveTo(tipX, tipY);
        ctx.lineTo(baseX + perpX, baseY + perpY);
        ctx.lineTo(baseX - perpX, baseY - perpY);
        ctx.closePath();
        ctx.fill();

        // Pill chip
        ctx.fillStyle = 'rgba(15, 23, 42, 0.88)';
        ctx.strokeStyle = color;
        ctx.lineWidth = 1.4;
        this.roundRect(ctx, posX - chipW * 0.5, posY - chipH * 0.5, chipW, chipH, 12);
        ctx.fill();
        ctx.stroke();

        ctx.fillStyle = '#ffffff';
        ctx.textAlign = 'center';
        ctx.textBaseline = 'middle';
        ctx.fillText(text, posX, posY + 0.5);
        ctx.restore();
    }

    drawReticle() {
        const ctx = this.ctx;
        const cx = this.width * 0.5;
        const cy = this.height * 0.5;
        const radius = 28;
        ctx.save();

        // Outer compass ring
        ctx.strokeStyle = 'rgba(255, 255, 255, 0.25)';
        ctx.lineWidth = 1.5;
        ctx.beginPath();
        ctx.arc(cx, cy, radius, 0, 2 * Math.PI);
        ctx.stroke();

        // North indicator needle pointing toward North
        const northAngle = (-this.heading - this.roll) * (Math.PI / 180.0);
        const tipX = cx + Math.sin(northAngle) * (radius - 2);
        const tipY = cy - Math.cos(northAngle) * (radius - 2);
        const base1X = cx + Math.sin(northAngle + 2.5) * 5;
        const base1Y = cy - Math.cos(northAngle + 2.5) * 5;
        const base2X = cx + Math.sin(northAngle - 2.5) * 5;
        const base2Y = cy - Math.cos(northAngle - 2.5) * 5;

        ctx.fillStyle = '#f43f5e';
        ctx.beginPath();
        ctx.moveTo(tipX, tipY);
        ctx.lineTo(base1X, base1Y);
        ctx.lineTo(base2X, base2Y);
        ctx.closePath();
        ctx.fill();

        // Cardinal markers (N, E, S, W)
        const cardinals = [
            { label: 'N', angle: 0, color: '#f43f5e' },
            { label: 'E', angle: 90, color: '#ffffff' },
            { label: 'S', angle: 180, color: '#ffb703' },
            { label: 'W', angle: 270, color: '#ffffff' }
        ];

        ctx.font = 'bold 9px -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif';
        ctx.textAlign = 'center';
        ctx.textBaseline = 'middle';
        cardinals.forEach(c => {
            const rot = (c.angle - this.heading - this.roll) * (Math.PI / 180.0);
            const lx = cx + Math.sin(rot) * (radius + 9);
            const ly = cy - Math.cos(rot) * (radius + 9);
            ctx.fillStyle = c.color;
            ctx.fillText(c.label, lx, ly);
        });

        // Center crosshair ticks
        ctx.strokeStyle = 'rgba(255, 255, 255, 0.35)';
        ctx.lineWidth = 1;
        ctx.beginPath();
        ctx.moveTo(cx - 6, cy); ctx.lineTo(cx + 6, cy);
        ctx.moveTo(cx, cy - 6); ctx.lineTo(cx, cy + 6);
        ctx.stroke();

        // Numeric heading readout
        const cardinals16 = ['N', 'NNE', 'NE', 'ENE', 'E', 'ESE', 'SE', 'SSE', 'S', 'SSW', 'SW', 'WSW', 'W', 'WNW', 'NW', 'NNW'];
        const cardIdx = Math.floor(((this.heading + 11.25) % 360) / 22.5);
        const cardName = cardinals16[cardIdx];

        ctx.font = '600 10px -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif';
        ctx.fillStyle = 'rgba(255, 255, 255, 0.75)';
        ctx.fillText(`${Math.round(this.heading)}° ${cardName}`, cx, cy + radius + 15);

        ctx.restore();
    }

    roundRect(ctx, x, y, width, height, radius) {
        if (typeof ctx.roundRect === 'function') {
            ctx.beginPath();
            ctx.roundRect(x, y, width, height, radius);
            return;
        }
        ctx.beginPath();
        ctx.moveTo(x + radius, y);
        ctx.lineTo(x + width - radius, y);
        ctx.quadraticCurveTo(x + width, y, x + width, y + radius);
        ctx.lineTo(x + width, y + height - radius);
        ctx.quadraticCurveTo(x + width, y + height, x + width - radius, y + height);
        ctx.lineTo(x + radius, y + height);
        ctx.quadraticCurveTo(x, y + height, x, y + height - radius);
        ctx.lineTo(x, y + radius);
        ctx.quadraticCurveTo(x, y, x + radius, y);
        ctx.closePath();
    }

    drawDebugOverlay() {
        const diag = this.fusion.getDiagnostics();
        const ctx = this.ctx;
        ctx.save();
        const boxW = Math.min(this.width - 20, 270);
        const boxH = 132;
        const boxX = 10;
        const boxY = 64;

        ctx.fillStyle = 'rgba(6, 9, 19, 0.90)';
        ctx.strokeStyle = 'rgba(56, 189, 248, 0.5)';
        ctx.lineWidth = 1.5;
        this.roundRect(ctx, boxX, boxY, boxW, boxH, 8);
        ctx.fill();
        ctx.stroke();

        ctx.fillStyle = '#38bdf8';
        ctx.font = 'bold 10px monospace';
        ctx.fillText(`🔧 AR DEBUG (v2.1) • ${diag.source}`, boxX + 8, boxY + 16);

        ctx.fillStyle = '#f8fafc';
        ctx.font = '10px monospace';
        ctx.fillText(`Rate: ${diag.hz} Hz | Speed: ${diag.angularSpeed.toFixed(1)}°/s`, boxX + 8, boxY + 34);
        ctx.fillText(`Euler: H ${diag.heading.toFixed(1)}° P ${diag.pitch.toFixed(1)}° R ${diag.roll.toFixed(1)}°`, boxX + 8, boxY + 52);
        ctx.fillText(`YawOff: ${diag.yawOffset.toFixed(1)}° | Decl: ${diag.declination.toFixed(1)}°`, boxX + 8, boxY + 70);
        ctx.fillText(`CompassAcc: ${diag.compassAccuracy !== null ? diag.compassAccuracy.toFixed(1) + '°' : 'N/A'}`, boxX + 8, boxY + 88);
        ctx.fillText(`FOV: ${this.fovLong.toFixed(1)}° | Calib: ${diag.calibOffset.toFixed(1)}°`, boxX + 8, boxY + 104);
        ctx.fillStyle = '#fbbf24';
        ctx.fillText(`📋 [Tap box to copy CSV log]`, boxX + 8, boxY + 120);
        ctx.restore();
    }
}
