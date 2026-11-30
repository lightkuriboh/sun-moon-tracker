/**
 * App - Main UI Coordinator & Ephemeris State Controller
 */

import { AstronomyEngine } from '../engine/astronomy.js';
import { getDeclination } from '../engine/declination.js';
import { ARView } from '../ar/ar_view.js';
import { Compass3D } from '../ar/compass_3d.js';
import { I18n } from './i18n.js';
import { FeatureGate } from './feature_gate.js';
import { FieldKitMath, SensorPresets } from './field_kit.js';
import { MeteorShowerEngine } from '../engine/meteor_shower.js';
import { COMETS_CATALOG, CometEngine } from '../engine/comets.js';
import { BRIGHT_STARS_CATALOG, StellarEngine } from '../engine/stellars.js';

export function isAndroidPlatform(userAgentString = null) {
    if (userAgentString !== null) return /android/i.test(userAgentString);
    if (typeof navigator === 'undefined') return false;
    const ua = navigator.userAgent || '';
    return /android/i.test(ua);
}

export class App {
    constructor() {
        // Current state
        const now = new Date();
        this.selectedDate = new Date(now.getFullYear(), now.getMonth(), now.getDate());
        this.currentMinuteOfDay = now.getHours() * 60 + now.getMinutes();
        this.isLiveTime = true;
        this.isPlayingTimelapse = false;
        this.timelapseInterval = null;

        // Location (Default: Hanoi, Vietnam; can auto-detect GPS or select presets)
        this.location = {
            name: "Hanoi, Vietnam",
            lat: 21.0285,
            lon: 105.8542,
            utcOffset: -now.getTimezoneOffset() / 60.0
        };

        // World photography presets
        this.presets = [
            { name: "📍 My GPS Location", lat: null, lon: null },
            { name: "Hanoi, Vietnam", lat: 21.0285, lon: 105.8542, offset: 7 },
            { name: "Tokyo, Japan (Mt. Fuji)", lat: 35.3606, lon: 138.7274, offset: 9 },
            { name: "Reykjavik, Iceland (Aurora)", lat: 64.1466, lon: -21.9426, offset: 0 },
            { name: "Banff National Park, Canada", lat: 51.1784, lon: -115.5708, offset: -6 },
            { name: "Paris, France", lat: 48.8566, lon: 2.3522, offset: 2 },
            { name: "London, UK (Greenwich)", lat: 51.4826, lon: 0.0077, offset: 1 },
            { name: "New York, USA", lat: 40.7128, lon: -74.0060, offset: -4 },
            { name: "San Francisco, USA", lat: 37.7749, lon: -122.4194, offset: -7 },
            { name: "Sydney, Australia", lat: -33.8688, lon: 151.2093, offset: 10 },
            { name: "Patagonia, Chile (Torres del Paine)", lat: -51.2532, lon: -72.8814, offset: -3 }
        ];

        // Engine results cache
        this.solarTimes = null;
        this.lunarTimes = null;
        this.moonPhase = null;
        this.sunTrajectory = [];
        this.moonTrajectory = [];

        // Modules & Services
        this.arView = null;
        this.compass3D = null;
        this.i18n = new I18n();
        this.featureGate = new FeatureGate();

        // Dial Canvas (legacy)
        this.dialCanvas = document.getElementById('solar-dial-canvas');
        this.dialCtx = this.dialCanvas ? this.dialCanvas.getContext('2d') : null;

        // Render-loop & off-screen background throttling state
        this._activeTabId = 'tab-ar';
        this._arSkipped = false;
        this._compassSkipped = false;
        this._rafId = null;
        this._renderFrame = null;
    }

    _shouldAnimate() {
        if (typeof document !== 'undefined' && document.hidden) return false;
        if (this._activeTabId === 'tab-ar') return !this._arSkipped;
        if (this._activeTabId === 'tab-dial') return !this._compassSkipped;
        return false;
    }

    _syncRenderLoop() {
        if (!this._renderFrame || typeof requestAnimationFrame !== 'function') return;
        if (this._shouldAnimate()) {
            if (this._rafId === null) {
                this._rafId = requestAnimationFrame(this._renderFrame);
            }
        } else if (this._rafId !== null) {
            if (typeof cancelAnimationFrame === 'function') {
                cancelAnimationFrame(this._rafId);
            }
            this._rafId = null;
        }
    }

    _setupCanvasVisibilityObservers() {
        const arEl = document.getElementById('ar-viewport');
        const compassEl = document.querySelector('.compass-3d-canvas-wrap');
        const supportsCV = (typeof document !== 'undefined' &&
            document.documentElement &&
            'oncontentvisibilityautostatechange' in document.documentElement);

        if (supportsCV) {
            arEl?.addEventListener('contentvisibilityautostatechange', (e) => {
                this._arSkipped = Boolean(e.skipped);
                this._syncRenderLoop();
            });
            compassEl?.addEventListener('contentvisibilityautostatechange', (e) => {
                this._compassSkipped = Boolean(e.skipped);
                this._syncRenderLoop();
            });
        } else if (typeof IntersectionObserver !== 'undefined') {
            const obs = new IntersectionObserver((entries) => {
                for (const entry of entries) {
                    if (entry.target === arEl) this._arSkipped = !entry.isIntersecting;
                    if (entry.target === compassEl) this._compassSkipped = !entry.isIntersecting;
                }
                this._syncRenderLoop();
            }, { threshold: 0.01 });
            if (arEl) obs.observe(arEl);
            if (compassEl) obs.observe(compassEl);
        }
    }

    async init() {
        this.arView = new ARView('ar-canvas', 'camera-video');
        this.compass3D = new Compass3D('compass-3d-canvas', this.arView.fusion);

        await this.i18n.init();
        this.i18n.applyTranslations(document);
        await this.featureGate.init();

        this.initDOM();
        this.initFieldKit();
        this.bindEvents();
        this.registerServiceWorker();
        this._setupCanvasVisibilityObservers();

        // Wire 3D Compass onStateChange callback with cached DOM refs & diff checks (zero 60Hz DOM thrashing)
        if (this.compass3D) {
            const btnSnap = document.getElementById('btn-compass-snap-flat');
            const btnFollow = document.getElementById('btn-compass-follow-sensors');
            const poseStatus = document.getElementById('compass-pose-status');
            const poseVal = document.getElementById('compass-pose-val');
            let prevFlat = null;
            let prevFollow = null;
            let prevStatus = null;
            let prevPoseStr = null;

            this.compass3D.onStateChange = (state) => {
                if (btnSnap && state.isFlat !== prevFlat) {
                    btnSnap.classList.toggle('active', state.isFlat);
                    prevFlat = state.isFlat;
                }
                if (btnFollow && state.followSensors !== prevFollow) {
                    btnFollow.classList.toggle('active', state.followSensors);
                    btnFollow.innerHTML = state.followSensors
                        ? `<span>🧭 ${this.i18n.t('followSensors')}</span>`
                        : `<span>✋ ${this.i18n.t('manualMode')}</span>`;
                    prevFollow = state.followSensors;
                }
                const nextStatus = state.isFlat ? '2D Flat' : (state.followSensors ? 'Sensor 3D' : 'Manual 3D');
                if (poseStatus && nextStatus !== prevStatus) {
                    poseStatus.textContent = nextStatus;
                    prevStatus = nextStatus;
                }
                const nextPoseStr = `${Math.round(state.heading)}° Hdg / ${Math.round(state.pitch)}° Pitch`;
                if (poseVal && nextPoseStr !== prevPoseStr) {
                    poseVal.textContent = nextPoseStr;
                    prevPoseStr = nextPoseStr;
                }
            };
        }

        // Calculate and update view
        this.recalculateDailyEphemeris();
        this.updateTimeScrubber(this.currentMinuteOfDay, false);

        // Cached HUD accuracy elements for zero-allocation render ticks
        const accBadge = document.getElementById('ar-accuracy-badge');
        const calibModal = document.getElementById('calib-guidance-modal');
        const calibDot = document.getElementById('calib-modal-status-dot');
        const calibText = document.getElementById('calib-modal-status-text');
        let prevAccVisible = null;
        let prevCalibLabel = null;

        // Start visibility- & tab-aware render loop (only paints the active visible canvas)
        this._renderFrame = () => {
            this._rafId = null;
            if (!this._shouldAnimate()) return;

            if (this._activeTabId === 'tab-ar' && !this._arSkipped) {
                this.arView.render();
            } else if (this._activeTabId === 'tab-dial' && !this._compassSkipped && this.compass3D) {
                // Keep orientation fusion up-to-date without rendering the hidden AR canvas
                this.arView.fusion.update();
                const tilt = (this.arView.deviceTilt !== undefined)
                    ? this.arView.deviceTilt
                    : Math.max(0.0, Math.min(85.0, 90.0 + this.arView.pitch));
                const ch = (this.arView.compassHeading !== undefined)
                    ? this.arView.compassHeading
                    : this.arView.heading;
                this.compass3D.setPose(ch, tilt, this.arView.roll);
            }

            // Live compass accuracy check (only mutates DOM on change)
            const accInfo = this.arView.getCompassAccuracyInfo();
            if (accBadge) {
                const showAcc = (accInfo.level === 'unreliable' || accInfo.level === 'low');
                if (showAcc !== prevAccVisible) {
                    accBadge.style.display = showAcc ? 'inline-flex' : 'none';
                    prevAccVisible = showAcc;
                }
            }

            if (calibModal && calibModal.style.display !== 'none') {
                const nextLabel = `Sensor Status: ${accInfo.label}`;
                if (nextLabel !== prevCalibLabel) {
                    if (calibDot) {
                        calibDot.style.background = accInfo.color;
                        calibDot.style.boxShadow = `0 0 8px ${accInfo.color}`;
                    }
                    if (calibText) {
                        calibText.textContent = nextLabel;
                        calibText.style.color = accInfo.color;
                    }
                    prevCalibLabel = nextLabel;
                }
            }

            if (this._shouldAnimate()) {
                this._rafId = requestAnimationFrame(this._renderFrame);
            }
        };
        this._syncRenderLoop();

        // Live ticker (updates every 10 seconds if user is in 'Now' mode)
        setInterval(() => {
            if (this.isLiveTime && !this.isPlayingTimelapse) {
                const now = new Date();
                this.currentMinuteOfDay = now.getHours() * 60 + now.getMinutes();
                this.updateTimeScrubber(this.currentMinuteOfDay, false);
            }
        }, 10000);

        // Auto prompt GPS if possible
        if ("geolocation" in navigator) {
            this.detectGPS(false);
        }

        // Auto-attach orientation listeners on non-iOS devices where requestPermission is not needed
        if (typeof DeviceOrientationEvent !== 'undefined' && typeof DeviceOrientationEvent.requestPermission !== 'function') {
            this.arView.requestDeviceOrientation();
        } else if (typeof DeviceOrientationEvent !== 'undefined' && typeof DeviceOrientationEvent.requestPermission === 'function') {
            // On iOS, make the gyroscope button visible so users can tap to grant sensor access anytime
            const btnSensors = document.getElementById('btn-enable-sensors');
            if (btnSensors) {
                btnSensors.style.display = 'inline-flex';
            }
        }

        // Tab default & camera launch behavior:
        // On Android (NOT iOS), default to 3D Celestial Compass tab (tab-dial) instead of AR screen
        if (isAndroidPlatform()) {
            this.switchTab('tab-dial');
            if (this.arView) {
                this.arView.requestDeviceOrientation();
            }
        } else {
            // Automatically trigger or prompt camera AR mode on load (iOS / desktop)
            this.tryAutoStartCamera();
        }
    }

