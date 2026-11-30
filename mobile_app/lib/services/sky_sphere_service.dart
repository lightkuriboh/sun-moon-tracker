import 'dart:math' as math;
import 'dart:typed_data';
import 'package:vector_math/vector_math_64.dart';
import '../models/ephemeris_models.dart';

/// Cached 3D spherical ribbon mesh for rendering the 360° Milky Way galactic band
/// accurately across the celestial sphere with zero per-frame trigonometry.
class MilkyWayRibbonMesh {
  final int cols; // lonSteps + 1 (e.g. 61 for 6° steps covering -180°..+180°)
  final int rows; // latBands.length (e.g. 5 for -18°, -9°, 0°, +9°, +18°)
  final Float32List enuX;
  final Float32List enuY;
  final Float32List enuZ;
  final Float32List uNorm;
  final Float32List vNorm;
  final Float32List horizonFade;
  final Vector3 coreENU;
  final List<Vector3> planeCurveENU;

  const MilkyWayRibbonMesh({
    required this.cols,
    required this.rows,
    required this.enuX,
    required this.enuY,
    required this.enuZ,
    required this.uNorm,
    required this.vNorm,
    required this.horizonFade,
    required this.coreENU,
    required this.planeCurveENU,
  });

  /// Builds a full 360° spherical ribbon mesh around the Galactic Equator
  /// from [mw] using an orthonormal Galactic-to-ENU basis (g0, g90, nG).
  /// Matches the 1:1 isotropic 3600×320 panorama (360° × 32° = 10.0 px/deg).
  factory MilkyWayRibbonMesh.fromMilkyWayData(
    MilkyWayData mw, {
    int lonSteps = 72,
    List<double> latBandsDeg = const [16.0, 10.0, 5.0, 0.0, -5.0, -10.0, -16.0],
  }) {
    final g0 = SkySphereService.sphericalToENU(
      mw.corePosition.azimuth,
      mw.corePosition.altitude,
    )..normalize();

    final planeENU = <Vector3>[];
    for (final pt in mw.planePoints) {
      planeENU.add(SkySphereService.sphericalToENU(pt.azimuth, pt.altitude));
    }

    // Find best orthogonal tangent vector g90 along increasing galactic longitude
    Vector3? bestG90;
    double bestPerpLen = -1.0;
    // Direction reference for increasing l: point immediately after l=0° (index 1)
    Vector3? tangentHint;
    if (planeENU.length >= 2) {
      final diff = planeENU[1] - planeENU[0];
      if (diff.length2 > 1e-8) {
        tangentHint = diff.normalized();
      }
    }

    for (final p in planeENU) {
      // Gram-Schmidt orthogonalization against g0
      final proj = p - g0 * p.dot(g0);
      final len = proj.length;
      if (len > bestPerpLen) {
        bestPerpLen = len;
        bestG90 = proj;
      }
    }

    Vector3 g90;
    if (bestG90 != null && bestPerpLen > 1e-4) {
      g90 = bestG90.normalized();
      if (tangentHint != null && g90.dot(tangentHint) < 0.0) {
        g90.negate();
      }
    } else {
      // Fallback orthogonal vector if planePoints is degenerate
      final ref = g0.z.abs() < 0.9 ? Vector3(0, 0, 1) : Vector3(1, 0, 0);
      g90 = ref.cross(g0).normalized();
    }

    final nG = g0.cross(g90).normalized();

    final cols = lonSteps + 1;
    final rows = latBandsDeg.length;
    final total = cols * rows;

    final enuX = Float32List(total);
    final enuY = Float32List(total);
    final enuZ = Float32List(total);
    final uNorm = Float32List(total);
    final vNorm = Float32List(total);
    final horizonFade = Float32List(total);

    final maxLat = latBandsDeg.first.abs().clamp(1.0, 45.0);

    for (int i = 0; i < cols; i++) {
      final u = i / lonSteps; // 0.0 (-180°) .. 0.5 (0° Core) .. 1.0 (+180°)
      final lRad = (u - 0.5) * 2.0 * math.pi;
      final cosL = math.cos(lRad);
      final sinL = math.sin(lRad);

      final eqX = cosL * g0.x + sinL * g90.x;
      final eqY = cosL * g0.y + sinL * g90.y;
      final eqZ = cosL * g0.z + sinL * g90.z;

      for (int j = 0; j < rows; j++) {
        final bDeg = latBandsDeg[j];
        final bRad = bDeg * math.pi / 180.0;
        final cosB = math.cos(bRad);
        final sinB = math.sin(bRad);

        final vx = cosB * eqX + sinB * nG.x;
        final vy = cosB * eqY + sinB * nG.y;
        final vz = cosB * eqZ + sinB * nG.z;

        final idx = i * rows + j;
        enuX[idx] = vx;
        enuY[idx] = vy;
        enuZ[idx] = vz;
        uNorm[idx] = u;
        vNorm[idx] = ((maxLat - bDeg) / (2.0 * maxLat)).clamp(0.0, 1.0);

        // Smoothly attenuate below horizon (vz < 0) so the galaxy doesn't
        // paint brightly over the ground while still hinting where it rises.
        final tH = ((vz + 0.08) / 0.16).clamp(0.0, 1.0);
        final smoothH = tH * tH * (3.0 - 2.0 * tH);
        horizonFade[idx] = 0.14 + 0.86 * smoothH;
      }
    }

    return MilkyWayRibbonMesh(
      cols: cols,
      rows: rows,
      enuX: enuX,
      enuY: enuY,
      enuZ: enuZ,
      uNorm: uNorm,
      vNorm: vNorm,
      horizonFade: horizonFade,
      coreENU: g0,
      planeCurveENU: planeENU,
    );
  }
}

