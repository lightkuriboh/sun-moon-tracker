import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/field_kit_tools.dart';
import '../services/feature_gate_service.dart';
import '../l10n/app_localizations.dart';

/// Field Kit View — 4th Bottom Navigation Tab.
/// Provides a portable toolbox of photography & outdoor utilities.
class FieldKitView extends StatefulWidget {
  final double currentLatitude;
  final double currentLongitude;
  final double currentSunAltitude;

  const FieldKitView({
    super.key,
    this.currentLatitude = 21.0285,
    this.currentLongitude = 105.8542,
    this.currentSunAltitude = 45.0,
  });

  @override
  State<FieldKitView> createState() => _FieldKitViewState();
}

class _FieldKitViewState extends State<FieldKitView> {
  // FOV state
  double _fovFocalLength = 50.0;
  int _fovSensorIndex = 0;

  // Focus Stack state
  double _stackFocalLength = 35.0;
  double _stackAperture = 8.0;
  double _stackNearDistance = 1.0;
  double _stackFarDistance = 10.0;

  // Night Exposure state
  double _nightFocalLength = 14.0;
  double _nightAperture = 2.8;

  // ND Filter state
  double _ndBaseShutter = 1.0 / 125.0;
  double _ndStops = 10.0; // ND1000

  // Moon Size state
  double _moonFocalLength = 200.0;

  // Sun & Terrain state
  double _terrainAngle = 15.0;

  // Distance & Bearing state
  double _targetLat = 21.0333;
  double _targetLon = 105.8500;