    initDOM() {
        // Date Input
        const dateInput = document.getElementById('date-picker-input');
        if (dateInput) {
            dateInput.value = this.formatDateForInput(this.selectedDate);
        }

        // Location presets dropdown
        const locSelect = document.getElementById('location-preset-select');
        if (locSelect) {
            locSelect.innerHTML = '';
            this.presets.forEach(p => {
                const opt = document.createElement('option');
                opt.value = p.name;
                opt.textContent = p.name;
                if (p.name === this.location.name) opt.selected = true;
                locSelect.appendChild(opt);
            });
        }

        this.updateLocationLabel();
    }

    bindEvents() {
        // Date Picker
        const dateInput = document.getElementById('date-picker-input');
        if (dateInput) {
            dateInput.addEventListener('change', (e) => {
                const [y, m, d] = e.target.value.split('-').map(Number);
                this.selectedDate = new Date(y, m - 1, d);
                this.recalculateDailyEphemeris();
                this.updateCurrentCalculations();
            });
        }

        // Prev / Next Day buttons
        document.getElementById('btn-prev-day')?.addEventListener('click', () => this.shiftDay(-1));
        document.getElementById('btn-next-day')?.addEventListener('click', () => this.shiftDay(1));
        document.getElementById('btn-today')?.addEventListener('click', () => {
            const now = new Date();
            this.selectedDate = new Date(now.getFullYear(), now.getMonth(), now.getDate());
            if (dateInput) dateInput.value = this.formatDateForInput(this.selectedDate);
            this.isLiveTime = true;
            this.currentMinuteOfDay = now.getHours() * 60 + now.getMinutes();
            this.recalculateDailyEphemeris();
            this.updateTimeScrubber(this.currentMinuteOfDay, false);
        });

        // Time Scrubber Slider
        const timeSlider = document.getElementById('time-slider');
        if (timeSlider) {
            timeSlider.addEventListener('input', (e) => {
                this.isLiveTime = false;
                this.updateTimeScrubber(Number(e.target.value), true);
            });
        }

        // Play / Pause Timelapse button
        const btnPlay = document.getElementById('btn-timelapse');
        if (btnPlay) {
            btnPlay.addEventListener('click', () => this.toggleTimelapse());
        }

        // Reset to "Now" button
        document.getElementById('btn-reset-now')?.addEventListener('click', () => {
            const now = new Date();
            this.isLiveTime = true;
            this.currentMinuteOfDay = now.getHours() * 60 + now.getMinutes();
            this.updateTimeScrubber(this.currentMinuteOfDay, false);
        });

        // Location presets
        document.getElementById('location-preset-select')?.addEventListener('change', (e) => {
            const found = this.presets.find(p => p.name === e.target.value);
            if (found) {
                if (found.lat === null) {
                    this.detectGPS(true);
                } else {
                    this.location.name = found.name;
                    this.location.lat = found.lat;
                    this.location.lon = found.lon;
                    if (found.offset !== undefined) this.location.utcOffset = found.offset;
                    this.updateLocationLabel();
                    this.recalculateDailyEphemeris();
                    this.updateCurrentCalculations();
                }
            }
        });

        // GPS Button
        document.getElementById('btn-use-gps')?.addEventListener('click', () => this.detectGPS(true));

        // Custom coordinates modal
        const coordsModal = document.getElementById('custom-coords-modal');
        const latInput = document.getElementById('input-custom-lat');
        const lonInput = document.getElementById('input-custom-lon');
        const closeCoordsModal = () => {
            if (coordsModal) coordsModal.style.display = 'none';
            if (this.arView?.cameraActive && this.arView?.video?.paused) {
                this.arView.video.play().catch(() => {});
            }
        };

        document.getElementById('btn-custom-coords')?.addEventListener('click', () => {
            if (coordsModal && latInput && lonInput) {
                latInput.value = this.location.lat.toFixed(4);
                lonInput.value = this.location.lon.toFixed(4);
                coordsModal.style.display = 'flex';
            }
        });

        document.getElementById('btn-close-coords-modal')?.addEventListener('click', closeCoordsModal);
        document.getElementById('btn-cancel-custom-coords')?.addEventListener('click', closeCoordsModal);
        coordsModal?.addEventListener('click', (e) => {
            if (e.target === coordsModal) closeCoordsModal();
        });

        document.getElementById('btn-save-custom-coords')?.addEventListener('click', () => {
            const lat = parseFloat(latInput?.value);
            const lon = parseFloat(lonInput?.value);
            if (!isNaN(lat) && !isNaN(lon) && lat >= -90 && lat <= 90 && lon >= -180 && lon <= 180) {
                this.location.name = `Custom (${lat.toFixed(3)}°, ${lon.toFixed(3)}°)`;
                this.location.lat = lat;
                this.location.lon = lon;
                this.updateLocationLabel();
                this.recalculateDailyEphemeris();
                this.updateCurrentCalculations();
                closeCoordsModal();
            } else {
                alert("Please enter valid coordinates (-90 to +90 lat, -180 to +180 lon).");
            }
        });

        // AR Launch Hero Card & Buttons
        const heroLaunchBtn = document.getElementById('btn-hero-launch-camera');
        if (heroLaunchBtn) {
            heroLaunchBtn.addEventListener('click', async (e) => {
                e.stopPropagation();
                await this.startARCameraFlow(false);
            });
        }

        const heroDismissBtn = document.getElementById('btn-hero-dismiss-camera');
        if (heroDismissBtn) {
            heroDismissBtn.addEventListener('click', (e) => {
                e.stopPropagation();
                const heroOverlay = document.getElementById('ar-launch-hero');
                if (heroOverlay) {
                    heroOverlay.classList.add('fade-out');
                    setTimeout(() => { heroOverlay.style.display = 'none'; }, 300);
                }
            });
        }

        // Tapping anywhere on the hero card launches AR camera
        const heroCard = document.querySelector('.ar-launch-card');
        if (heroCard) {
            heroCard.addEventListener('click', async (e) => {
                if (e.target.closest('#btn-hero-dismiss-camera')) return;
                if (!this.arView.cameraActive) {
                    await this.startARCameraFlow(false);
                }
            });
        }

        // Camera Toggle Pill (Bottom Bar)
        const btnCamera = document.getElementById('btn-toggle-camera');
        if (btnCamera) {
            btnCamera.addEventListener('click', async () => {
                if (this.arView.cameraActive) {
                    this.stopARCameraFlow();
                } else {
                    await this.startARCameraFlow(false);
                }
            });
        }

        // Device Orientation enable
        document.getElementById('btn-enable-sensors')?.addEventListener('click', async () => {
            const granted = await this.arView.requestDeviceOrientation();
            if (granted) {
                const btn = document.getElementById('btn-enable-sensors');
                if (btn) btn.style.display = 'none';
            }
        });

        // Celestial Visibility Filters (Both vs Sun Only vs Moon Only)
        document.getElementById('btn-filter-both')?.addEventListener('click', () => this.setCelestialVisibility(true, true));
        document.getElementById('btn-filter-sun')?.addEventListener('click', () => this.setCelestialVisibility(true, false));
        document.getElementById('btn-filter-moon')?.addEventListener('click', () => this.setCelestialVisibility(false, true));

        // 3D Celestial Compass Controls
        document.getElementById('btn-compass-snap-flat')?.addEventListener('click', () => {
            if (this.arView) this.arView.requestDeviceOrientation();
            if (this.compass3D) this.compass3D.snapFlat();
        });
        document.getElementById('btn-compass-follow-sensors')?.addEventListener('click', () => {
            if (this.arView) this.arView.requestDeviceOrientation();
            if (this.compass3D) this.compass3D.toggleSensorFollow();
        });
        document.getElementById('tab-dial')?.addEventListener('pointerdown', () => {
            if (this.arView && !this.arView.gyroAvailable) {
                this.arView.requestDeviceOrientation();
            }
        });

        // Layer toggles checkboxes
        document.getElementById('toggle-sun')?.addEventListener('change', (e) => {
            this.setCelestialVisibility(e.target.checked, this.arView.showMoonPath);
        });
        document.getElementById('toggle-moon')?.addEventListener('change', (e) => {
            this.setCelestialVisibility(this.arView.showSunPath, e.target.checked);
        });
        document.getElementById('toggle-grid')?.addEventListener('change', (e) => {
            this.arView.showGrid = e.target.checked;
        });

        // Calibration Offset slider
        const calibSlider = document.getElementById('compass-calib-slider');
        if (calibSlider) {
            calibSlider.addEventListener('input', (e) => {
                const val = parseFloat(e.target.value);
                this.arView.calibrationOffset = val;
                this.updateTrimUI();
            });
        }

        // Camera FOV slider (Lens calibration)
        const fovSlider = document.getElementById('camera-fov-slider');
        if (fovSlider && this.arView) {
            fovSlider.value = Math.round(this.arView.fovLong);
            const fovVal = document.getElementById('fov-value');
            if (fovVal) fovVal.textContent = `${Math.round(this.arView.fovLong)}°`;
            fovSlider.addEventListener('input', (e) => {
                const val = parseFloat(e.target.value);
                this.arView.setFov(val);
                if (fovVal) fovVal.textContent = `${val}°`;
            });
        }

        // AR Options Modal Sheet
        const modal = document.getElementById('ar-options-modal');
        document.getElementById('btn-open-ar-options')?.addEventListener('click', () => {
            if (modal) modal.style.display = 'flex';
        });
        document.getElementById('btn-close-ar-options')?.addEventListener('click', () => {
            if (modal) modal.style.display = 'none';
        });
        modal?.addEventListener('click', (e) => {
            if (e.target === modal) modal.style.display = 'none';
        });

        // Grid quick toggle pill
        document.getElementById('btn-toggle-grid-pill')?.addEventListener('click', () => {
            this.arView.showGrid = !this.arView.showGrid;
            const chk = document.getElementById('toggle-grid');
            if (chk) chk.checked = this.arView.showGrid;
            document.getElementById('btn-toggle-grid-pill')?.classList.toggle('active', this.arView.showGrid);
        });

        // Diagnostics toggle
        document.getElementById('btn-toggle-debug')?.addEventListener('click', () => {
            this.arView.showDebug = !this.arView.showDebug;
        });
        document.getElementById('ar-badge')?.addEventListener('click', () => {
            this.arView.showDebug = !this.arView.showDebug;
        });

        // Language Selector
        const langSelect = document.getElementById('language-select');
        if (langSelect) {
            langSelect.value = this.i18n.locale;
            langSelect.addEventListener('change', async (e) => {
                await this.i18n.setLocale(e.target.value);
                this.updateFieldKitCalculations();
                this.renderMeteorShowers();
                this.recalculateDailyEphemeris();
                this.updateCurrentCalculations();
                if (this.compass3D) this.compass3D.draw();
            });
        }

        // Heading Trim & Alignment Event Listeners
        const trimPanel = document.getElementById('ar-trim-panel');
        document.getElementById('btn-toggle-trim-panel')?.addEventListener('click', (e) => {
            e.stopPropagation();
            if (trimPanel) {
                trimPanel.style.display = (trimPanel.style.display === 'none' || !trimPanel.style.display) ? 'flex' : 'none';
            }
        });

        // Close trim panel on outside click
        document.addEventListener('click', (e) => {
            const widget = document.getElementById('ar-trim-widget');
            if (widget && trimPanel && !widget.contains(e.target)) {
                trimPanel.style.display = 'none';
            }
        });

        // 1-Tap Align to Sun handlers
        const alignSunHandler = () => {
            if (this.arView.sunPosition) {
                const sunAz = this.arView.sunPosition.azimuth;
                this.arView.alignToAzimuth(sunAz);
                this.updateTrimUI();
                this.showToast(`🎯 Aligned heading to Sun (${Math.round(sunAz)}°)`);
            } else {
                this.showToast("⚠ Sun position not yet computed");
            }
        };

        document.getElementById('btn-ar-align-sun')?.addEventListener('click', alignSunHandler);
        document.getElementById('btn-options-align-sun')?.addEventListener('click', alignSunHandler);
        document.getElementById('btn-compass-align-sun')?.addEventListener('click', alignSunHandler);
        document.getElementById('btn-calib-modal-align-sun')?.addEventListener('click', alignSunHandler);

        // Nudge Buttons
        document.querySelectorAll('.btn-nudge[data-nudge]').forEach(btn => {
            btn.addEventListener('click', () => {
                const delta = parseFloat(btn.dataset.nudge);
                this.arView.nudgeCalibration(delta);
                this.updateTrimUI();
            });
        });

        // Reset Trim Buttons
        const resetTrimHandler = () => {
            this.arView.resetCalibration();
            this.updateTrimUI();
            this.showToast("Reset heading trim to 0°");
        };
        document.getElementById('btn-ar-trim-reset')?.addEventListener('click', resetTrimHandler);
        document.getElementById('btn-options-reset-trim')?.addEventListener('click', resetTrimHandler);

        // Figure-8 Calibration Modal Handlers
        const calibModal = document.getElementById('calib-guidance-modal');
        const openCalibModal = () => {
            if (calibModal) calibModal.style.display = 'flex';
            this.updateTrimUI();
        };
        const closeCalibModal = () => {
            if (calibModal) calibModal.style.display = 'none';
        };

        document.getElementById('ar-accuracy-badge')?.addEventListener('click', openCalibModal);
        document.getElementById('btn-open-calib-guide')?.addEventListener('click', openCalibModal);
        document.getElementById('btn-options-open-calib')?.addEventListener('click', () => {
            const optModal = document.getElementById('ar-options-modal');
            if (optModal) optModal.style.display = 'none';
            openCalibModal();
        });
        document.getElementById('btn-compass-calib')?.addEventListener('click', openCalibModal);
        document.getElementById('btn-close-calib-modal')?.addEventListener('click', closeCalibModal);
        document.getElementById('btn-done-calib-modal')?.addEventListener('click', closeCalibModal);
        calibModal?.addEventListener('click', (e) => {
            if (e.target === calibModal) closeCalibModal();
        });

        // Initial Trim UI sync
        this.updateTrimUI();

        // View Tabs (AR Camera View vs Ephemeris Cards vs 3D Celestial Compass vs Field Kit)
        // Supports both desktop top nav-tabs and mobile bottom-nav-bar
        const tabBtns = document.querySelectorAll('.nav-tab-btn, .bottom-nav-btn');
        tabBtns.forEach(btn => {
            btn.addEventListener('click', async () => {
                const targetId = btn.dataset.tab;
                await this.switchTab(targetId);
            });
        });

        // Background Visibility Lifecycle:
        // Pause camera and canvas RAF when switching to another browser tab or minimizing browser
        document.addEventListener('visibilitychange', async () => {
            this._syncRenderLoop();
            if (document.hidden) {
                if (this.arView.cameraActive) {
                    this._cameraPausedForBackground = true;
                    this.stopARCameraFlow();
                }
            } else {
                if (this._cameraPausedForBackground) {
                    this._cameraPausedForBackground = false;
                    const arTab = document.getElementById('tab-ar');
                    if (arTab && arTab.classList.contains('active')) {
                        await this.startARCameraFlow(true);
                    }
                }
            }
        });
    }