/// Precomputed ENU unit vectors for a constellation to avoid per-frame trig.
class CachedConstellationENU {
  final ConstellationData data;
  final List<Vector3> starENU;
  final Vector3 centerENU;

  CachedConstellationENU(this.data)
      : starENU = data.stars
            .map((s) => SkySphereService.sphericalToENU(s.azimuth, s.altitude))
            .toList(growable: false),
        centerENU = SkySphereService.sphericalToENU(
          data.centerAzimuth,
          data.centerAltitude,
        );
}

/// Represents a labeled hourly marker placed in 3D ENU world space.
class SkySphereMarker {
  final String timeStr;
  final int hour;
  final int minute;
  final bool isAboveHorizon;
  final double azimuth;
  final double altitude;
  final Vector3 enu;

  const SkySphereMarker({
    required this.timeStr,
    required this.hour,
    required this.minute,
    required this.isAboveHorizon,
    required this.azimuth,
    required this.altitude,
    required this.enu,
  });
}

/// Represents an altitude parallel ring placed in 3D ENU world space.
class AltitudeRing {
  final double altitude;
  final List<Vector3> points;

  const AltitudeRing({
    required this.altitude,
    required this.points,
  });
}

/// Represents a cardinal or intercardinal compass direction in 3D ENU space.
class CardinalMarker3D {
  final String label;
  final double azimuth;
  final bool isMajor;
  final Vector3 enu;

  const CardinalMarker3D({
    required this.label,
    required this.azimuth,
    required this.isMajor,
    required this.enu,
  });
}

/// Represents a compass tick along the horizon in 3D ENU space.
class CompassTick3D {
  final double azimuth;
  final bool isMajor;
  final bool is10;
  final Vector3 enu;

  const CompassTick3D({
    required this.azimuth,
    required this.isMajor,
    required this.is10,
    required this.enu,
  });
}

/// Represents a 3D line segment clipped against the camera near plane.
class ClippedSegment3D {
  final Vector3 p1;
  final Vector3 p2;

  const ClippedSegment3D(this.p1, this.p2);
}

/// Near-plane 3D frustum clipper to prevent line wrapping and divide-by-zero.
class FrustumClipper3D {
  static ClippedSegment3D? clipLineSegment(Vector3 p1, Vector3 p2, {double nearZ = 0.05}) {
    final z1 = p1.z;
    final z2 = p2.z;

    if (z1 >= nearZ && z2 >= nearZ) {
      return ClippedSegment3D(p1, p2);
    }
    if (z1 < nearZ && z2 < nearZ) {
      return null;
    }

    final t = (nearZ - z1) / (z2 - z1);
    final clipPt = Vector3(
      p1.x + t * (p2.x - p1.x),
      p1.y + t * (p2.y - p1.y),
      nearZ,
    );

    if (z1 >= nearZ) {
      return ClippedSegment3D(p1, clipPt);
    } else {
      return ClippedSegment3D(clipPt, p2);
    }
  }
}

