import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:geolocator/geolocator.dart';
import 'engine/engine_ffi.dart';
import 'models/ephemeris_models.dart';
import 'models/meteor_shower.dart';
import 'models/comets_catalog.dart';
import 'services/feature_gate_service.dart';
import 'services/sensor_service.dart';
import 'views/ar_camera_view.dart';
import 'views/ephemeris_cards_view.dart';
import 'views/compass_3d_view.dart';
import 'views/timeline_scrubber.dart';
import 'views/constellation_picker_sheet.dart';
import 'views/field_kit_view.dart';
import 'l10n/app_localizations.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  LandscapeEngineBridge.initialize();
  await FeatureGateService().initialize();
  runApp(const LandscapeHelperApp());
}

class LandscapeHelperApp extends StatelessWidget {
  final int? initialTabIndex;
  const LandscapeHelperApp({super.key, this.initialTabIndex});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Stellar Vista',
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF060913),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFFFB703),
          secondary: Color(0xFF38BDF8),
          surface: Color(0xFF0F172A),
        ),
      ),
      home: MainHomeScreen(initialTabIndex: initialTabIndex),
    );
  }
}

class MainHomeScreen extends StatefulWidget {
  final int? initialTabIndex;
  const MainHomeScreen({super.key, this.initialTabIndex});

  @override
  State<MainHomeScreen> createState() => _MainHomeScreenState();
}

class _MainHomeScreenState extends State<MainHomeScreen> {
  int _currentTabIndex = 0;
  DateTime _selectedDate = DateTime.now();
  int _minuteOfDay = DateTime.now().hour * 60 + DateTime.now().minute;
  bool _isLiveTime = true;

  ObserverLocation _location = const ObserverLocation(
    name: "Hanoi, Vietnam",
    latitude: 21.0285,
    longitude: 105.8542,
    utcOffsetHours: 7.0,
  );

  final List<ObserverLocation> _presets = const [
    ObserverLocation(name: "Hanoi, Vietnam", latitude: 21.0285, longitude: 105.8542, utcOffsetHours: 7.0),
    ObserverLocation(name: "Tokyo, Japan (Mt. Fuji)", latitude: 35.3606, longitude: 138.7274, utcOffsetHours: 9.0),
    ObserverLocation(name: "Reykjavik, Iceland", latitude: 64.1466, longitude: -21.9426, utcOffsetHours: 0.0),
    ObserverLocation(name: "London, UK (Greenwich)", latitude: 51.4826, longitude: 0.0077, utcOffsetHours: 1.0),
    ObserverLocation(name: "New York, USA", latitude: 40.7128, longitude: -74.0060, utcOffsetHours: -4.0),
    ObserverLocation(name: "San Francisco, USA", latitude: 37.7749, longitude: -122.4194, utcOffsetHours: -7.0),
    ObserverLocation(name: "Sydney, Australia", latitude: -33.8688, longitude: 151.2093, utcOffsetHours: 10.0),
  ];

  late SolarTimesData _solarTimes;
  late LunarTimesData _lunarTimes;
  late MoonPhaseData _moonPhase;
  late List<TrajectoryPointData> _sunTrajectory;
  late List<TrajectoryPointData> _moonTrajectory;
  late CelestialPosition _currentSunPos;
  late CelestialPosition _currentMoonPos;
  late MilkyWayData _milkyWay;
  late List<ConstellationData> _constellations;
  late List<MeteorShowerPosition> _meteorShowers;
  late List<CometPosition> _comets;
  Set<String> _selectedConstellationIds = {
    'orion',
    'ursa_major',
    'cassiopeia',
    'crux',
    'scorpius',
    'cygnus',
  };
  bool _showSun = true;
  bool _showMoon = true;
  bool _showMilkyWay = true;
  MilkyWayDisplayMode _milkyWayMode = MilkyWayDisplayMode.virtual;
  double _milkyWayOpacity = 0.65;
  bool _showConstellations = true;
  bool _showMeteors = true;
  bool _show3DCompass = true;

  // Lazy ephemeris staleness keys so high-frequency timeline scrubbing skips hidden layers/tabs
  String? _mwEpochKey;
  String? _constEpochKey;
  String? _meteorEpochKey;
  String? _cometEpochKey;

  Timer? _snapshotTimer;