    /**
     * Programmatically switches to a designated tab and synchronizes UI & camera lifecycle.
     */
    async switchTab(targetId) {
        this._activeTabId = targetId;
        document.querySelectorAll('.nav-tab-btn, .bottom-nav-btn').forEach(b => {
            b.classList.toggle('active', b.dataset.tab === targetId);
        });
        document.querySelectorAll('.view-tab-content').forEach(c => c.classList.remove('active'));
        const target = document.getElementById(targetId);
        if (target) target.classList.add('active');
        this._syncRenderLoop();

        // Camera Lifecycle Management:
        // Stop live camera stream when navigating away from AR View to prevent
        // camera OIS voice-coil electromagnets from interfering with phone magnetometer!
        if (targetId !== 'tab-ar') {
            if (this.arView && this.arView.cameraActive) {
                this._cameraPausedForTab = true;
                this.stopARCameraFlow();
            }
        } else {
            if (this._cameraPausedForTab) {
                this._cameraPausedForTab = false;
                await this.startARCameraFlow(true);
            }
            if (this.arView) {
                this.arView.resize();
            }
        }

        if (targetId === 'tab-dial') {
            if (this.arView) {
                this.arView.requestDeviceOrientation();
            }
            if (this.compass3D) this.compass3D.resize();
            this.drawSolarDial();
        } else if (targetId === 'tab-ephem' || targetId === 'tab-ephemeris') {
            this.renderMeteorShowers();
            this.renderComets();
            this.renderStellars();
        } else if (targetId === 'tab-fieldkit') {
            this.updateFieldKitCalculations();
        }
    }

