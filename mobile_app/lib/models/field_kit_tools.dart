import 'dart:math' as math;

/// Sensor format specification for photography calculations.
class SensorPreset {
  final String name;
  final double widthMm;
  final double heightMm;

  const SensorPreset({
    required this.name,
    required this.widthMm,
    required this.heightMm,
  });

  double get diagonalMm =>
      math.sqrt(widthMm * widthMm + heightMm * heightMm);

  /// Standard circle of confusion (CoC ≈ diagonal / 1500) in mm.
  double get defaultCocMm => diagonalMm / 1500.0;

  static const List<SensorPreset> presets = [
    SensorPreset(name: 'Full Frame (35mm)', widthMm: 36.0, heightMm: 24.0),
    SensorPreset(name: 'APS-C (Sony / Nikon / Fuji)', widthMm: 23.5, heightMm: 15.6),
    SensorPreset(name: 'APS-C (Canon)', widthMm: 22.3, heightMm: 14.9),
    SensorPreset(name: 'Micro 4/3', widthMm: 17.3, heightMm: 13.0),
    SensorPreset(name: 'Medium Format (Fuji GFX)', widthMm: 43.8, heightMm: 32.9),
    SensorPreset(name: '1-inch (Sony RX100)', widthMm: 13.2, heightMm: 8.8),
    SensorPreset(name: 'Smartphone (1/1.3")', widthMm: 9.8, heightMm: 7.3),
  ];
}

/// Tool 1: FOV (Field of View) Calculator
class FovResult {
  final double horizontalDeg;
  final double verticalDeg;
  final double diagonalDeg;

  const FovResult({
    required this.horizontalDeg,
    required this.verticalDeg,
    required this.diagonalDeg,
  });
}

class FovCalculator {
  static FovResult calculate({
    required double sensorWidthMm,
    required double sensorHeightMm,
    required double focalLengthMm,
  }) {
    if (focalLengthMm <= 0) {
      return const FovResult(horizontalDeg: 0, verticalDeg: 0, diagonalDeg: 0);
    }

    final diagMm = math.sqrt(
      sensorWidthMm * sensorWidthMm + sensorHeightMm * sensorHeightMm,
    );

    final hFov =
        2.0 * math.atan(sensorWidthMm / (2.0 * focalLengthMm)) * (180.0 / math.pi);
    final vFov =
        2.0 * math.atan(sensorHeightMm / (2.0 * focalLengthMm)) * (180.0 / math.pi);
    final dFov =
        2.0 * math.atan(diagMm / (2.0 * focalLengthMm)) * (180.0 / math.pi);

    return FovResult(
      horizontalDeg: hFov,
      verticalDeg: vFov,
      diagonalDeg: dFov,
    );
  }
}

/// Tool 2: Focus Stack & Depth of Field (DOF) Calculator
class FocusStackResult {
  final double hyperfocalDistanceMeters;
  final double nearFocusMeters;
  final double farFocusMeters; // double.infinity if beyond hyperfocal
  final double totalDofMeters;
  final int recommendedShotCount;
  final List<double> shotDistancesMeters;

  const FocusStackResult({
    required this.hyperfocalDistanceMeters,
    required this.nearFocusMeters,
    required this.farFocusMeters,
    required this.totalDofMeters,
    required this.recommendedShotCount,
    required this.shotDistancesMeters,
  });
}