  @override
  void initState() {
    super.initState();
    _currentTabIndex = widget.initialTabIndex ?? (defaultTargetPlatform == TargetPlatform.android ? 2 : 0);
    _recalculateEphemeris();
    SensorService().ensurePermissions();
    // Celestial positions move ~0.25°/min; refresh live position markers every 30s
    _snapshotTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted || !_isLiveTime) return;
      setState(() {
        final now = DateTime.now();
        if (now.year != _selectedDate.year || now.month != _selectedDate.month || now.day != _selectedDate.day) {
          _selectedDate = now;
          _minuteOfDay = now.hour * 60 + now.minute;
          _recalculateEphemeris();
        } else {
          _minuteOfDay = now.hour * 60 + now.minute;
          _updateCurrentTimePos();
        }
      });
    });
  }

  @override
  void dispose() {
    _snapshotTimer?.cancel();
    super.dispose();
  }

  void _recalculateEphemeris() {
    final offset = _location.utcOffsetHours;
    final lat = _location.latitude;
    final lon = _location.longitude;

    // Keep True North compass correction synced with NOAA WMM-2025 for active location/date
    final declination = LandscapeEngineBridge.calculateMagneticDeclination(
      lat: lat,
      lon: lon,
      date: _selectedDate,
    );
    SensorService().setMagneticDeclination(declination);

    _solarTimes = LandscapeEngineBridge.calculateSolarTimes(
      date: _selectedDate,
      utcOffset: offset,
      lat: lat,
      lon: lon,
    );

    _lunarTimes = LandscapeEngineBridge.calculateLunarTimes(
      date: _selectedDate,
      utcOffset: offset,
      lat: lat,
      lon: lon,
    );

    _sunTrajectory = LandscapeEngineBridge.calculateSunTrajectory(
      date: _selectedDate,
      utcOffset: offset,
      lat: lat,
      lon: lon,
      stepMinutes: 15,
    );

    _moonTrajectory = LandscapeEngineBridge.calculateMoonTrajectory(
      date: _selectedDate,
      utcOffset: offset,
      lat: lat,
      lon: lon,
      stepMinutes: 15,
    );

    _updateCurrentTimePos();
  }

  String _currentTimeEpochKey() =>
      '${_selectedDate.year}-${_selectedDate.month}-${_selectedDate.day}:$_minuteOfDay:${_location.latitude.toStringAsFixed(3)}:${_location.longitude.toStringAsFixed(3)}';

  void _updateCurrentTimePos({bool forceAll = false}) {
    final h = _minuteOfDay ~/ 60;
    final min = _minuteOfDay % 60;
    final offset = _location.utcOffsetHours;
    final lat = _location.latitude;
    final lon = _location.longitude;
    final epochKey = _currentTimeEpochKey();

    _currentSunPos = LandscapeEngineBridge.calculateSunPosition(
      date: _selectedDate,
      hour: h,
      minute: min,
      utcOffset: offset,
      lat: lat,
      lon: lon,
    );

    _currentMoonPos = LandscapeEngineBridge.calculateMoonPosition(
      date: _selectedDate,
      hour: h,
      minute: min,
      utcOffset: offset,
      lat: lat,
      lon: lon,
    );

    _moonPhase = LandscapeEngineBridge.calculateMoonPhase(
      date: _selectedDate,
      hour: h,
      minute: min,
      utcOffset: offset,
    );

    final needMw = forceAll || _mwEpochKey == null || (_showMilkyWay && (_currentTabIndex == 0 || _currentTabIndex == 2));
    if (needMw && _mwEpochKey != epochKey) {
      _milkyWay = LandscapeEngineBridge.calculateMilkyWay(
        date: _selectedDate,
        hour: h,
        minute: min,
        utcOffset: offset,
        lat: lat,
        lon: lon,
      );
      _mwEpochKey = epochKey;
    }

    final needConst = forceAll || _constEpochKey == null || _currentTabIndex == 1 || (_showConstellations && (_currentTabIndex == 0 || _currentTabIndex == 2));
    final constKey = '$epochKey:${_selectedConstellationIds.join(",")}';
    if (needConst && _constEpochKey != constKey) {
      _constellations = LandscapeEngineBridge.calculateConstellations(
        date: _selectedDate,
        hour: h,
        minute: min,
        utcOffset: offset,
        lat: lat,
        lon: lon,
        selectedIds: _selectedConstellationIds,
      );
      _constEpochKey = constKey;
    }

    final needMeteors = forceAll || _meteorEpochKey == null || _currentTabIndex == 1 || (_showMeteors && _currentTabIndex == 0);
    if (needMeteors && _meteorEpochKey != epochKey) {
      _meteorShowers = MeteorShowerPosition.calculateAll(
        date: _selectedDate,
        hour: h,
        minute: min,
        utcOffset: offset,
        latitude: lat,
        longitude: lon,
        moonIlluminationFraction: _moonPhase.illuminationFraction,
      );
      _meteorEpochKey = epochKey;
    }

    final needComets = forceAll || _cometEpochKey == null || _currentTabIndex == 1;
    if (needComets && _cometEpochKey != epochKey) {
      _comets = CometPosition.calculateAll(
        date: _selectedDate,
        hour: h,
        minute: min,
        utcOffset: offset,
        latitude: lat,
        longitude: lon,
      );
      _cometEpochKey = epochKey;
    }
  }

  void _openConstellationPicker() async {
    final h = _minuteOfDay ~/ 60;
    final min = _minuteOfDay % 60;
    final allCalculated = LandscapeEngineBridge.calculateConstellations(
      date: _selectedDate,
      hour: h,
      minute: min,
      utcOffset: _location.utcOffsetHours,
      lat: _location.latitude,
      lon: _location.longitude,
    );

    final res = await ConstellationPickerSheet.show(
      context: context,
      currentSelectedIds: _selectedConstellationIds,
      calculatedConstellations: allCalculated,
      onSelectionChanged: (updated) {
        setState(() {
          _selectedConstellationIds = updated;
          _updateCurrentTimePos();
        });
      },
    );

    if (res != null) {
      setState(() {
        _selectedConstellationIds = res;
        _updateCurrentTimePos();
      });
    }
  }

  String _getPhotoTip(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final alt = _currentSunPos.altitude;
    if (alt >= -4.0 && alt <= 6.0) {
      return l10n?.photoTipGoldenHour ?? "✨ Prime Golden Hour: Warm directional amber light with long cinematic shadows.";
    } else if (alt >= -6.0 && alt < -4.0) {
      return l10n?.photoTipBlueHour ?? "🌌 Magic Blue Hour: Vibrant deep indigo sky balancing artificial city lights.";
    } else if (alt >= 20.0) {
      return l10n?.photoTipDaylight ?? "☀️ Overhead Sun: High dynamic range. Use polarizing or ND filters for water & sky.";
    } else {
      return l10n?.photoTipNightAstro ?? "✨ Dark Sky Astrophotography: Deep night skies optimal for Milky Way & star trails.";
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: Color(0xFFFFB703),
              surface: Color(0xFF0F172A),
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _selectedDate = picked;
        _recalculateEphemeris();
      });
    }
  }

  Future<void> _detectGPS() async {
    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
        if (perm == LocationPermission.denied) return;
      }

      final pos = await Geolocator.getCurrentPosition();
      setState(() {
        _location = ObserverLocation(
          name: "📍 GPS (${pos.latitude.toStringAsFixed(2)}°, ${pos.longitude.toStringAsFixed(2)}°)",
          latitude: pos.latitude,
          longitude: pos.longitude,
          utcOffsetHours: DateTime.now().timeZoneOffset.inMinutes / 60.0,
        );
        _recalculateEphemeris();
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("GPS error: $e")),
        );
      }
    }
  }

  DateTime? _lastBackPressTime;

  Future<void> _handleBackPress(BuildContext context) async {
    final now = DateTime.now();
    if (_lastBackPressTime == null || now.difference(_lastBackPressTime!) > const Duration(seconds: 2)) {
      _lastBackPressTime = now;
      final l10n = AppLocalizations.of(context);
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n?.pressBackAgainToExit ?? "Press back again to exit"),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    await SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final h = _minuteOfDay ~/ 60;
    final m = _minuteOfDay % 60;
    final timeStr = '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}${_isLiveTime ? " (LIVE)" : ""}';

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) async {
        if (didPop) return;
        await _handleBackPress(context);
      },
      child: Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B1120),
        title: Row(
          children: [
            const Text("☀️", style: TextStyle(fontSize: 20)),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n?.appTitle ?? "Stellar Vista", style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                Text(
                  _location.name,
                  style: const TextStyle(fontSize: 11, color: Colors.white54),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.my_location, color: Color(0xFF38BDF8), size: 20),
            onPressed: _detectGPS,
            tooltip: "Use GPS",
          ),
          IconButton(
            icon: const Icon(Icons.calendar_month, color: Color(0xFFFFB703), size: 20),
            onPressed: _pickDate,
            tooltip: "Choose Date",
          ),
          PopupMenuButton<ObserverLocation>(
            icon: const Icon(Icons.location_city, color: Colors.white70, size: 20),
            tooltip: "Presets",
            onSelected: (loc) {
              setState(() {
                _location = loc;
                _recalculateEphemeris();
              });
            },
            itemBuilder: (context) {
              return _presets.map((loc) {
                return PopupMenuItem(
                  value: loc,
                  child: Text(loc.name, style: const TextStyle(fontSize: 13)),
                );
              }).toList();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Header Date Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: const Color(0xFF0F172A),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left, size: 18),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () {
                        setState(() {
                          _selectedDate = _selectedDate.subtract(const Duration(days: 1));
                          _recalculateEphemeris();
                        });
                      },
                    ),
                    const SizedBox(width: 8),
                    Text(
                      DateFormat('EEE, MMM d, yyyy').format(_selectedDate),
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.chevron_right, size: 18),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () {
                        setState(() {
                          _selectedDate = _selectedDate.add(const Duration(days: 1));
                          _recalculateEphemeris();
                        });
                      },
                    ),
                  ],
                ),
                TextButton(
                  onPressed: () {
                    setState(() {
                      _selectedDate = DateTime.now();
                      _minuteOfDay = DateTime.now().hour * 60 + DateTime.now().minute;
                      _isLiveTime = true;
                      _recalculateEphemeris();
                    });
                  },
                  child: Text(l10n?.todayBtn ?? "Today", style: const TextStyle(color: Color(0xFFFFB703), fontSize: 12)),
                ),
              ],
            ),
          ),

          // Celestial Trajectory Filter Bar (Avoids overlapping lines)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            color: const Color(0xFF0B1120),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.layers_outlined, size: 14, color: Colors.white54),
                    const SizedBox(width: 6),
                    Text(
                      l10n?.filterBarTitle ?? "Filter:",
                      style: const TextStyle(fontSize: 12, color: Colors.white54, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.only(left: 8),
                    child: Row(
                      children: [
                        _buildFilterPill(
                          label: l10n?.filterBoth ?? "☀️🌙 Both",
                          isSelected: _showSun && _showMoon,
                          activeColor: Colors.white,
                          onTap: () {
                            setState(() {
                              _showSun = true;
                              _showMoon = true;
                            });
                          },
                        ),
                        if (FeatureGateService().isEnabled('sun_tracking')) ...[
                          const SizedBox(width: 6),
                          _buildFilterPill(
                            label: l10n?.filterSun ?? "☀️ Sun",
                            isSelected: _showSun && !_showMoon,
                            activeColor: const Color(0xFFFFB703),
                            onTap: () {
                              setState(() {
                                _showSun = true;
                                _showMoon = false;
                              });
                            },
                          ),
                        ],
                        if (FeatureGateService().isEnabled('moon_tracking')) ...[
                          const SizedBox(width: 6),
                          _buildFilterPill(
                            label: l10n?.filterMoon ?? "🌙 Moon",
                            isSelected: !_showSun && _showMoon,
                            activeColor: const Color(0xFF38BDF8),
                            onTap: () {
                              setState(() {
                                _showSun = false;
                                _showMoon = true;
                              });
                            },
                          ),
                        ],
                        if (FeatureGateService().isEnabled('milky_way')) ...[
                          const SizedBox(width: 6),
                          _buildFilterPill(
                            label: _showMilkyWay
                                ? (_milkyWayMode == MilkyWayDisplayMode.virtual
                                    ? "${l10n?.filterMilkyWay ?? '🌌 Milky Way'} (Virtual)"
                                    : "${l10n?.filterMilkyWay ?? '🌌 Milky Way'} (Line)")
                                : (l10n?.filterMilkyWay ?? "🌌 Milky Way"),
                            isSelected: _showMilkyWay,
                            activeColor: const Color(0xFFA855F7),
                            onTap: () {
                              setState(() {
                                if (!_showMilkyWay) {
                                  _showMilkyWay = true;
                                  _milkyWayMode = MilkyWayDisplayMode.virtual;
                                  _updateCurrentTimePos();
                                } else if (_milkyWayMode == MilkyWayDisplayMode.virtual) {
                                  _milkyWayMode = MilkyWayDisplayMode.line;
                                } else {
                                  _showMilkyWay = false;
                                  _milkyWayMode = MilkyWayDisplayMode.virtual;
                                }
                              });
                            },
                          ),
                          if (_showMilkyWay && _milkyWayMode == MilkyWayDisplayMode.virtual) ...[
                            const SizedBox(width: 4),
                            _buildFilterPill(
                              label: "✨ ${(_milkyWayOpacity * 100).round()}%",
                              isSelected: true,
                              activeColor: const Color(0xFF38BDF8),
                              onTap: () {
                                setState(() {
                                  double next = _milkyWayOpacity + 0.25;
                                  if (next > 1.05) next = 0.35;
                                  _milkyWayOpacity = next;
                                });
                              },
                            ),
                          ],
                        ],
                        if (FeatureGateService().isEnabled('constellations')) ...[
                          const SizedBox(width: 6),
                          _buildFilterPill(
                            label: l10n != null ? l10n.filterStars(_selectedConstellationIds.length) : "✨ Stars (${_selectedConstellationIds.length})",
                            isSelected: _showConstellations,
                            activeColor: const Color(0xFF38BDF8),
                            onTap: () {
                              setState(() {
                                _showConstellations = !_showConstellations;
                                if (_showConstellations) _updateCurrentTimePos();
                              });
                            },
                          ),
                          const SizedBox(width: 4),
                          GestureDetector(
                            onTap: _openConstellationPicker,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xFF1E293B),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.5)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.tune, size: 12, color: Color(0xFF38BDF8)),
                                  const SizedBox(width: 4),
                                  Text(
                                    l10n?.filterChoose ?? "Choose",
                                    style: const TextStyle(
                                      color: Color(0xFF38BDF8),
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                        if (FeatureGateService().isEnabled('meteor_showers')) ...[
                          const SizedBox(width: 6),
                          _buildFilterPill(
                            label: l10n?.filterMeteors ?? "☄️ Meteors",
                            isSelected: _showMeteors,
                            activeColor: const Color(0xFFF59E0B),
                            onTap: () {
                              setState(() {
                                _showMeteors = !_showMeteors;
                                if (_showMeteors) _updateCurrentTimePos();
                              });
                            },
                          ),
                        ],
                        if (_currentTabIndex == 0) ...[
                          const SizedBox(width: 6),
                          _buildFilterPill(
                            label: l10n?.nav3dCompass != null ? "🧭 ${l10n!.nav3dCompass}" : "🧭 3D Compass",
                            isSelected: _show3DCompass,
                            activeColor: const Color(0xFF10B981),
                            onTap: () {
                              setState(() {
                                _show3DCompass = !_show3DCompass;
                              });
                            },
                          ),
                          const SizedBox(width: 6),
                          ValueListenableBuilder<InversionMode>(
                            valueListenable: SensorService().inversionMode,
                            builder: (context, invMode, _) {
                              return ValueListenableBuilder<bool>(
                                valueListenable: SensorService().isUpsideDown,
                                builder: (context, isUpsideDown, _) {
                                  return _buildFilterPill(
                                    label: invMode == InversionMode.auto
                                        ? (isUpsideDown ? "🔄 Auto (Inv)" : "📱 Auto")
                                        : (invMode == InversionMode.inverted
                                            ? "🔄 Inverted"
                                            : "📱 Normal"),
                                    isSelected: isUpsideDown,
                                    activeColor: const Color(0xFF10B981),
                                    onTap: () {
                                      SensorService().cycleInversionMode();
                                    },
                                  );
                                },
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Main View Tabs
          Expanded(
            child: IndexedStack(
              index: _currentTabIndex,
              children: [
                ARCameraView(
                  isActive: _currentTabIndex == 0,
                  sunPosition: _currentSunPos,
                  moonPosition: _currentMoonPos,
                  moonPhase: _moonPhase,
                  sunTrajectory: _sunTrajectory,
                  moonTrajectory: _moonTrajectory,
                  milkyWay: _milkyWay,
                  constellations: _constellations,
                  meteorShowers: _meteorShowers,
                  currentTimeStr: timeStr,
                  currentMinuteOfDay: _minuteOfDay,
                  showSun: _showSun,
                  showMoon: _showMoon,
                  showMilkyWay: _showMilkyWay,
                  showConstellations: _showConstellations,
                  showMeteors: _showMeteors,
                  show3DCompass: _show3DCompass,
                  onToggle3DCompass: (val) {
                    setState(() {
                      _show3DCompass = val;
                    });
                  },
                  onToggleSun: (val) {
                    setState(() {
                      _showSun = val;
                      if (!_showSun && !_showMoon && !_showMilkyWay && !_showConstellations) _showMoon = true;
                    });
                  },
                  onToggleMoon: (val) {
                    setState(() {
                      _showMoon = val;
                      if (!_showSun && !_showMoon && !_showMilkyWay && !_showConstellations) _showSun = true;
                    });
                  },
                  onToggleMilkyWay: (val) {
                    setState(() {
                      _showMilkyWay = val;
                    });
                  },
                  milkyWayMode: _milkyWayMode,
                  milkyWayOpacity: _milkyWayOpacity,
                  onMilkyWayModeChanged: (mode) {
                    setState(() {
                      _milkyWayMode = mode;
                    });
                  },
                  onMilkyWayOpacityChanged: (opacity) {
                    setState(() {
                      _milkyWayOpacity = opacity;
                    });
                  },
                  onToggleConstellations: (val) {
                    setState(() {
                      _showConstellations = val;
                    });
                  },
                  onToggleMeteors: (val) {
                    setState(() {
                      _showMeteors = val;
                    });
                  },
                  onOpenConstellationPicker: _openConstellationPicker,
                ),
                EphemerisCardsView(
                  solarTimes: _solarTimes,
                  lunarTimes: _lunarTimes,
                  moonPhase: _moonPhase,
                  meteorShowers: _meteorShowers,
                  comets: _comets,
                  constellations: _constellations,
                  currentSunPos: _currentSunPos,
                  currentMoonPos: _currentMoonPos,
                ),
                Compass3DView(
                  isActive: _currentTabIndex == 2,
                  sunPosition: _currentSunPos,
                  moonPosition: _currentMoonPos,
                  sunTrajectory: _sunTrajectory,
                  moonTrajectory: _moonTrajectory,
                  milkyWay: _milkyWay,
                  constellations: _constellations,
                  showSun: _showSun,
                  showMoon: _showMoon,
                  showMilkyWay: _showMilkyWay,
                  showConstellations: _showConstellations,
                  onOpenConstellations: _openConstellationPicker,
                ),
                FieldKitView(
                  currentLatitude: _location.latitude,
                  currentLongitude: _location.longitude,
                  currentSunAltitude: _currentSunPos.altitude,
                ),
              ],
            ),
          ),

          // Bottom 24h Timeline Scrubber with quick-jump photographer presets
          TimelineScrubber(
            currentMinute: _minuteOfDay,
            solarTimes: _solarTimes,
            onMinuteChanged: (val) {
              if (val == _minuteOfDay && !_isLiveTime) return;
              setState(() {
                _minuteOfDay = val;
                _isLiveTime = false;
                _updateCurrentTimePos();
              });
            },
            onResetNow: () {
              setState(() {
                _minuteOfDay = DateTime.now().hour * 60 + DateTime.now().minute;
                _isLiveTime = true;
                _updateCurrentTimePos();
              });
            },
            photographyTip: _getPhotoTip(context),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentTabIndex,
        backgroundColor: const Color(0xFF0B1120),
        indicatorColor: const Color(0x33FFB703),
        onDestinationSelected: (idx) {
          setState(() {
            _currentTabIndex = idx;
            _updateCurrentTimePos();
          });
          if (idx == 2) {
            SensorService().ensurePermissions();
          }
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.camera_alt_outlined),
            selectedIcon: const Icon(Icons.camera_alt, color: Color(0xFFFFB703)),
            label: l10n?.navArSky ?? "AR Sky",
          ),
          NavigationDestination(
            icon: const Icon(Icons.wb_twilight_outlined),
            selectedIcon: const Icon(Icons.wb_twilight, color: Color(0xFFFFB703)),
            label: l10n?.navEphemeris ?? "Ephemeris",
          ),
          NavigationDestination(
            icon: const Icon(Icons.explore_outlined),
            selectedIcon: const Icon(Icons.explore, color: Color(0xFFFFB703)),
            label: l10n?.nav3dCompass ?? "3D Compass",
          ),
          NavigationDestination(
            icon: const Icon(Icons.handyman_outlined),
            selectedIcon: const Icon(Icons.handyman, color: Color(0xFFFFB703)),
            label: l10n?.navFieldKit ?? "Field Kit",
          ),
        ],
      ),
    ),
    );
  }

  Widget _buildFilterPill({
    required String label,
    required bool isSelected,
    required Color activeColor,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected ? activeColor.withValues(alpha: 0.22) : const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? activeColor : Colors.white12,
            width: isSelected ? 1.5 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: activeColor.withValues(alpha: 0.25),
                    blurRadius: 6,
                  )
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.white60,
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}