    /**
     * Unified, resilient AR camera start flow.
     * Handles iOS transient sensor permissions, getUserMedia stream binding,
     * UI button state synchronization, and smooth prompt dismissals.
     * @param {boolean} isAuto - whether triggered automatically or by explicit user gesture
     * @returns {Promise<boolean>}
     */
    async startARCameraFlow(isAuto = false) {
        if (!this.arView) return false;
        if (this.arView.cameraActive) return true;

        const btnCamera = document.getElementById('btn-toggle-camera');
        const heroBtn = document.getElementById('btn-hero-launch-camera');
        const heroOverlay = document.getElementById('ar-launch-hero');
        const heroBtnText = document.getElementById('btn-hero-launch-text');

        try {
            if (heroBtn) {
                heroBtn.classList.add('loading');
                if (heroBtnText) {
                    heroBtnText.textContent = this.i18n ? this.i18n.t('launchArConnecting') : "Starting Camera & Sensors...";
                }
            }
            if (btnCamera) {
                btnCamera.innerHTML = `<span>⏳ Starting Camera...</span>`;
            }

            // CRITICAL FOR IOS: Request orientation permission FIRST while transient user gesture is active!
            let sensorGranted = false;
            if (typeof DeviceOrientationEvent !== 'undefined' && typeof DeviceOrientationEvent.requestPermission === 'function') {
                try {
                    sensorGranted = await this.arView.requestDeviceOrientation();
                    if (sensorGranted) {
                        const btnSensors = document.getElementById('btn-enable-sensors');
                        if (btnSensors) btnSensors.style.display = 'none';
                    }
                } catch (e) {
                    console.warn("Sensor request on camera start:", e);
                }
            } else {
                await this.arView.requestDeviceOrientation();
            }

            await this.arView.startCamera();

            if (btnCamera) {
                const stopLabel = this.i18n ? this.i18n.t('stopCamera') : "Stop Camera";
                btnCamera.innerHTML = `<span>⏹️ <span class="btn-text" data-i18n="stopCamera">${stopLabel}</span></span>`;
                btnCamera.classList.add('active');
            }
            document.getElementById('ar-badge')?.classList.add('badge-live');

            // Hide the hero launch card with smooth fade-out
            if (heroOverlay) {
                heroOverlay.classList.add('fade-out');
                setTimeout(() => {
                    heroOverlay.style.display = 'none';
                    heroOverlay.classList.remove('fade-out');
                }, 350);
            }

            if (!this.arView.gyroAvailable && typeof DeviceOrientationEvent !== 'undefined' && typeof DeviceOrientationEvent.requestPermission === 'function') {
                const btnSensors = document.getElementById('btn-enable-sensors');
                if (btnSensors) btnSensors.style.display = 'inline-flex';
            }

            return true;
        } catch (err) {
            console.warn("Camera start exception:", err);
            if (heroBtn) {
                heroBtn.classList.remove('loading');
                if (heroBtnText) {
                    heroBtnText.textContent = this.i18n ? this.i18n.t('launchArBtn') : "Launch AR Camera";
                }
            }
            if (btnCamera) {
                const liveLabel = this.i18n ? this.i18n.t('liveCamera') : "Live Camera";
                btnCamera.innerHTML = `<span>📷 <span class="btn-text" data-i18n="liveCamera">${liveLabel}</span></span>`;
                btnCamera.classList.remove('active');
            }
            if (!isAuto) {
                alert("Camera access was denied or is unavailable: " + (err.message || err));
            }
            return false;
        }
    }

    /**
     * Stops the camera stream and updates UI buttons to inactive states.
     */
    stopARCameraFlow() {
        if (!this.arView) return;
        this.arView.stopCamera();
        const btnCamera = document.getElementById('btn-toggle-camera');
        if (btnCamera) {
            const liveLabel = this.i18n ? this.i18n.t('liveCamera') : "Live Camera";
            btnCamera.innerHTML = `<span>📷 <span class="btn-text" data-i18n="liveCamera">${liveLabel}</span></span>`;
            btnCamera.classList.remove('active');
        }
        document.getElementById('ar-badge')?.classList.remove('badge-live');
    }

    /**
     * Proactively attempts to auto-trigger the AR camera on launch.
     * If permissions are already granted or browser permits unprompted start,
     * immediately begins camera video streaming without requiring button clicks.
     */
    async tryAutoStartCamera() {
        if (!this.arView || this.arView.cameraActive) return;
        if (isAndroidPlatform()) return;

        let hasGrantedPermission = false;
        if (typeof navigator !== 'undefined' && navigator.permissions && navigator.permissions.query) {
            try {
                const status = await navigator.permissions.query({ name: 'camera' });
                if (status && status.state === 'granted') {
                    hasGrantedPermission = true;
                }
            } catch (_) {}
        }

        const isIOS = typeof navigator !== 'undefined' && (
            /iPad|iPhone|iPod/.test(navigator.userAgent) || 
            (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1)
        );

        // Auto-start if permission was previously granted or on non-iOS browsers
        if (hasGrantedPermission || !isIOS) {
            try {
                await this.startARCameraFlow(true);
            } catch (_) {}
        }
    }

    setCelestialVisibility(showSun, showMoon) {
        this.arView.showSunPath = showSun;
        this.arView.showMoonPath = showMoon;
        if (this.compass3D) {
            this.compass3D.showSun = showSun;
            this.compass3D.showMoon = showMoon;
            this.compass3D.draw();
        }

        // Sync Checkboxes
        const chkSun = document.getElementById('toggle-sun');
        if (chkSun) chkSun.checked = showSun;
        const chkMoon = document.getElementById('toggle-moon');
        if (chkMoon) chkMoon.checked = showMoon;

        // Sync Celestial Filter Buttons
        document.getElementById('btn-filter-both')?.classList.toggle('active', showSun && showMoon);
        document.getElementById('btn-filter-sun')?.classList.toggle('active', showSun && !showMoon);
        document.getElementById('btn-filter-moon')?.classList.toggle('active', !showSun && showMoon);

        // Dim inactive HUD cards
        const readoutSun = document.querySelector('.readout-card.solar');
        if (readoutSun) readoutSun.style.opacity = showSun ? '1' : '0.35';
        const readoutMoon = document.querySelector('.readout-card.lunar');
        if (readoutMoon) readoutMoon.style.opacity = showMoon ? '1' : '0.35';

        // Redraw 2D dial if visible
        this.drawSolarDial();
    }

    detectGPS(showAlert = true) {
        if (!("geolocation" in navigator)) {
            if (showAlert) alert("Geolocation not supported by your browser.");
            return;
        }

        const btn = document.getElementById('btn-use-gps');
        if (btn) btn.classList.add('loading');

        navigator.geolocation.getCurrentPosition(
            (pos) => {
                if (btn) btn.classList.remove('loading');
                const lat = pos.coords.latitude;
                const lon = pos.coords.longitude;
                this.location.lat = lat;
                this.location.lon = lon;
                this.location.name = `GPS (${lat.toFixed(3)}°, ${lon.toFixed(3)}°)`;
                this.location.utcOffset = -new Date().getTimezoneOffset() / 60.0;

                const locSelect = document.getElementById('location-preset-select');
                if (locSelect) locSelect.value = "📍 My GPS Location";

                this.updateLocationLabel();
                this.recalculateDailyEphemeris();
                this.updateCurrentCalculations();
                if (showAlert) {
                    console.log(`GPS Location locked: ${lat}, ${lon}`);
                }
            },
            (err) => {
                if (btn) btn.classList.remove('loading');
                console.warn("GPS error:", err);
                if (showAlert) {
                    alert("Could not obtain GPS location: " + err.message + ". Using preset location instead.");
                }
            },
            { enableHighAccuracy: true, timeout: 10000, maximumAge: 300000 }
        );
    }

    updateLocationLabel() {
        const el = document.getElementById('current-location-text');
        if (el) {
            el.textContent = `${this.location.name} (${this.location.lat.toFixed(2)}°, ${this.location.lon.toFixed(2)}°) • UTC${this.location.utcOffset >= 0 ? '+' : ''}${this.location.utcOffset}`;
        }
    }

    shiftDay(days) {
        this.selectedDate.setDate(this.selectedDate.getDate() + days);
        const dateInput = document.getElementById('date-picker-input');
        if (dateInput) dateInput.value = this.formatDateForInput(this.selectedDate);
        this.recalculateDailyEphemeris();
        this.updateCurrentCalculations();
    }

    formatDateForInput(d) {
        const y = d.getFullYear();
        const m = String(d.getMonth() + 1).padStart(2, '0');
        const day = String(d.getDate()).padStart(2, '0');
        return `${y}-${m}-${day}`;
    }