class FocusStackCalculator {
  static FocusStackResult calculate({
    required double focalLengthMm,
    required double apertureFNumber,
    required double nearSubjectDistanceMeters,
    required double farSubjectDistanceMeters,
    double? cocMm,
    double sensorDiagonalMm = 43.27, // Full frame default
  }) {
    final effectiveCoc = cocMm ?? (sensorDiagonalMm / 1500.0);
    final f = focalLengthMm / 1000.0; // convert mm to meters
    final cocM = effectiveCoc / 1000.0;

    // Hyperfocal distance: H = (f^2 / (N * c)) + f
    final hfd = (f * f) / (apertureFNumber * cocM) + f;

    final s = nearSubjectDistanceMeters;
    final dNear = (s * (hfd - f)) / (hfd + s - 2 * f);
    final dFar = (s >= hfd)
        ? double.infinity
        : (s * (hfd - f)) / (hfd - s);

    final totalDof = dFar.isInfinite ? double.infinity : (dFar - dNear);

    // Calculate stacking step intervals
    final shots = <double>[];
    double current = nearSubjectDistanceMeters;
    shots.add(current);

    final maxDistance = farSubjectDistanceMeters.isInfinite
        ? hfd
        : farSubjectDistanceMeters;

    int maxIterations = 50; // Safety cap
    while (current < maxDistance && maxIterations-- > 0) {
      final stepFar = (current >= hfd)
          ? double.infinity
          : (current * (hfd - f)) / (hfd - current);

      if (stepFar.isInfinite || stepFar > maxDistance) {
        if (!shots.contains(maxDistance)) shots.add(maxDistance);
        break;
      }

      // Next shot focus distance with 30% overlap for blending
      final next = current + (stepFar - current) * 0.7;
      if (next <= current) break;
      current = next;
      shots.add(current);
    }

    return FocusStackResult(
      hyperfocalDistanceMeters: hfd,
      nearFocusMeters: dNear,
      farFocusMeters: dFar,
      totalDofMeters: totalDof,
      recommendedShotCount: shots.length,
      shotDistancesMeters: shots,
    );
  }
}

/// Tool 3: Night Sky Exposure Calculator (500 Rule & NPF Rule)
class NightExposureResult {
  final double rule500Seconds;
  final double npfRuleSeconds;
  final String recommendedISO;
  final String recommendedShutterSpeed;

  const NightExposureResult({
    required this.rule500Seconds,
    required this.npfRuleSeconds,
    required this.recommendedISO,
    required this.recommendedShutterSpeed,
  });
}

class NightExposureCalculator {
  static NightExposureResult calculate({
    required double focalLengthMm,
    required double apertureFNumber,
    double pixelPitchMicrons = 4.2, // ~24MP Full Frame
    double declinationDeg = 0.0, // Celestial equator worst-case by default
  }) {
    if (focalLengthMm <= 0) {
      return const NightExposureResult(
        rule500Seconds: 0,
        npfRuleSeconds: 0,
        recommendedISO: '3200',
        recommendedShutterSpeed: '10s',
      );
    }

    // 500 Rule
    final r500 = 500.0 / focalLengthMm;

    // NPF Rule: t = (35 * N + 30 * p) / (f * cos(dec))
    final decRad = declinationDeg.abs() * math.pi / 180.0;
    final cosDec = math.max(0.1, math.cos(decRad));
    final npf =
        (35.0 * apertureFNumber + 30.0 * pixelPitchMicrons) /
        (focalLengthMm * cosDec);

    final recTime = npf.clamp(1.0, 60.0);
    return NightExposureResult(
      rule500Seconds: r500,
      npfRuleSeconds: npf,
      recommendedISO: focalLengthMm < 24 ? '3200 - 6400' : '1600 - 3200',
      recommendedShutterSpeed: '${recTime.toStringAsFixed(1)}s',
    );
  }
}

/// Tool 4: ND Filter Shutter Speed Calculator
class NdFilterResult {
  final double adjustedSeconds;
  final String formattedTime;
  final bool requiresBulbTimer;

  const NdFilterResult({
    required this.adjustedSeconds,
    required this.formattedTime,
    required this.requiresBulbTimer,
  });
}

class NdFilterCalculator {
  static NdFilterResult calculate({
    required double baseShutterSeconds,
    required double totalStops,
  }) {
    final adjusted = baseShutterSeconds * math.pow(2.0, totalStops);

    String formatted;
    if (adjusted < 1.0) {
      final denominator = (1.0 / adjusted).round();
      if (denominator <= 1) {
        formatted = '1.0s';
      } else {
        formatted = '1/${denominator}s';
      }
    } else if (adjusted < 60.0) {
      formatted = '${adjusted.toStringAsFixed(1)}s';
    } else {
      final totalSec = adjusted.round();
      final minutes = totalSec ~/ 60;
      final seconds = totalSec % 60;
      if (seconds == 0) {
        formatted = '${minutes}m';
      } else {
        formatted = '${minutes}m ${seconds}s';
      }
    }

    return NdFilterResult(
      adjustedSeconds: adjusted,
      formattedTime: formatted,
      requiresBulbTimer: adjusted >= 30.0,
    );
  }
}