/// Static World Sky Sphere Geometry & Cache Engine
/// Precomputes 3D unit vectors in topocentric East-North-Up (ENU) coordinates.
class SkySphereService {
  static final SkySphereService _instance = SkySphereService._internal();
  factory SkySphereService() => _instance;

  SkySphereService._internal() {
    _initStaticGrid();
  }

  // Cached Geometry (Arrays of Vector3 unit vectors in ENU frame)
  List<Vector3> sunCurve = <Vector3>[];
  List<Vector3> moonCurve = <Vector3>[];
  List<SkySphereMarker> sunHourlyMarkers = <SkySphereMarker>[];
  List<SkySphereMarker> moonHourlyMarkers = <SkySphereMarker>[];

  // Static Grid & Horizon
  List<Vector3> horizonRing = <Vector3>[];
  List<AltitudeRing> altitudeRings = <AltitudeRing>[];
  List<CardinalMarker3D> cardinalMarkers = <CardinalMarker3D>[];
  List<CompassTick3D> compassTicks = <CompassTick3D>[];

  // Cache lifecycle
  String? _lastEpochKey;
  int _lastBuildTimeMs = 0;

  // Cached Milky Way ribbon mesh & Constellation ENU vectors
  MilkyWayData? _cachedMilkyWaySource;
  MilkyWayRibbonMesh? _cachedMilkyWayMesh;
  List<ConstellationData>? _cachedConstellationsSource;
  List<CachedConstellationENU> _cachedConstellationsENU = const [];

  /// Returns the cached 3D spherical Milky Way ribbon mesh, rebuilding only when [mw] changes.
  MilkyWayRibbonMesh getMilkyWayMesh(MilkyWayData mw) {
    if (!identical(_cachedMilkyWaySource, mw) || _cachedMilkyWayMesh == null) {
      _cachedMilkyWaySource = mw;
      _cachedMilkyWayMesh = MilkyWayRibbonMesh.fromMilkyWayData(mw);
    }
    return _cachedMilkyWayMesh!;
  }

  /// Returns cached ENU vectors for [constellations], rebuilding only when the list changes.
  List<CachedConstellationENU> getConstellationsENU(List<ConstellationData> constellations) {
    if (!identical(_cachedConstellationsSource, constellations)) {
      _cachedConstellationsSource = constellations;
      _cachedConstellationsENU = constellations
          .map((c) => CachedConstellationENU(c))
          .toList(growable: false);
    }
    return _cachedConstellationsENU;
  }

  /// Convert spherical topocentric coordinates (Azimuth, Altitude in degrees)
  /// to a 3D unit vector in East-North-Up (ENU) world coordinates.
  /// +X: East, +Y: True North, +Z: Up (Zenith)
  static Vector3 sphericalToENU(double azimuthDeg, double altitudeDeg) {
    final azRad = azimuthDeg * math.pi / 180.0;
    final altRad = altitudeDeg * math.pi / 180.0;
    final cosAlt = math.cos(altRad);

    return Vector3(
      cosAlt * math.sin(azRad), // East
      cosAlt * math.cos(azRad), // North
      math.sin(altRad),         // Up
    );
  }

  /// Initialize static circles and cardinal ticks in local topocentric frame.
  void _initStaticGrid() {
    // 1. Horizon Ring (Alt = 0°, sampled every 2°)
    horizonRing = <Vector3>[];
    for (int az = 0; az <= 360; az += 2) {
      horizonRing.add(sphericalToENU(az.toDouble() % 360.0, 0.0));
    }

    // 2. Altitude Parallels (+15°, +30°, +45°, +60°, +75°, -15°, -30°)
    const alts = [15.0, 30.0, 45.0, 60.0, 75.0, -15.0, -30.0];
    altitudeRings = alts.map((alt) {
      final ring = <Vector3>[];
      for (int az = 0; az <= 360; az += 3) {
        ring.add(sphericalToENU(az.toDouble() % 360.0, alt));
      }
      return AltitudeRing(altitude: alt, points: ring);
    }).toList();

    // 3. Cardinal & Intercardinal Markers
    final directions = [
      {'l': 'N', 'a': 0.0, 'm': true},
      {'l': 'NE', 'a': 45.0, 'm': false},
      {'l': 'E', 'a': 90.0, 'm': true},
      {'l': 'SE', 'a': 135.0, 'm': false},
      {'l': 'S', 'a': 180.0, 'm': true},
      {'l': 'SW', 'a': 225.0, 'm': false},
      {'l': 'W', 'a': 270.0, 'm': true},
      {'l': 'NW', 'a': 315.0, 'm': false},
    ];

    cardinalMarkers = directions.map((d) {
      final az = d['a'] as double;
      return CardinalMarker3D(
        label: d['l'] as String,
        azimuth: az,
        isMajor: d['m'] as bool,
        enu: sphericalToENU(az, 0.0),
      );
    }).toList();

    // 4. Horizon Compass Ticks every 5°
    compassTicks = <CompassTick3D>[];
    for (int az = 0; az < 360; az += 5) {
      compassTicks.add(CompassTick3D(
        azimuth: az.toDouble(),
        isMajor: az % 30 == 0,
        is10: az % 10 == 0,
        enu: sphericalToENU(az.toDouble(), 0.0),
      ));
    }
  }