    recalculateDailyEphemeris() {
        const y = this.selectedDate.getFullYear();
        const m = this.selectedDate.getMonth() + 1;
        const d = this.selectedDate.getDate();
        const offset = this.location.utcOffset;
        const lat = this.location.lat;
        const lon = this.location.lon;

        // 1. Solar Times
        this.solarTimes = AstronomyEngine.calculateSolarTimes(y, m, d, offset, lat, lon);

        // 2. Lunar Times
        this.lunarTimes = AstronomyEngine.calculateLunarTimes(y, m, d, offset, lat, lon);

        // 3. Trajectories (sampled every 5 mins for smooth curves and gap-free lines)
        this.sunTrajectory = AstronomyEngine.calculateSunTrajectory(y, m, d, offset, lat, lon, 5);
        this.moonTrajectory = AstronomyEngine.calculateMoonTrajectory(y, m, d, offset, lat, lon, 5);

        // Pass to AR View
        if (this.arView) {
            const declination = getDeclination(lat, lon, this.selectedDate);
            this.arView.setDeclination(declination);
            this.arView.sunTrajectory = this.sunTrajectory;
            this.arView.moonTrajectory = this.moonTrajectory;
        }

        if (this.compass3D) {
            this.compass3D.setData({
                sunTrajectory: this.sunTrajectory,
                moonTrajectory: this.moonTrajectory
            });
        }

        // Update UI summary cards
        this.renderEphemerisCards();
        this.drawSolarDial();
        this.renderMeteorShowers();
        this.renderComets();
        this.renderStellars();
        this.updateFieldKitCalculations();
    }

    updateTimeScrubber(minuteOfDay, userInitiated = true) {
        this.currentMinuteOfDay = Math.max(0, Math.min(1439, minuteOfDay));

        const timeSlider = document.getElementById('time-slider');
        if (timeSlider && !userInitiated) {
            timeSlider.value = this.currentMinuteOfDay;
        }

        const hours = Math.floor(this.currentMinuteOfDay / 60);
        const mins = this.currentMinuteOfDay % 60;
        const timeStr = `${String(hours).padStart(2, '0')}:${String(mins).padStart(2, '0')}`;

        const readout = document.getElementById('scrubber-time-readout');
        if (readout) {
            readout.textContent = timeStr + (this.isLiveTime ? " (LIVE)" : "");
        }

        this.updateCurrentCalculations();
    }

    updateCurrentCalculations() {
        const y = this.selectedDate.getFullYear();
        const m = this.selectedDate.getMonth() + 1;
        const d = this.selectedDate.getDate();
        const hours = Math.floor(this.currentMinuteOfDay / 60);
        const mins = this.currentMinuteOfDay % 60;
        const offset = this.location.utcOffset;
        const lat = this.location.lat;
        const lon = this.location.lon;

        const jd = AstronomyEngine.calculateJulianDate(y, m, d, hours, mins, 0, offset);

        const sunPos = AstronomyEngine.calculateSunPosition(jd, lat, lon);
        const moonPos = AstronomyEngine.calculateMoonPosition(jd, lat, lon);
        const moonPhase = AstronomyEngine.calculateMoonPhase(jd);

        this.moonPhase = moonPhase;

        const timeStr = `${String(hours).padStart(2, '0')}:${String(mins).padStart(2, '0')}`;

        // Pass to AR View
        if (this.arView) {
            this.arView.sunPosition = sunPos;
            this.arView.moonPosition = moonPos;
            this.arView.moonPhase = moonPhase;
            this.arView.currentTimeStr = timeStr;
        }

        // Update HUD Quick Readouts
        document.getElementById('hud-sun-az')?.replaceChildren(document.createTextNode(`${Math.round(sunPos.azimuth)}°`));
        document.getElementById('hud-sun-alt')?.replaceChildren(document.createTextNode(`${Math.round(sunPos.altitude)}°`));
        document.getElementById('hud-moon-az')?.replaceChildren(document.createTextNode(`${Math.round(moonPos.azimuth)}°`));
        document.getElementById('hud-moon-alt')?.replaceChildren(document.createTextNode(`${Math.round(moonPos.altitude)}°`));

        // Update 3D Compass data and status cards
        if (this.compass3D) {
            this.compass3D.setData({
                sunPosition: sunPos,
                moonPosition: moonPos,
                sunTrajectory: this.sunTrajectory,
                moonTrajectory: this.moonTrajectory,
                moonPhase: moonPhase
            });

            const sunStatusEl = document.getElementById('compass-sun-status');
            const sunValEl = document.getElementById('compass-sun-val');
            const moonStatusEl = document.getElementById('compass-moon-status');
            const moonValEl = document.getElementById('compass-moon-val');

            if (sunStatusEl) {
                sunStatusEl.textContent = sunPos.isAboveHorizon ? this.i18n.t('aboveHorizon') : this.i18n.t('belowHorizon');
                sunStatusEl.className = `status-dot-pill ${sunPos.isAboveHorizon ? 'active' : 'inactive'}`;
            }
            if (sunValEl) {
                sunValEl.textContent = `${Math.round(sunPos.azimuth)}° Az / ${Math.round(sunPos.altitude)}° Alt`;
            }
            if (moonStatusEl) {
                moonStatusEl.textContent = moonPos.isAboveHorizon ? this.i18n.t('aboveHorizon') : this.i18n.t('belowHorizon');
                moonStatusEl.className = `status-dot-pill ${moonPos.isAboveHorizon ? 'active' : 'inactive'}`;
            }
            if (moonValEl) {
                moonValEl.textContent = `${Math.round(moonPos.azimuth)}° Az / ${Math.round(moonPos.altitude)}° Alt`;
            }
        }

        // Photography guidance tip (localized)
        const tip = this.getPhotographyTipI18n(sunPos.altitude, moonPhase.illuminationFraction, moonPos.isAboveHorizon);
        const tipTitle = document.getElementById('photo-tip-title');
        const tipDesc = document.getElementById('photo-tip-desc');
        if (tipTitle) tipTitle.textContent = tip.title;
        if (tipDesc) tipDesc.textContent = tip.desc;

        // Render Moon Phase visualizer on Card
        this.renderMoonCanvas(moonPhase);
        this.drawSolarDial();
        this.renderMeteorShowers();
        this.renderComets();
        this.renderStellars();

        // Sync trim UI with live Sun azimuth
        this.updateTrimUI();
    }

    toggleTimelapse() {
        const btn = document.getElementById('btn-timelapse');
        if (this.isPlayingTimelapse) {
            this.stopTimelapse();
            if (btn) btn.innerHTML = `<span>▶️ ${this.i18n.t('play24h')}</span>`;
        } else {
            this.isPlayingTimelapse = true;
            this.isLiveTime = false;
            if (btn) btn.innerHTML = `<span>⏸️ ${this.i18n.t('pause24h')}</span>`;
            this.timelapseInterval = setInterval(() => {
                this.currentMinuteOfDay = (this.currentMinuteOfDay + 10) % 1440;
                this.updateTimeScrubber(this.currentMinuteOfDay, false);
            }, 80);
        }
    }

    stopTimelapse() {
        this.isPlayingTimelapse = false;
        if (this.timelapseInterval) {
            clearInterval(this.timelapseInterval);
            this.timelapseInterval = null;
        }
        const btn = document.getElementById('btn-timelapse');
        if (btn) btn.innerHTML = `<span>▶️ ${this.i18n.t('play24h')}</span>`;
    }

    renderEphemerisCards() {
        const st = this.solarTimes;
        const lt = this.lunarTimes;
        if (!st || !lt) return;

        // Sun Card
        document.getElementById('val-sunrise')?.replaceChildren(document.createTextNode(st.sunrise));
        document.getElementById('val-solar-noon')?.replaceChildren(document.createTextNode(`${st.solarNoon} (Alt ${st.solarNoonAltitude}°) `));
        document.getElementById('val-sunset')?.replaceChildren(document.createTextNode(st.sunset));
        document.getElementById('val-day-length')?.replaceChildren(document.createTextNode(`${st.dayLengthHours} hrs`));

        // Golden & Blue Hours
        document.getElementById('val-gh-morning')?.replaceChildren(document.createTextNode(
            st.goldenHourMorning.valid ? `${st.goldenHourMorning.start} - ${st.goldenHourMorning.end}` : "N/A"
        ));
        document.getElementById('val-gh-evening')?.replaceChildren(document.createTextNode(
            st.goldenHourEvening.valid ? `${st.goldenHourEvening.start} - ${st.goldenHourEvening.end}` : "N/A"
        ));
        document.getElementById('val-bh-morning')?.replaceChildren(document.createTextNode(
            st.blueHourMorning.valid ? `${st.blueHourMorning.start} - ${st.blueHourMorning.end}` : "N/A"
        ));
        document.getElementById('val-bh-evening')?.replaceChildren(document.createTextNode(
            st.blueHourEvening.valid ? `${st.blueHourEvening.start} - ${st.blueHourEvening.end}` : "N/A"
        ));

        // Twilights
        document.getElementById('val-civil-twilight')?.replaceChildren(document.createTextNode(`${st.civilDawn} / ${st.civilDusk}`));
        document.getElementById('val-nautical-twilight')?.replaceChildren(document.createTextNode(`${st.nauticalDawn} / ${st.nauticalDusk}`));
        document.getElementById('val-astro-twilight')?.replaceChildren(document.createTextNode(`${st.astroDawn} / ${st.astroDusk}`));

        // Moon Card
        document.getElementById('val-moonrise')?.replaceChildren(document.createTextNode(lt.moonrise));
        document.getElementById('val-moonset')?.replaceChildren(document.createTextNode(lt.moonset));
        document.getElementById('val-moon-transit')?.replaceChildren(document.createTextNode(`${lt.transit} (Alt ${lt.transitAltitude}°) `));
    }