/// Tool 6: Apparent Moon/Sun Size Calculator
class ApparentSizeResult {
  final double diameterOnSensorMm;
  final double sensorHeightPercent;
  final double requiredFocalLengthFor50PercentFrame;

  const ApparentSizeResult({
    required this.diameterOnSensorMm,
    required this.sensorHeightPercent,
    required this.requiredFocalLengthFor50PercentFrame,
  });
}

class ApparentSizeCalculator {
  static ApparentSizeResult calculate({
    required double focalLengthMm,
    double sensorHeightMm = 24.0, // Full frame 35mm
    double angularDiameterDeg = 0.53, // ~31.8 arcminutes average Moon/Sun
  }) {
    final rad = angularDiameterDeg * math.pi / 180.0;
    final sizeMm = 2.0 * focalLengthMm * math.tan(rad / 2.0);
    final percent = (sizeMm / sensorHeightMm) * 100.0;

    final targetMm = sensorHeightMm * 0.5;
    final reqFocal = targetMm / (2.0 * math.tan(rad / 2.0));

    return ApparentSizeResult(
      diameterOnSensorMm: sizeMm,
      sensorHeightPercent: percent,
      requiredFocalLengthFor50PercentFrame: reqFocal,
    );
  }
}

/// Tool 5: Sun & Terrain Elevation Obstruction Calculator
class SunTerrainResult {
  final bool isSunObstructed;
  final double clearanceAngleDeg;

  const SunTerrainResult({
    required this.isSunObstructed,
    required this.clearanceAngleDeg,
  });
}

class SunTerrainCalculator {
  static SunTerrainResult calculate({
    required double sunAltitudeDeg,
    required double terrainHorizonAngleDeg,
  }) {
    final clearance = sunAltitudeDeg - terrainHorizonAngleDeg;
    return SunTerrainResult(
      isSunObstructed: clearance < 0,
      clearanceAngleDeg: clearance,
    );
  }
}

/// Tool 7: Great Circle Distance and Compass Bearing Calculator
class DistanceBearingResult {
  final double distanceKm;
  final double distanceMiles;
  final double initialBearingDeg;
  final String cardinalDirection;

  const DistanceBearingResult({
    required this.distanceKm,
    required this.distanceMiles,
    required this.initialBearingDeg,
    required this.cardinalDirection,
  });
}

class DistanceBearingCalculator {
  static const double earthRadiusKm = 6371.0;

  static DistanceBearingResult calculate({
    required double lat1,
    required double lon1,
    required double lat2,
    required double lon2,
  }) {
    final phi1 = lat1 * math.pi / 180.0;
    final phi2 = lat2 * math.pi / 180.0;
    final deltaPhi = (lat2 - lat1) * math.pi / 180.0;
    final deltaLambda = (lon2 - lon1) * math.pi / 180.0;

    // Haversine formula with a clamped to [0.0, 1.0] to prevent NaN near antipodes
    final a = (math.sin(deltaPhi / 2.0) * math.sin(deltaPhi / 2.0) +
            math.cos(phi1) *
                math.cos(phi2) *
                math.sin(deltaLambda / 2.0) *
                math.sin(deltaLambda / 2.0))
        .clamp(0.0, 1.0);
    final c = 2.0 * math.atan2(math.sqrt(a), math.sqrt(1.0 - a));
    final distKm = earthRadiusKm * c;
    final distMiles = distKm * 0.621371;

    // Initial bearing
    final y = math.sin(deltaLambda) * math.cos(phi2);
    final x = math.cos(phi1) * math.sin(phi2) -
        math.sin(phi1) * math.cos(phi2) * math.cos(deltaLambda);
    final theta = math.atan2(y, x);
    final bearingDeg = (theta * 180.0 / math.pi + 360.0) % 360.0;

    return DistanceBearingResult(
      distanceKm: distKm,
      distanceMiles: distMiles,
      initialBearingDeg: bearingDeg,
      cardinalDirection: _degToCardinal(bearingDeg),
    );
  }

  static String _degToCardinal(double deg) {
    const directions = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW', 'N'];
    final idx = ((deg + 22.5) / 45.0).floor() % 8;
    return directions[idx];
  }
}