  /// Check if cache needs rebuilding based on epoch key or 5-minute timeout.
  bool needsUpdate(String epochKey) {
    if (_lastEpochKey == null || _lastEpochKey != epochKey) return true;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastBuildTimeMs > 300000) return true;
    return false;
  }

  /// Update celestial trajectories from astronomy engine output.
  /// Pre-interpolates paths to smooth curves of ~0.5° - 1.0° resolution.
  void updateTrajectories(
    List<TrajectoryPointData> rawSun,
    List<TrajectoryPointData> rawMoon, {
    String? epochKey,
  }) {
    if (epochKey != null) _lastEpochKey = epochKey;
    _lastBuildTimeMs = DateTime.now().millisecondsSinceEpoch;

    if (rawSun.isNotEmpty) {
      final sunRes = _densifyTrajectory(rawSun);
      sunCurve = sunRes.curve;
      sunHourlyMarkers = sunRes.markers;
    } else {
      sunCurve = <Vector3>[];
      sunHourlyMarkers = <SkySphereMarker>[];
    }

    if (rawMoon.isNotEmpty) {
      final moonRes = _densifyTrajectory(rawMoon);
      moonCurve = moonRes.curve;
      moonHourlyMarkers = moonRes.markers;
    } else {
      moonCurve = <Vector3>[];
      moonHourlyMarkers = <SkySphereMarker>[];
    }
  }

  /// Densify raw sparse trajectory points into a high-density 3D spline on S².
  _DensifiedResult _densifyTrajectory(List<TrajectoryPointData> rawPoints) {
    if (rawPoints.isEmpty) {
      return _DensifiedResult(<Vector3>[], <SkySphereMarker>[]);
    }

    final curve = <Vector3>[];
    final markers = <SkySphereMarker>[];

    for (int i = 0; i < rawPoints.length; ++i) {
      final pt = rawPoints[i];
      final vCurrent = sphericalToENU(pt.azimuth, pt.altitude);

      if (pt.minute == 0 && pt.hour % 2 == 0) {
        markers.add(SkySphereMarker(
          timeStr: pt.timeStr,
          hour: pt.hour,
          minute: pt.minute,
          isAboveHorizon: pt.isAboveHorizon,
          azimuth: pt.azimuth,
          altitude: pt.altitude,
          enu: vCurrent,
        ));
      }

      if (i == 0) {
        curve.add(vCurrent);
        continue;
      }

      final vPrev = curve.last;
      final dot = (vPrev.dot(vCurrent)).clamp(-1.0, 1.0);
      final angleRad = math.acos(dot);
      final angleDeg = angleRad * 180.0 / math.pi;

      const stepDeg = 1.0;
      if (angleDeg > stepDeg) {
        final subSteps = (angleDeg / stepDeg).ceil();
        for (int s = 1; s < subSteps; ++s) {
          final t = s / subSteps;
          final sinTotal = math.sin(angleRad);
          Vector3 vInterp;
          if (sinTotal > 1e-6) {
            final s0 = math.sin((1.0 - t) * angleRad) / sinTotal;
            final s1 = math.sin(t * angleRad) / sinTotal;
            vInterp = (vPrev * s0) + (vCurrent * s1);
          } else {
            vInterp = vPrev + (vCurrent - vPrev) * t;
          }
          vInterp.normalize();
          curve.add(vInterp);
        }
      }

      curve.add(vCurrent);
    }

    return _DensifiedResult(curve, markers);
  }
}

class _DensifiedResult {
  final List<Vector3> curve;
  final List<SkySphereMarker> markers;
  const _DensifiedResult(this.curve, this.markers);
}