    renderMoonCanvas(phase) {
        const canvas = document.getElementById('moon-phase-canvas');
        if (!canvas) return;
        const ctx = canvas.getContext('2d');
        const w = canvas.width;
        const h = canvas.height;
        const cx = w / 2;
        const cy = h / 2;
        const r = w * 0.42;

        ctx.clearRect(0, 0, w, h);

        // Glow
        const glow = ctx.createRadialGradient(cx, cy, r * 0.5, cx, cy, r * 1.3);
        glow.addColorStop(0, 'rgba(56, 189, 248, 0.25)');
        glow.addColorStop(1, 'rgba(56, 189, 248, 0)');
        ctx.fillStyle = glow;
        ctx.beginPath();
        ctx.arc(cx, cy, r * 1.3, 0, 2 * Math.PI);
        ctx.fill();

        // Dark sphere
        ctx.save();
        ctx.beginPath();
        ctx.arc(cx, cy, r, 0, 2 * Math.PI);
        ctx.clip();

        ctx.fillStyle = '#0f172a';
        ctx.fill();

        // Craters texture simulation
        ctx.fillStyle = 'rgba(255, 255, 255, 0.04)';
        ctx.beginPath();
        ctx.arc(cx - r * 0.3, cy - r * 0.2, r * 0.25, 0, 2 * Math.PI);
        ctx.arc(cx + r * 0.25, cy + r * 0.35, r * 0.35, 0, 2 * Math.PI);
        ctx.arc(cx + r * 0.1, cy - r * 0.4, r * 0.2, 0, 2 * Math.PI);
        ctx.fill();

        // Illuminated phase
        ctx.fillStyle = '#f1f5f9';
        const illum = phase.illuminationFraction;
        const isWaxing = phase.phaseFraction < 0.5;

        ctx.beginPath();
        if (isWaxing) {
            ctx.arc(cx, cy, r, -Math.PI / 2, Math.PI / 2, false);
            const ellW = r * (2 * illum - 1);
            ctx.ellipse(cx, cy, Math.abs(ellW), r, 0, Math.PI / 2, -Math.PI / 2, ellW < 0);
        } else {
            ctx.arc(cx, cy, r, Math.PI / 2, -Math.PI / 2, false);
            const ellW = r * (2 * illum - 1);
            ctx.ellipse(cx, cy, Math.abs(ellW), r, 0, -Math.PI / 2, Math.PI / 2, ellW < 0);
        }
        ctx.fill();
        ctx.restore();

        // Rim
        ctx.strokeStyle = 'rgba(255, 255, 255, 0.4)';
        ctx.lineWidth = 1.5;
        ctx.beginPath();
        ctx.arc(cx, cy, r, 0, 2 * Math.PI);
        ctx.stroke();

        // Textual info under moon (localized)
        const phaseName = this.getMoonPhaseI18nName(phase.name);
        const illumText = `${phase.illuminationPercent}% ${this.i18n.t('illuminated')}`;
        const ageText = this.i18n.t('moonAgeDays', { days: phase.ageDays });
        const nextFullText = this.i18n.t('nextFullMoon', { days: phase.daysToFullMoon });
        const nextNewText = this.i18n.t('nextNewMoon', { days: phase.daysToNewMoon });

        document.getElementById('moon-phase-name')?.replaceChildren(document.createTextNode(phaseName));
        document.getElementById('moon-illum-percent')?.replaceChildren(document.createTextNode(illumText));
        document.getElementById('moon-age-days')?.replaceChildren(document.createTextNode(ageText));
        document.getElementById('moon-next-full')?.replaceChildren(document.createTextNode(nextFullText));
        document.getElementById('moon-next-new')?.replaceChildren(document.createTextNode(nextNewText));
    }

    getPhotographyTipI18n(sunAlt, moonIllum, moonUp) {
        if (sunAlt >= -4.0 && sunAlt <= 6.0) {
            return {
                title: this.i18n.t('photoTipGoldenHourTitle'),
                desc: this.i18n.t('photoTipGoldenHourDesc')
            };
        } else if (sunAlt >= -6.0 && sunAlt < -4.0) {
            return {
                title: this.i18n.t('photoTipBlueHourTitle'),
                desc: this.i18n.t('photoTipBlueHourDesc')
            };
        } else if (sunAlt > 6.0 && sunAlt < 20.0) {
            return {
                title: this.i18n.t('photoTipWarmSunTitle'),
                desc: this.i18n.t('photoTipWarmSunDesc')
            };
        } else if (sunAlt >= 20.0) {
            return {
                title: this.i18n.t('photoTipHarshSunTitle'),
                desc: this.i18n.t('photoTipHarshSunDesc')
            };
        } else if (moonUp && moonIllum > 0.65) {
            return {
                title: this.i18n.t('photoTipMoonlitTitle'),
                desc: this.i18n.t('photoTipMoonlitDesc')
            };
        } else {
            return {
                title: this.i18n.t('photoTipDarkSkyTitle'),
                desc: this.i18n.t('photoTipDarkSkyDesc')
            };
        }
    }

    getMoonPhaseI18nName(name) {
        const map = {
            'New Moon': 'moonPhaseNewMoon',
            'Waxing Crescent': 'moonPhaseWaxingCrescent',
            'First Quarter': 'moonPhaseFirstQuarter',
            'Waxing Gibbous': 'moonPhaseWaxingGibbous',
            'Full Moon': 'moonPhaseFullMoon',
            'Waning Gibbous': 'moonPhaseWaningGibbous',
            'Last Quarter': 'moonPhaseLastQuarter',
            'Waning Crescent': 'moonPhaseWaningCrescent'
        };
        const key = map[name];
        return key ? this.i18n.t(key) : name;
    }

    drawSolarDial() {
        if (!this.dialCtx || !this.solarTimes || !this.lunarTimes) return;
        const ctx = this.dialCtx;
        const w = this.dialCanvas.width;
        const h = this.dialCanvas.height;
        const cx = w / 2;
        const cy = h / 2;
        const radius = w * 0.42;

        ctx.clearRect(0, 0, w, h);

        // Dial outer rim
        ctx.strokeStyle = 'rgba(255, 255, 255, 0.15)';
        ctx.lineWidth = 2;
        ctx.beginPath();
        ctx.arc(cx, cy, radius, 0, 2 * Math.PI);
        ctx.stroke();

        // Concentric circles (Altitude 0°, 30°, 60°)
        [0.33, 0.66].forEach(f => {
            ctx.strokeStyle = 'rgba(255, 255, 255, 0.08)';
            ctx.beginPath();
            ctx.arc(cx, cy, radius * f, 0, 2 * Math.PI);
            ctx.stroke();
        });

        // Cardinal directions
        const cardinals = [
            { l: 'N', a: 0, c: '#f43f5e' },
            { l: 'E', a: 90, c: '#38bdf8' },
            { l: 'S', a: 180, c: '#ffb703' },
            { l: 'W', a: 270, c: '#38bdf8' }
        ];

        cardinals.forEach(cd => {
            const rad = (cd.a - 90) * Math.PI / 180.0;
            const x = cx + Math.cos(rad) * (radius + 14);
            const y = cy + Math.sin(rad) * (radius + 14);
            ctx.fillStyle = cd.c;
            ctx.font = 'bold 12px system-ui';
            ctx.textAlign = 'center';
            ctx.textBaseline = 'middle';
            ctx.fillText(cd.l, x, y);
        });

        // Helper to convert (Azimuth, Altitude) to 2D Dial (x, y)
        // 0° alt = outer edge (r = radius), 90° alt = center (r = 0)
        const azAltToDial = (az, alt) => {
            const rNorm = Math.max(0, (90 - alt) / 90) * radius;
            const rad = (az - 90) * Math.PI / 180.0;
            return {
                x: cx + Math.cos(rad) * rNorm,
                y: cy + Math.sin(rad) * rNorm
            };
        };

        // Draw Sun Trajectory on Dial (if enabled)
        if (this.arView.showSunPath && this.sunTrajectory.length > 0) {
            ctx.beginPath();
            let started = false;
            this.sunTrajectory.forEach(pt => {
                if (pt.isAboveHorizon) {
                    const p = azAltToDial(pt.azimuth, pt.altitude);
                    if (!started) { ctx.moveTo(p.x, p.y); started = true; }
                    else ctx.lineTo(p.x, p.y);
                }
            });
            ctx.strokeStyle = '#ffb703';
            ctx.lineWidth = 3;
            ctx.stroke();
        }

        // Draw Moon Trajectory on Dial (if enabled)
        if (this.arView.showMoonPath && this.moonTrajectory.length > 0) {
            ctx.beginPath();
            let started = false;
            this.moonTrajectory.forEach(pt => {
                if (pt.isAboveHorizon) {
                    const p = azAltToDial(pt.azimuth, pt.altitude);
                    if (!started) { ctx.moveTo(p.x, p.y); started = true; }
                    else ctx.lineTo(p.x, p.y);
                }
            });
            ctx.strokeStyle = '#38bdf8';
            ctx.lineWidth = 2;
            ctx.setLineDash([4, 4]);
            ctx.stroke();
            ctx.setLineDash([]);
        }

        // Draw Current Sun marker (if enabled)
        if (this.arView.showSunPath && this.arView.sunPosition && this.arView.sunPosition.isAboveHorizon) {
            const sp = azAltToDial(this.arView.sunPosition.azimuth, this.arView.sunPosition.altitude);
            ctx.fillStyle = '#ffb703';
            ctx.beginPath();
            ctx.arc(sp.x, sp.y, 7, 0, 2 * Math.PI);
            ctx.fill();
            ctx.strokeStyle = '#ffffff';
            ctx.lineWidth = 1.5;
            ctx.stroke();
        }

        // Draw Current Moon marker (if enabled)
        if (this.arView.showMoonPath && this.arView.moonPosition && this.arView.moonPosition.isAboveHorizon) {
            const mp = azAltToDial(this.arView.moonPosition.azimuth, this.arView.moonPosition.altitude);
            ctx.fillStyle = '#38bdf8';
            ctx.beginPath();
            ctx.arc(mp.x, mp.y, 6, 0, 2 * Math.PI);
            ctx.fill();
            ctx.strokeStyle = '#ffffff';
            ctx.lineWidth = 1.5;
            ctx.stroke();
        }
    }