  String? _selectedToolId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF060913),
      body: SafeArea(
        child: _selectedToolId == null ? _buildToolGrid() : _buildActiveTool(),
      ),
    );
  }

  Widget _buildToolGrid() {
    final l10n = AppLocalizations.of(context);
    final gate = FeatureGateService();

    final tools = [
      if (gate.isEnabled('fov_calculator'))
        _ToolItem(
          id: 'fov',
          icon: '📐',
          title: l10n?.fovCalcTitle ?? 'FOV Calculator',
          subtitle: l10n?.toolFovSubtitle ?? 'Field of view across focal lengths & sensor sizes',
          color: const Color(0xFF38BDF8),
        ),
      if (gate.isEnabled('focus_stack_calculator'))
        _ToolItem(
          id: 'focus_stack',
          icon: '🔍',
          title: l10n?.focusStackCalcTitle ?? 'Focus Stack Calculator',
          subtitle: l10n?.toolFocusStackSubtitle ?? 'Depth of field, hyperfocal, & step distribution',
          color: const Color(0xFF34D399),
        ),
      if (gate.isEnabled('night_exposure_calculator'))
        _ToolItem(
          id: 'night_exposure',
          icon: '🌟',
          title: l10n?.nightExposureCalcTitle ?? 'Night Sky Exposure',
          subtitle: l10n?.toolNightExposureSubtitle ?? '500 Rule & NPF Rule to avoid star trailing',
          color: const Color(0xFFA855F7),
        ),
      if (gate.isEnabled('nd_filter_calculator'))
        _ToolItem(
          id: 'nd_filter',
          icon: '🔆',
          title: l10n?.ndFilterCalcTitle ?? 'ND Filter Calculator',
          subtitle: l10n?.toolNdFilterSubtitle ?? 'Shutter speed adjustment & bulb exposure timer',
          color: const Color(0xFFFFB703),
        ),
      if (gate.isEnabled('apparent_size_calculator'))
        _ToolItem(
          id: 'apparent_size',
          icon: '📏',
          title: l10n?.apparentSizeCalcTitle ?? 'Moon Size Calculator',
          subtitle: l10n?.toolMoonSizeSubtitle ?? 'Apparent sensor disk diameter & telephoto focal coverage',
          color: const Color(0xFFF43F5E),
        ),
      if (gate.isEnabled('sun_terrain_calculator'))
        _ToolItem(
          id: 'sun_terrain',
          icon: '🏔️',
          title: l10n?.sunTerrainCalcTitle ?? 'Sun & Terrain Elevation',
          subtitle: l10n?.toolSunTerrainSubtitle ?? 'Sun clearing angle over hills & terrain topography',
          color: const Color(0xFFEAB308),
        ),
      if (gate.isEnabled('distance_bearing_calculator'))
        _ToolItem(
          id: 'distance_bearing',
          icon: '🧭',
          title: l10n?.distanceBearingCalcTitle ?? 'Distance & Bearing',
          subtitle: l10n?.toolDistanceBearingSubtitle ?? 'Geodesic line of sight & compass heading to landmarks',
          color: const Color(0xFF06B6D4),
        ),
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            const Text('🧰 ', style: TextStyle(fontSize: 22)),
            Text(
              l10n?.fieldKitTitle ?? 'Field Kit Tools',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        const Text(
          'Photographer & hiker utility tools for field shoots',
          style: TextStyle(color: Colors.white60, fontSize: 13),
        ),
        const SizedBox(height: 16),
        ...tools.map((t) => _buildToolCard(t)),
      ],
    );
  }

  Widget _buildToolCard(_ToolItem tool) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A).withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tool.color.withValues(alpha: 0.3)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: tool.color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Text(tool.icon, style: const TextStyle(fontSize: 22)),
          ),
          title: Text(
            tool.title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: Text(
            tool.subtitle,
            style: const TextStyle(color: Colors.white60, fontSize: 12),
          ),
          trailing: Icon(Icons.arrow_forward_ios, size: 14, color: tool.color),
          onTap: () {
            setState(() {
              _selectedToolId = tool.id;
            });
          },
        ),
      ),
    );
  }

  Widget _buildActiveTool() {
    final l10n = AppLocalizations.of(context);
    Widget content;
    String title;

    switch (_selectedToolId) {
      case 'fov':
        title = '📐 ${l10n?.fovCalcTitle ?? "FOV Calculator"}';
        content = _buildFovTool();
        break;
      case 'focus_stack':
        title = '🔍 ${l10n?.focusStackCalcTitle ?? "Focus Stack Calculator"}';
        content = _buildFocusStackTool();
        break;
      case 'night_exposure':
        title = '🌟 ${l10n?.nightExposureCalcTitle ?? "Night Sky Exposure"}';
        content = _buildNightExposureTool();
        break;
      case 'nd_filter':
        title = '🔆 ${l10n?.ndFilterCalcTitle ?? "ND Filter Calculator"}';
        content = _buildNdFilterTool();
        break;
      case 'apparent_size':
        title = '📏 ${l10n?.apparentSizeCalcTitle ?? "Moon Size Calculator"}';
        content = _buildApparentSizeTool();
        break;
      case 'sun_terrain':
        title = '🏔️ ${l10n?.sunTerrainCalcTitle ?? "Sun & Terrain Elevation"}';
        content = _buildSunTerrainTool();
        break;
      case 'distance_bearing':
        title = '🧭 ${l10n?.distanceBearingCalcTitle ?? "Distance & Bearing"}';
        content = _buildDistanceBearingTool();
        break;
      default:
        title = l10n?.fieldKitTitle ?? 'Field Kit';
        content = const SizedBox();
    }

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          color: const Color(0xFF0F172A),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white70),
                onPressed: () => setState(() => _selectedToolId = null),
              ),
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        Expanded(child: SingleChildScrollView(padding: const EdgeInsets.all(16), child: content)),
      ],
    );
  }

  Widget _buildFovTool() {
    final sensor = SensorPreset.presets[_fovSensorIndex];
    final fov = FovCalculator.calculate(
      sensorWidthMm: sensor.widthMm,
      sensorHeightMm: sensor.heightMm,
      focalLengthMm: _fovFocalLength,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Sensor Format', style: TextStyle(color: Colors.white70)),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF1E293B),
            borderRadius: BorderRadius.circular(8),
          ),
          child: DropdownButton<int>(
            value: _fovSensorIndex,
            isExpanded: true,
            dropdownColor: const Color(0xFF1E293B),
            underline: const SizedBox(),
            items: List.generate(
              SensorPreset.presets.length,
              (i) => DropdownMenuItem(
                value: i,
                child: Text(
                  '${SensorPreset.presets[i].name} (${SensorPreset.presets[i].widthMm}×${SensorPreset.presets[i].heightMm}mm)',
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ),
            ),
            onChanged: (val) {
              if (val != null) setState(() => _fovSensorIndex = val);
            },
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Focal Length', style: TextStyle(color: Colors.white70)),
            Text('${_fovFocalLength.round()} mm', style: const TextStyle(color: Color(0xFF38BDF8), fontWeight: FontWeight.bold)),
          ],
        ),
        Slider(
          value: _fovFocalLength,
          min: 8.0,
          max: 600.0,
          divisions: 592,
          activeColor: const Color(0xFF38BDF8),
          onChanged: (val) => setState(() => _fovFocalLength = val),
        ),
        const SizedBox(height: 16),
        _buildResultBox([
          _ResultRow('Horizontal FOV', '${fov.horizontalDeg.toStringAsFixed(1)}°'),
          _ResultRow('Vertical FOV', '${fov.verticalDeg.toStringAsFixed(1)}°'),
          _ResultRow('Diagonal FOV', '${fov.diagonalDeg.toStringAsFixed(1)}°'),
        ]),
      ],
    );
  }

  Widget _buildFocusStackTool() {
    final result = FocusStackCalculator.calculate(
      focalLengthMm: _stackFocalLength,
      apertureFNumber: _stackAperture,
      nearSubjectDistanceMeters: _stackNearDistance,
      farSubjectDistanceMeters: _stackFarDistance,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Focal Length', style: TextStyle(color: Colors.white70)),
            Text('${_stackFocalLength.round()} mm', style: const TextStyle(color: Color(0xFF34D399), fontWeight: FontWeight.bold)),
          ],
        ),
        Slider(
          value: _stackFocalLength,
          min: 14.0,
          max: 200.0,
          activeColor: const Color(0xFF34D399),
          onChanged: (v) => setState(() => _stackFocalLength = v),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Aperture', style: TextStyle(color: Colors.white70)),
            Text('f/${_stackAperture.toStringAsFixed(1)}', style: const TextStyle(color: Color(0xFF34D399), fontWeight: FontWeight.bold)),
          ],
        ),
        Slider(
          value: _stackAperture,
          min: 1.4,
          max: 22.0,
          activeColor: const Color(0xFF34D399),
          onChanged: (v) => setState(() => _stackAperture = v),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Near Focus Distance', style: TextStyle(color: Colors.white70)),
            Text('${_stackNearDistance.toStringAsFixed(1)} m', style: const TextStyle(color: Color(0xFF34D399), fontWeight: FontWeight.bold)),
          ],
        ),
        Slider(
          value: _stackNearDistance,
          min: 0.3,
          max: 10.0,
          activeColor: const Color(0xFF34D399),
          onChanged: (v) => setState(() => _stackNearDistance = v),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Far Focus Distance', style: TextStyle(color: Colors.white70)),
            Text('${_stackFarDistance.toStringAsFixed(1)} m', style: const TextStyle(color: Color(0xFF34D399), fontWeight: FontWeight.bold)),
          ],
        ),
        Slider(
          value: _stackFarDistance,
          min: 1.0,
          max: 50.0,
          activeColor: const Color(0xFF34D399),
          onChanged: (v) => setState(() => _stackFarDistance = v),
        ),
        const SizedBox(height: 16),
        _buildResultBox([
          _ResultRow('Hyperfocal Distance', '${result.hyperfocalDistanceMeters.toStringAsFixed(2)} m'),
          _ResultRow('Near Depth of Field', '${result.nearFocusMeters.toStringAsFixed(2)} m'),
          _ResultRow('Far Depth of Field', result.farFocusMeters.isInfinite ? '∞ (Infinity)' : '${result.farFocusMeters.toStringAsFixed(2)} m'),
          _ResultRow('Recommended Shots', '${result.recommendedShotCount} shots'),
        ]),
      ],
    );
  }

  Widget _buildNightExposureTool() {
    final result = NightExposureCalculator.calculate(
      focalLengthMm: _nightFocalLength,
      apertureFNumber: _nightAperture,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Focal Length', style: TextStyle(color: Colors.white70)),
            Text('${_nightFocalLength.round()} mm', style: const TextStyle(color: Color(0xFFA855F7), fontWeight: FontWeight.bold)),
          ],
        ),
        Slider(
          value: _nightFocalLength,
          min: 10.0,
          max: 100.0,
          activeColor: const Color(0xFFA855F7),
          onChanged: (v) => setState(() => _nightFocalLength = v),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Aperture', style: TextStyle(color: Colors.white70)),
            Text('f/${_nightAperture.toStringAsFixed(1)}', style: const TextStyle(color: Color(0xFFA855F7), fontWeight: FontWeight.bold)),
          ],
        ),
        Slider(
          value: _nightAperture,
          min: 1.4,
          max: 8.0,
          activeColor: const Color(0xFFA855F7),
          onChanged: (v) => setState(() => _nightAperture = v),
        ),
        const SizedBox(height: 16),
        _buildResultBox([
          _ResultRow('NPF Rule (Pinpoint Stars)', '${result.npfRuleSeconds.toStringAsFixed(1)}s'),
          _ResultRow('500 Rule (Classic)', '${result.rule500Seconds.toStringAsFixed(1)}s'),
          _ResultRow('Recommended ISO', result.recommendedISO),
        ]),
      ],
    );
  }

  Widget _buildNdFilterTool() {
    final result = NdFilterCalculator.calculate(
      baseShutterSeconds: _ndBaseShutter,
      totalStops: _ndStops,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Base Shutter Speed', style: TextStyle(color: Colors.white70)),
            Text('1/${(1.0 / _ndBaseShutter).round()}s', style: const TextStyle(color: Color(0xFFFFB703), fontWeight: FontWeight.bold)),
          ],
        ),
        Slider(
          value: _ndBaseShutter,
          min: 1.0 / 4000.0,
          max: 1.0 / 2.0,
          activeColor: const Color(0xFFFFB703),
          onChanged: (v) => setState(() => _ndBaseShutter = v),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('ND Filter Strength', style: TextStyle(color: Colors.white70)),
            Text('${_ndStops.round()} Stops (ND${math.pow(2, _ndStops.round())})', style: const TextStyle(color: Color(0xFFFFB703), fontWeight: FontWeight.bold)),
          ],
        ),
        Slider(
          value: _ndStops,
          min: 1.0,
          max: 16.0,
          divisions: 15,
          activeColor: const Color(0xFFFFB703),
          onChanged: (v) => setState(() => _ndStops = v),
        ),
        const SizedBox(height: 16),
        _buildResultBox([
          _ResultRow('Adjusted Exposure Time', result.formattedTime),
          _ResultRow('Mode Required', result.requiresBulbTimer ? 'Bulb Mode (Timer)' : 'Standard Camera Shutter'),
        ]),
      ],
    );
  }

  Widget _buildApparentSizeTool() {
    final result = ApparentSizeCalculator.calculate(
      focalLengthMm: _moonFocalLength,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Focal Length', style: TextStyle(color: Colors.white70)),
            Text('${_moonFocalLength.round()} mm', style: const TextStyle(color: Color(0xFFF43F5E), fontWeight: FontWeight.bold)),
          ],
        ),
        Slider(
          value: _moonFocalLength,
          min: 50.0,
          max: 1200.0,
          activeColor: const Color(0xFFF43F5E),
          onChanged: (v) => setState(() => _moonFocalLength = v),
        ),
        const SizedBox(height: 16),
        _buildResultBox([
          _ResultRow('Moon Diameter on Sensor', '${result.diameterOnSensorMm.toStringAsFixed(2)} mm'),
          _ResultRow('Frame Coverage', '${result.sensorHeightPercent.toStringAsFixed(1)}% of height'),
          _ResultRow('Focal Length for 50% Frame', '${result.requiredFocalLengthFor50PercentFrame.round()} mm'),
        ]),
      ],
    );
  }

  Widget _buildSunTerrainTool() {
    final result = SunTerrainCalculator.calculate(
      sunAltitudeDeg: widget.currentSunAltitude,
      terrainHorizonAngleDeg: _terrainAngle,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Terrain Ridgeline Angle', style: TextStyle(color: Colors.white70)),
            Text('${_terrainAngle.round()}°', style: const TextStyle(color: Color(0xFFEAB308), fontWeight: FontWeight.bold)),
          ],
        ),
        Slider(
          value: _terrainAngle,
          min: 0.0,
          max: 60.0,
          activeColor: const Color(0xFFEAB308),
          onChanged: (v) => setState(() => _terrainAngle = v),
        ),
        const SizedBox(height: 16),
        _buildResultBox([
          _ResultRow('Current Sun Altitude', '${widget.currentSunAltitude.toStringAsFixed(1)}°'),
          _ResultRow('Ridgeline Obstruction', result.isSunObstructed ? '⛰️ Sun Hidden Behind Terrain' : '☀️ Sun Clear & Shining'),
          _ResultRow('Clearance Margin', '${result.clearanceAngleDeg.toStringAsFixed(1)}°'),
        ]),
      ],
    );
  }

  Widget _buildDistanceBearingTool() {
    final result = DistanceBearingCalculator.calculate(
      lat1: widget.currentLatitude,
      lon1: widget.currentLongitude,
      lat2: _targetLat,
      lon2: _targetLon,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Target Latitude', style: TextStyle(color: Colors.white70)),
            Text(_targetLat.toStringAsFixed(4), style: const TextStyle(color: Color(0xFF06B6D4), fontWeight: FontWeight.bold)),
          ],
        ),
        Slider(
          value: _targetLat,
          min: -90.0,
          max: 90.0,
          activeColor: const Color(0xFF06B6D4),
          onChanged: (v) => setState(() => _targetLat = v),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Target Longitude', style: TextStyle(color: Colors.white70)),
            Text(_targetLon.toStringAsFixed(4), style: const TextStyle(color: Color(0xFF06B6D4), fontWeight: FontWeight.bold)),
          ],
        ),
        Slider(
          value: _targetLon,
          min: -180.0,
          max: 180.0,
          activeColor: const Color(0xFF06B6D4),
          onChanged: (v) => setState(() => _targetLon = v),
        ),
        const SizedBox(height: 16),
        _buildResultBox([
          _ResultRow('Great Circle Distance', '${result.distanceKm.toStringAsFixed(1)} km (${result.distanceMiles.toStringAsFixed(1)} miles)'),
          _ResultRow('Initial Bearing', '${result.initialBearingDeg.toStringAsFixed(1)}° (${result.cardinalDirection})'),
        ]),
      ],
    );
  }

  Widget _buildResultBox(List<_ResultRow> rows) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B).withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'CALCULATION RESULTS',
            style: TextStyle(
              color: Colors.white54,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.0,
            ),
          ),
          const Divider(color: Colors.white12, height: 16),
          ...rows.map(
            (r) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(r.label, style: const TextStyle(color: Colors.white70, fontSize: 13)),
                  Text(
                    r.value,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ToolItem {
  final String id;
  final String icon;
  final String title;
  final String subtitle;
  final Color color;

  const _ToolItem({
    required this.id,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
  });
}

class _ResultRow {
  final String label;
  final String value;
  const _ResultRow(this.label, this.value);
}