    initFieldKit() {
        const sensorSelect = document.getElementById('fk-fov-sensor');
        if (sensorSelect) {
            sensorSelect.innerHTML = '';
            SensorPresets.forEach((s, idx) => {
                const opt = document.createElement('option');
                opt.value = idx;
                opt.textContent = `${s.name} (${s.width}×${s.height}mm)`;
                if (idx === 0) opt.selected = true;
                sensorSelect.appendChild(opt);
            });
        }

        // Add event listeners on all Field Kit inputs
        const fkIds = [
            'fk-fov-sensor', 'fk-fov-fl',
            'fk-fs-fl', 'fk-fs-ap', 'fk-fs-near',
            'fk-ne-fl', 'fk-ne-ap', 'fk-ne-pitch',
            'fk-nd-base', 'fk-nd-stops',
            'fk-moon-fl',
            'fk-db-lat2', 'fk-db-lon2'
        ];
        fkIds.forEach(id => {
            const el = document.getElementById(id);
            if (el) {
                el.addEventListener('input', () => this.updateFieldKitCalculations());
                el.addEventListener('change', () => this.updateFieldKitCalculations());
            }
        });

        this.updateFieldKitCalculations();
    }

    updateFieldKitCalculations() {
        // 1. FOV
        const sensorIdx = parseInt(document.getElementById('fk-fov-sensor')?.value || '0', 10);
        const sensor = SensorPresets[sensorIdx] || SensorPresets[0];
        const fovFl = parseFloat(document.getElementById('fk-fov-fl')?.value || '24');
        if (sensor && fovFl > 0) {
            const fov = FieldKitMath.calculateFOV(sensor.width, sensor.height, fovFl);
            const elH = document.getElementById('val-fk-hfov');
            const elV = document.getElementById('val-fk-vfov');
            const elD = document.getElementById('val-fk-dfov');
            if (elH) elH.textContent = `${fov.hFov.toFixed(1)}°`;
            if (elV) elV.textContent = `${fov.vFov.toFixed(1)}°`;
            if (elD) elD.textContent = `${fov.dFov.toFixed(1)}°`;
        }

        // 2. Focus Stacking
        const fsFl = parseFloat(document.getElementById('fk-fs-fl')?.value || '35');
        const fsAp = parseFloat(document.getElementById('fk-fs-ap')?.value || '8');
        const fsNear = parseFloat(document.getElementById('fk-fs-near')?.value || '1.5');
        if (fsFl > 0 && fsAp > 0 && fsNear > 0) {
            const fs = FieldKitMath.calculateFocusStack(fsFl, fsAp, fsNear, Infinity);
            const elHfd = document.getElementById('val-fk-hfd');
            const elShots = document.getElementById('val-fk-fs-shots');
            const elFar = document.getElementById('val-fk-fs-far');
            if (elHfd) elHfd.textContent = `${fs.hfd.toFixed(2)} m`;
            if (elShots) elShots.textContent = `${fs.recommendedShots} shot${fs.recommendedShots > 1 ? 's' : ''}`;
            if (elFar) elFar.textContent = (fs.farFocus === Infinity) ? '∞ (Infinity)' : `${fs.farFocus.toFixed(2)} m`;
        }

        // 3. Night Exposure
        const neFl = parseFloat(document.getElementById('fk-ne-fl')?.value || '14');
        const neAp = parseFloat(document.getElementById('fk-ne-ap')?.value || '2.8');
        const nePitch = parseFloat(document.getElementById('fk-ne-pitch')?.value || '4.2');
        if (neFl > 0 && neAp > 0) {
            const ne = FieldKitMath.calculateNightExposure(neFl, neAp, nePitch);
            const elNpf = document.getElementById('val-fk-ne-npf');
            const el500 = document.getElementById('val-fk-ne-500');
            const elIso = document.getElementById('val-fk-ne-iso');
            if (elNpf) elNpf.textContent = ne.shutterSpeedStr;
            if (el500) el500.textContent = `${ne.rule500.toFixed(1)}s`;
            if (elIso) elIso.textContent = `ISO ${ne.recommendedISO}`;
        }

        // 4. ND Filter
        const ndBase = parseFloat(document.getElementById('fk-nd-base')?.value || '0.008');
        const ndStops = parseFloat(document.getElementById('fk-nd-stops')?.value || '10');
        if (ndBase > 0) {
            const nd = FieldKitMath.calculateNdFilter(ndBase, ndStops);
            const elRes = document.getElementById('val-fk-nd-result');
            const elBulb = document.getElementById('val-fk-nd-bulb');
            if (elRes) elRes.textContent = nd.formatted;
            if (elBulb) elBulb.textContent = nd.bulbRequired ? '⚠️ Yes (Bulb mode)' : 'No (Normal shutter)';
        }

        // 5. Apparent Size
        const moonFl = parseFloat(document.getElementById('fk-moon-fl')?.value || '400');
        if (moonFl > 0) {
            const app = FieldKitMath.calculateApparentSize(moonFl, 24.0, 0.53);
            const elSize = document.getElementById('val-fk-moon-size');
            const elPct = document.getElementById('val-fk-moon-percent');
            const elReq = document.getElementById('val-fk-moon-req');
            if (elSize) elSize.textContent = `${app.sizeMm.toFixed(2)} mm`;
            if (elPct) elPct.textContent = `${app.percent.toFixed(1)}% frame height`;
            if (elReq) elReq.textContent = `${Math.round(app.reqFocalFor50Percent)} mm`;
        }

        // 6. Distance & Bearing
        const lat2 = parseFloat(document.getElementById('fk-db-lat2')?.value || '21.033');
        const lon2 = parseFloat(document.getElementById('fk-db-lon2')?.value || '105.845');
        if (!isNaN(lat2) && !isNaN(lon2)) {
            const db = FieldKitMath.calculateDistanceBearing(this.location.lat, this.location.lon, lat2, lon2);
            const elDist = document.getElementById('val-fk-db-dist');
            const elBear = document.getElementById('val-fk-db-bearing');
            if (elDist) elDist.textContent = `${db.distKm.toFixed(2)} km (${db.distMiles.toFixed(2)} mi)`;
            if (elBear) elBear.textContent = `${db.bearingDeg.toFixed(1)}° (${db.cardinal})`;
        }
    }

    renderMeteorShowers() {
        const container = document.getElementById('meteor-shower-list');
        if (!container) return;

        const h = Math.floor(this.currentMinuteOfDay / 60);
        const m = this.currentMinuteOfDay % 60;
        const illumFraction = this.moonPhase ? (this.moonPhase.fraction || 0.0) : 0.0;

        const showers = MeteorShowerEngine.calculateAll(
            this.selectedDate,
            h,
            m,
            this.location.utcOffset,
            this.location.lat,
            this.location.lon,
            illumFraction
        );

        container.innerHTML = '';
        showers.forEach(s => {
            const card = document.createElement('div');
            card.style.background = s.isPeakToday
                ? 'rgba(245, 158, 11, 0.15)'
                : (s.isCurrentlyActive ? 'rgba(56, 189, 248, 0.08)' : 'rgba(255, 255, 255, 0.03)');
            card.style.border = s.isPeakToday
                ? '1px solid rgba(245, 158, 11, 0.5)'
                : (s.isCurrentlyActive ? '1px solid rgba(56, 189, 248, 0.3)' : '1px solid var(--border-glass)');
            card.style.borderRadius = 'var(--radius-md)';
            card.style.padding = '12px 14px';
            card.style.display = 'flex';
            card.style.flexDirection = 'column';
            card.style.gap = '6px';

            const t = (k, p) => (this.i18n ? this.i18n.t(k, p) : k);
            const statusBadge = s.isPeakToday
                ? `<span style="background: #f59e0b; color: #000; font-weight: 700; font-size: 0.68rem; padding: 2px 6px; border-radius: 4px;">${t('peakTonight')}</span>`
                : (s.isCurrentlyActive
                    ? `<span style="background: rgba(56, 189, 248, 0.3); color: #38bdf8; font-weight: 700; font-size: 0.68rem; padding: 2px 6px; border-radius: 4px;">${t('active')}</span>`
                    : `<span style="color: var(--text-muted); font-size: 0.68rem;">${t('inactive')}</span>`);

            const horizonBadge = s.isRadiantAboveHorizon
                ? `<span style="color: #4ade80;">${t('aboveHorizon')}</span>`
                : `<span style="color: var(--text-muted);">${t('belowHorizon')}</span>`;

            card.innerHTML = `
                <div style="display: flex; justify-content: space-between; align-items: center;">
                    <div style="font-weight: 700; font-size: 0.9rem;">${s.info.name}</div>
                    ${statusBadge}
                </div>
                <div style="font-size: 0.75rem; color: var(--text-secondary);">
                    ${t('peakTonight').replace('🔥 ', '')}: ${s.info.peakMonth}/${s.info.peakDay} • ${t('peakZhr')}: ${s.info.peakZhr}/hr
                </div>
                <div style="font-size: 0.75rem; font-family: var(--font-mono); color: var(--text-muted); display: flex; justify-content: space-between;">
                    <span>${t('radiant')}: Az ${s.radiantAzimuth.toFixed(0)}° Alt ${s.radiantAltitude.toFixed(0)}°</span>
                    <span>${horizonBadge}</span>
                </div>
                ${s.isCurrentlyActive ? `
                <div style="font-size: 0.78rem; font-weight: 600; color: ${s.isPeakToday ? 'var(--solar-gold)' : 'var(--lunar-cyan)'}; margin-top: 2px;">
                    ${t('estRate', { rate: Math.round(s.estimatedVisibleRate) })}
                </div>` : ''}
            `;
            container.appendChild(card);
        });
    }

    renderComets() {
        const container = document.getElementById('comet-list');
        if (!container) return;

        const h = Math.floor(this.currentMinuteOfDay / 60);
        const m = this.currentMinuteOfDay % 60;
        const comets = CometEngine.calculateAll(
            this.selectedDate,
            h,
            m,
            this.location.utcOffset,
            this.location.lat,
            this.location.lon
        );

        container.innerHTML = '';
        comets.forEach(c => {
            const card = document.createElement('div');
            card.style.background = c.isAboveHorizon ? 'rgba(255, 183, 3, 0.08)' : 'rgba(255, 255, 255, 0.03)';
            card.style.border = c.isAboveHorizon ? '1px solid rgba(255, 183, 3, 0.4)' : '1px solid var(--border-glass)';
            card.style.borderRadius = 'var(--radius-md)';
            card.style.padding = '12px 14px';
            card.style.display = 'flex';
            card.style.flexDirection = 'column';
            card.style.gap = '6px';

            const horizonBadge = c.isAboveHorizon
                ? `<span style="color: #4ade80;">${this.i18n ? this.i18n.t('aboveHorizon') : 'Above Horizon'}</span>`
                : `<span style="color: var(--text-muted);">${this.i18n ? this.i18n.t('belowHorizon') : 'Below Horizon'}</span>`;

            card.innerHTML = `
                <div style="display: flex; justify-content: space-between; align-items: center;">
                    <div style="font-weight: 700; font-size: 0.9rem; color: var(--solar-gold);">${c.info.name}</div>
                    <span style="background: rgba(255, 183, 3, 0.2); color: #ffb703; font-weight: 700; font-size: 0.68rem; padding: 2px 6px; border-radius: 4px;">Mag ${c.info.peakMagnitude}</span>
                </div>
                <div style="font-size: 0.75rem; color: var(--text-secondary);">
                    ${c.info.type} • ${c.info.constellation}
                </div>
                <div style="font-size: 0.75rem; font-family: var(--font-mono); color: var(--text-muted); display: flex; justify-content: space-between;">
                    <span>Az ${c.azimuth.toFixed(0)}° Alt ${c.altitude.toFixed(0)}°</span>
                    <span>${horizonBadge}</span>
                </div>
                <div style="font-size: 0.73rem; color: var(--text-muted); line-height: 1.3; margin-top: 2px;">
                    ${c.info.observabilityWindow} (${c.info.notes})
                </div>
            `;
            container.appendChild(card);
        });
    }

    renderStellars() {
        const container = document.getElementById('stellar-list');
        if (!container) return;

        const h = Math.floor(this.currentMinuteOfDay / 60);
        const m = this.currentMinuteOfDay % 60;
        const stars = StellarEngine.calculateAll(
            this.selectedDate,
            h,
            m,
            this.location.utcOffset,
            this.location.lat,
            this.location.lon
        );

        container.innerHTML = '';
        stars.forEach(s => {
            const card = document.createElement('div');
            card.style.background = s.isAboveHorizon ? 'rgba(56, 189, 248, 0.08)' : 'rgba(255, 255, 255, 0.03)';
            card.style.border = s.isAboveHorizon ? '1px solid rgba(56, 189, 248, 0.35)' : '1px solid var(--border-glass)';
            card.style.borderRadius = 'var(--radius-md)';
            card.style.padding = '12px 14px';
            card.style.display = 'flex';
            card.style.flexDirection = 'column';
            card.style.gap = '6px';

            const horizonBadge = s.isAboveHorizon
                ? `<span style="color: #4ade80;">${this.i18n ? this.i18n.t('aboveHorizon') : 'Above Horizon'}</span>`
                : `<span style="color: var(--text-muted);">${this.i18n ? this.i18n.t('belowHorizon') : 'Below Horizon'}</span>`;

            card.innerHTML = `
                <div style="display: flex; justify-content: space-between; align-items: center;">
                    <div style="font-weight: 700; font-size: 0.9rem; color: #38bdf8;">${s.info.name}</div>
                    <span style="background: rgba(56, 189, 248, 0.2); color: #38bdf8; font-weight: 700; font-size: 0.68rem; padding: 2px 6px; border-radius: 4px;">Mag ${s.info.magnitude}</span>
                </div>
                <div style="font-size: 0.75rem; color: var(--text-secondary);">
                    ${s.info.constellation}
                </div>
                <div style="font-size: 0.75rem; font-family: var(--font-mono); color: var(--text-muted); display: flex; justify-content: space-between;">
                    <span>Az ${s.azimuth.toFixed(0)}° Alt ${s.altitude.toFixed(0)}°</span>
                    <span>${horizonBadge}</span>
                </div>
                <div style="font-size: 0.73rem; color: var(--text-muted); line-height: 1.3; margin-top: 2px;">
                    ${s.info.description}
                </div>
            `;
            container.appendChild(card);
        });
    }

    updateTrimUI() {
        if (!this.arView) return;
        const rawOffset = this.arView.calibrationOffset || 0;
        // Normalized offset between -180 and +180 for user-friendly display
        const dispOffset = Math.round(((rawOffset + 180) % 360 + 360) % 360 - 180);
        const sign = dispOffset > 0 ? '+' : '';
        const offsetStr = `${sign}${dispOffset}°`;

        const trimText = document.getElementById('ar-trim-text');
        if (trimText) trimText.textContent = `🎯 Trim: ${offsetStr}`;

        const calibVal = document.getElementById('calib-value');
        if (calibVal) calibVal.textContent = offsetStr;

        const calibSlider = document.getElementById('compass-calib-slider');
        if (calibSlider && Math.abs(parseFloat(calibSlider.value) - dispOffset) > 0.5) {
            calibSlider.value = dispOffset;
        }

        const sunAz = this.arView.sunPosition ? Math.round(this.arView.sunPosition.azimuth) : '--';
        const btnSunAz = document.getElementById('btn-align-sun-az');
        if (btnSunAz) btnSunAz.textContent = `${sunAz}°`;

        const calibModalSunAz = document.getElementById('calib-modal-sun-az');
        if (calibModalSunAz) calibModalSunAz.textContent = `${sunAz}°`;
    }

    showToast(msg) {
        let toast = document.getElementById('app-toast');
        if (!toast) {
            toast = document.createElement('div');
            toast.id = 'app-toast';
            toast.style.position = 'fixed';
            toast.style.bottom = '84px';
            toast.style.left = '50%';
            toast.style.transform = 'translateX(-50%)';
            toast.style.background = 'rgba(15, 23, 42, 0.95)';
            toast.style.backdropFilter = 'blur(16px)';
            toast.style.webkitBackdropFilter = 'blur(16px)';
            toast.style.border = '1px solid rgba(56, 189, 248, 0.5)';
            toast.style.color = '#ffffff';
            toast.style.padding = '8px 18px';
            toast.style.borderRadius = '9999px';
            toast.style.fontSize = '0.85rem';
            toast.style.fontWeight = '600';
            toast.style.zIndex = '9999';
            toast.style.boxShadow = '0 8px 32px rgba(0,0,0,0.6)';
            toast.style.transition = 'opacity 0.3s ease, transform 0.3s ease';
            toast.style.pointerEvents = 'none';
            document.body.appendChild(toast);
        }
        toast.textContent = msg;
        toast.style.opacity = '1';
        toast.style.transform = 'translateX(-50%) translateY(0)';
        if (this._toastTimer) clearTimeout(this._toastTimer);
        this._toastTimer = setTimeout(() => {
            toast.style.opacity = '0';
            toast.style.transform = 'translateX(-50%) translateY(10px)';
        }, 2500);
    }

    registerServiceWorker() {
        if ('serviceWorker' in navigator && window.location.protocol.startsWith('http')) {
            navigator.serviceWorker.register('sw.js').then(reg => {
                console.log("Service Worker registered successfully for offline ephemeris:", reg.scope);
            }).catch(err => {
                console.warn("Service Worker registration failed:", err);
            });
        }
    }
}

// Bootstrap application on DOM load in browser environment
if (typeof window !== 'undefined') {
    window.addEventListener('DOMContentLoaded', () => {
        window.app = new App();
        window.app.init();
    });
}
