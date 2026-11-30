import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import '../models/ephemeris_models.dart';
import '../models/constellations_catalog.dart';

// FFI Struct Definitions matching landscape_engine_c.h
final class CCelestialPosition extends ffi.Struct {
  @ffi.Double()
  external double azimuth;
  @ffi.Double()
  external double altitude;
  @ffi.Double()
  external double distance;
  @ffi.Int32()
  external int isAboveHorizon;
}

final class CTimePoint extends ffi.Struct {
  @ffi.Int32()
  external int hour;
  @ffi.Int32()
  external int minute;
  @ffi.Int32()
  external int second;
  @ffi.Double()
  external double timestampUtc;
  @ffi.Int32()
  external int valid;
}

final class CSolarTimes extends ffi.Struct {
  external CTimePoint astronomicalDawn;
  external CTimePoint nauticalDawn;
  external CTimePoint civilDawn;
  external CTimePoint sunrise;
  external CTimePoint goldenHourMorningStart;
  external CTimePoint goldenHourMorningEnd;
  external CTimePoint solarNoon;
  @ffi.Double()
  external double solarNoonAltitude;
  external CTimePoint goldenHourEveningStart;
  external CTimePoint sunset;
  external CTimePoint goldenHourEveningEnd;
  external CTimePoint blueHourEveningStart;
  external CTimePoint blueHourEveningEnd;
  external CTimePoint civilDusk;
  external CTimePoint nauticalDusk;
  external CTimePoint astronomicalDusk;
  @ffi.Double()
  external double dayLengthHours;
}

final class CMoonPhase extends ffi.Struct {
  @ffi.Int32()
  external int phaseType;
  @ffi.Double()
  external double illuminationFraction;
  @ffi.Double()
  external double ageDays;
  @ffi.Double()
  external double daysToFullMoon;
  @ffi.Double()
  external double daysToNewMoon;
}

final class CLunarTimes extends ffi.Struct {
  external CTimePoint moonrise;
  external CTimePoint moonset;
  external CTimePoint transit;
  @ffi.Double()
  external double transitAltitude;
  @ffi.Int32()
  external int alwaysUp;
  @ffi.Int32()
  external int alwaysDown;
}

final class CTrajectoryPoint extends ffi.Struct {
  @ffi.Int32()
  external int hour;
  @ffi.Int32()
  external int minute;
  @ffi.Double()
  external double azimuth;
  @ffi.Double()
  external double altitude;
  @ffi.Int32()
  external int isAboveHorizon;
}

// C function typedefs
typedef NativeCalculateSunPosition = CCelestialPosition Function(
  ffi.Int32, ffi.Int32, ffi.Int32, ffi.Int32, ffi.Int32, ffi.Double, ffi.Double, ffi.Double, ffi.Double
);
typedef DartCalculateSunPosition = CCelestialPosition Function(
  int, int, int, int, int, double, double, double, double
);

typedef NativeCalculateMoonPosition = CCelestialPosition Function(
  ffi.Int32, ffi.Int32, ffi.Int32, ffi.Int32, ffi.Int32, ffi.Double, ffi.Double, ffi.Double, ffi.Double
);
typedef DartCalculateMoonPosition = CCelestialPosition Function(
  int, int, int, int, int, double, double, double, double
);

typedef NativeCalculateSolarTimes = CSolarTimes Function(
  ffi.Int32, ffi.Int32, ffi.Int32, ffi.Double, ffi.Double, ffi.Double
);
typedef DartCalculateSolarTimes = CSolarTimes Function(
  int, int, int, double, double, double
);

typedef NativeCalculateLunarTimes = CLunarTimes Function(
  ffi.Int32, ffi.Int32, ffi.Int32, ffi.Double, ffi.Double, ffi.Double
);
typedef DartCalculateLunarTimes = CLunarTimes Function(
  int, int, int, double, double, double
);

typedef NativeCalculateMoonPhase = CMoonPhase Function(
  ffi.Int32, ffi.Int32, ffi.Int32, ffi.Int32, ffi.Int32, ffi.Double, ffi.Double
);
typedef DartCalculateMoonPhase = CMoonPhase Function(
  int, int, int, int, int, double, double
);

typedef NativeCalculateDeclination = ffi.Double Function(
  ffi.Double, ffi.Double, ffi.Double, ffi.Double
);
typedef DartCalculateDeclination = double Function(
  double, double, double, double
);

class LandscapeEngineBridge {
  static ffi.DynamicLibrary? _dylib;
  static bool _nativeAvailable = false;

  static DartCalculateSunPosition? _calcSun;
  static DartCalculateMoonPosition? _calcMoon;
  static DartCalculateSolarTimes? _calcSolarTimes;
  static DartCalculateLunarTimes? _calcLunarTimes;
  static DartCalculateMoonPhase? _calcMoonPhase;
  static DartCalculateDeclination? _calcDeclination;

  static void initialize() {
    try {
      if (Platform.isAndroid) {
        _dylib = ffi.DynamicLibrary.open('liblandscape_engine.so');
      } else if (Platform.isMacOS) {
        // Look in executable directory or relative path
        final paths = [
          'liblandscape_engine.dylib',
          '../cpp_core/liblandscape_engine.dylib',
          '../../cpp_core/liblandscape_engine.dylib',
        ];
        for (final p in paths) {
          try {
            _dylib = ffi.DynamicLibrary.open(p);
            break;
          } catch (_) {}
        }
      } else if (Platform.isLinux) {
        final paths = [
          'liblandscape_engine.so',
          '../cpp_core/liblandscape_engine.so',
          '../../cpp_core/liblandscape_engine.so',
        ];
        for (final p in paths) {
          try {
            _dylib = ffi.DynamicLibrary.open(p);
            break;
          } catch (_) {}
        }
      }

      if (_dylib != null) {
        _calcSun = _dylib!.lookupFunction<NativeCalculateSunPosition, DartCalculateSunPosition>('landscape_calculate_sun_position');
        _calcMoon = _dylib!.lookupFunction<NativeCalculateMoonPosition, DartCalculateMoonPosition>('landscape_calculate_moon_position');
        _calcSolarTimes = _dylib!.lookupFunction<NativeCalculateSolarTimes, DartCalculateSolarTimes>('landscape_calculate_solar_times');
        _calcLunarTimes = _dylib!.lookupFunction<NativeCalculateLunarTimes, DartCalculateLunarTimes>('landscape_calculate_lunar_times');
        _calcMoonPhase = _dylib!.lookupFunction<NativeCalculateMoonPhase, DartCalculateMoonPhase>('landscape_calculate_moon_phase');
        try {
          _calcDeclination = _dylib!.lookupFunction<NativeCalculateDeclination, DartCalculateDeclination>('landscape_calculate_magnetic_declination');
        } catch (_) {
          _calcDeclination = null;
        }
        _nativeAvailable = true;
      }
    } catch (e) {
      _nativeAvailable = false;
    }
  }

  @visibleForTesting
  static bool get isNativeAvailable => _nativeAvailable;

  @visibleForTesting
  static void setForceFallback(bool forceFallback) {
    _nativeAvailable = !forceFallback && _dylib != null;
  }

  static String _formatTimePoint(CTimePoint tp) {
    if (tp.valid == 0) return "--:--";
    return '${tp.hour.toString().padLeft(2, '0')}:${tp.minute.toString().padLeft(2, '0')}';
  }

  static String _phaseName(int type) {
    switch (type) {
      case 0: return "New Moon";
      case 1: return "Waxing Crescent";
      case 2: return "First Quarter";
      case 3: return "Waxing Gibbous";
      case 4: return "Full Moon";
      case 5: return "Waning Gibbous";
      case 6: return "Third Quarter";
      case 7: return "Waning Crescent";
      default: return "Moon";
    }
  }

  static CelestialPosition calculateSunPosition({
    required DateTime date,
    required int hour,
    required int minute,
    required double utcOffset,
    required double lat,
    required double lon,
  }) {
    if (_nativeAvailable && _calcSun != null) {
      final res = _calcSun!(date.year, date.month, date.day, hour, minute, 0.0, utcOffset, lat, lon);
      return CelestialPosition(
        azimuth: res.azimuth,
        altitude: res.altitude,
        distance: res.distance,
        isAboveHorizon: res.isAboveHorizon != 0,
      );
    }
    // High-precision Dart fallback
    return _dartSunPosition(date, hour, minute, utcOffset, lat, lon);
  }

  static CelestialPosition calculateMoonPosition({
    required DateTime date,
    required int hour,
    required int minute,
    required double utcOffset,
    required double lat,
    required double lon,
  }) {
    if (_nativeAvailable && _calcMoon != null) {
      final res = _calcMoon!(date.year, date.month, date.day, hour, minute, 0.0, utcOffset, lat, lon);
      return CelestialPosition(
        azimuth: res.azimuth,
        altitude: res.altitude,
        distance: res.distance,
        isAboveHorizon: res.isAboveHorizon != 0,
      );
    }
    return _dartMoonPosition(date, hour, minute, utcOffset, lat, lon);
  }

  static SolarTimesData calculateSolarTimes({
    required DateTime date,
    required double utcOffset,
    required double lat,
    required double lon,
  }) {
    if (_nativeAvailable && _calcSolarTimes != null) {
      final st = _calcSolarTimes!(date.year, date.month, date.day, utcOffset, lat, lon);
      return SolarTimesData(
        sunrise: _formatTimePoint(st.sunrise),
        sunset: _formatTimePoint(st.sunset),
        solarNoon: _formatTimePoint(st.solarNoon),
        solarNoonAltitude: (st.solarNoonAltitude * 10).round() / 10.0,
        dayLengthHours: (st.dayLengthHours * 10).round() / 10.0,
        goldenHourMorning: '${_formatTimePoint(st.goldenHourMorningStart)} - ${_formatTimePoint(st.goldenHourMorningEnd)}',
        goldenHourEvening: '${_formatTimePoint(st.goldenHourEveningStart)} - ${_formatTimePoint(st.goldenHourEveningEnd)}',
        blueHourMorning: '${_formatTimePoint(st.civilDawn)} - ${_formatTimePoint(st.goldenHourMorningStart)}',
        blueHourEvening: '${_formatTimePoint(st.blueHourEveningStart)} - ${_formatTimePoint(st.blueHourEveningEnd)}',
        civilDawn: _formatTimePoint(st.civilDawn),
        civilDusk: _formatTimePoint(st.civilDusk),
        nauticalDawn: _formatTimePoint(st.nauticalDawn),
        nauticalDusk: _formatTimePoint(st.nauticalDusk),
        astroDawn: _formatTimePoint(st.astronomicalDawn),
        astroDusk: _formatTimePoint(st.astronomicalDusk),
      );
    }
    return _dartSolarTimes(date, utcOffset, lat, lon);
  }

  static MoonPhaseData calculateMoonPhase({
    required DateTime date,
    required int hour,
    required int minute,
    required double utcOffset,
  }) {
    if (_nativeAvailable && _calcMoonPhase != null) {
      final mp = _calcMoonPhase!(date.year, date.month, date.day, hour, minute, 0.0, utcOffset);
      return MoonPhaseData(
        phaseType: mp.phaseType,
        name: _phaseName(mp.phaseType),
        illuminationFraction: mp.illuminationFraction,
        illuminationPercent: (mp.illuminationFraction * 100).round(),
        ageDays: (mp.ageDays * 10).round() / 10.0,
        daysToFullMoon: (mp.daysToFullMoon * 10).round() / 10.0,
        daysToNewMoon: (mp.daysToNewMoon * 10).round() / 10.0,
      );
    }
    return _dartMoonPhase(date, hour, minute, utcOffset);
  }

  static LunarTimesData calculateLunarTimes({
    required DateTime date,
    required double utcOffset,
    required double lat,
    required double lon,
  }) {
    if (_nativeAvailable && _calcLunarTimes != null) {
      final lt = _calcLunarTimes!(date.year, date.month, date.day, utcOffset, lat, lon);
      return LunarTimesData(
        moonrise: _formatTimePoint(lt.moonrise),
        moonset: _formatTimePoint(lt.moonset),
        transit: _formatTimePoint(lt.transit),
        transitAltitude: (lt.transitAltitude * 10).round() / 10.0,
        alwaysUp: lt.alwaysUp != 0,
        alwaysDown: lt.alwaysDown != 0,
      );
    }
    return _dartLunarTimes(date, utcOffset, lat, lon);
  }

  static List<TrajectoryPointData> calculateSunTrajectory({
    required DateTime date,
    required double utcOffset,
    required double lat,
    required double lon,
    int stepMinutes = 15,
  }) {
    final list = <TrajectoryPointData>[];
    for (int m = 0; m <= 1440; m += stepMinutes) {
      final h = m ~/ 60;
      final min = m % 60;
      final pos = calculateSunPosition(date: date, hour: h, minute: min, utcOffset: utcOffset, lat: lat, lon: lon);
      list.add(TrajectoryPointData(
        hour: h,
        minute: min,
        timeStr: '${h.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}',
        azimuth: pos.azimuth,
        altitude: pos.altitude,
        isAboveHorizon: pos.isAboveHorizon,
      ));
    }
    return list;
  }

  static List<TrajectoryPointData> calculateMoonTrajectory({
    required DateTime date,
    required double utcOffset,
    required double lat,
    required double lon,
    int stepMinutes = 15,
  }) {
    final list = <TrajectoryPointData>[];
    for (int m = 0; m <= 1440; m += stepMinutes) {
      final h = m ~/ 60;
      final min = m % 60;
      final pos = calculateMoonPosition(date: date, hour: h, minute: min, utcOffset: utcOffset, lat: lat, lon: lon);
      list.add(TrajectoryPointData(
        hour: h,
        minute: min,
        timeStr: '${h.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}',
        azimuth: pos.azimuth,
        altitude: pos.altitude,
        isAboveHorizon: pos.isAboveHorizon,
      ));
    }
    return list;
  }

  static MilkyWayData calculateMilkyWay({
    required DateTime date,
    required int hour,
    required int minute,
    required double utcOffset,
    required double lat,
    required double lon,
    int stepDegrees = 5,
  }) {
    final jd = _julianDate(date, hour, minute, utcOffset);

    // 1. Galactic Center (Sagittarius A*): RA = 17h 45.7m (266.4168°), Dec = -29.0078°
    final corePos = _raDecToHorizontal(
      266.4168 * math.pi / 180.0,
      -29.0078 * math.pi / 180.0,
      jd,
      lat,
      lon,
      distance: 26000.0,
    );

    // 2. Galactic Plane Equator (IAU J2000 definition: NGP at RA 192.8595°, Dec 27.1283°, l0 = 33.0°)
    final ngpRa = 192.85948 * math.pi / 180.0;
    final ngpDec = 27.12825 * math.pi / 180.0;
    final l0 = 33.0 * math.pi / 180.0;

    final planePoints = <TrajectoryPointData>[];
    for (int lDeg = 0; lDeg <= 360; lDeg += stepDegrees) {
      final lRad = lDeg * math.pi / 180.0;
      final deltaL = lRad - l0;

      final delta = math.asin(math.cos(ngpDec) * math.sin(deltaL));
      final deltaRa = math.atan2(math.cos(deltaL), -math.sin(ngpDec) * math.sin(deltaL));
      final alpha = (ngpRa + deltaRa) % (2 * math.pi);

      final ptPos = _raDecToHorizontal(alpha, delta, jd, lat, lon);
      planePoints.add(TrajectoryPointData(
        hour: hour,
        minute: minute,
        timeStr: "$lDeg°",
        azimuth: ptPos.azimuth,
        altitude: ptPos.altitude,
        isAboveHorizon: ptPos.isAboveHorizon,
      ));
    }

    return MilkyWayData(
      corePosition: corePos,
      planePoints: planePoints,
      isCoreAboveHorizon: corePos.isAboveHorizon,
    );
  }

  static List<ConstellationData> calculateConstellations({
    required DateTime date,
    required int hour,
    required int minute,
    required double utcOffset,
    required double lat,
    required double lon,
    Set<String>? selectedIds,
  }) {
    final jd = _julianDate(date, hour, minute, utcOffset);
    final results = <ConstellationData>[];

    for (final def in ConstellationCatalog.all) {
      if (selectedIds != null && !selectedIds.contains(def.id)) {
        continue;
      }

      final stars = <ConstellationStar>[];
      double sumE = 0.0;
      double sumN = 0.0;
      double sumU = 0.0;
      bool anyAbove = false;

      for (final sDef in def.stars) {
        final alphaRad = (sDef.raHours * 15.0) * math.pi / 180.0;
        final deltaRad = sDef.decDeg * math.pi / 180.0;
        final pos = _raDecToHorizontal(alphaRad, deltaRad, jd, lat, lon);

        stars.add(ConstellationStar(
          name: sDef.name,
          azimuth: pos.azimuth,
          altitude: pos.altitude,
          magnitude: sDef.magnitude,
          isAboveHorizon: pos.isAboveHorizon,
        ));

        final azR = pos.azimuth * math.pi / 180.0;
        final altR = pos.altitude * math.pi / 180.0;
        final cosAlt = math.cos(altR);
        sumE += cosAlt * math.sin(azR);
        sumN += cosAlt * math.cos(azR);
        sumU += math.sin(altR);
        if (pos.isAboveHorizon) anyAbove = true;
      }

      // Compute true spherical centroid on the celestial sphere to prevent
      // 0°/360° North wraparound errors (e.g. Cassiopeia/Ursa Major jumping South).
      double centerAz = 0.0;
      double centerAlt = 0.0;
      final norm = math.sqrt(sumE * sumE + sumN * sumN + sumU * sumU);
      if (norm > 1e-6) {
        centerAz = (math.atan2(sumE, sumN) * 180.0 / math.pi + 360.0) % 360.0;
        centerAlt = math.asin((sumU / norm).clamp(-1.0, 1.0)) * 180.0 / math.pi;
      }

      results.add(ConstellationData(
        id: def.id,
        name: def.name,
        englishName: def.englishName,
        category: def.category,
        description: def.description,
        stars: stars,
        lines: def.lines,
        centerAzimuth: centerAz,
        centerAltitude: centerAlt,
        isAnyStarAboveHorizon: anyAbove,
      ));
    }

    return results;
  }


  static CelestialPosition _raDecToHorizontal(
    double alphaRad,
    double deltaRad,
    double jd,
    double lat,
    double lon, {
    double distance = 1.0,
  }) {
    final gmst = (280.46061837 + 360.98564736629 * (jd - 2451545.0)) % 360.0;
    final lst = (gmst + lon) * math.pi / 180.0;
    final hourAngle = lst - alphaRad;
    final phi = lat * math.pi / 180.0;
    final sinAlt = math.sin(phi) * math.sin(deltaRad) + math.cos(phi) * math.cos(deltaRad) * math.cos(hourAngle);
    final alt = math.asin(sinAlt.clamp(-1.0, 1.0)) * 180.0 / math.pi;
    final y = -math.cos(deltaRad) * math.sin(hourAngle);
    final x = math.sin(deltaRad) * math.cos(phi) - math.cos(deltaRad) * math.sin(phi) * math.cos(hourAngle);
    double az = (math.atan2(y, x) * 180.0 / math.pi) % 360.0;
    if (az < 0) az += 360.0;
    return CelestialPosition(
      azimuth: az,
      altitude: alt,
      distance: distance,
      isAboveHorizon: alt > 0.0,
    );
  }

  // --- Dart Fallback Algorithms ---
  static double _julianDate(DateTime d, int h, int min, double utcOffset) {
    int y = d.year;
    int m = d.month;
    if (m <= 2) {
      y -= 1;
      m += 12;
    }
    final a = y ~/ 100;
    final b = 2 - a + (a ~/ 4);
    final jd = (365.25 * (y + 4716)).floor() + (30.6001 * (m + 1)).floor() + d.day + b - 1524.5;
    return jd + (h + min / 60.0 - utcOffset) / 24.0;
  }

  static CelestialPosition _dartSunPosition(DateTime d, int h, int min, double utcOffset, double lat, double lon) {
    final jd = _julianDate(d, h, min, utcOffset);
    final t = (jd - 2451545.0) / 36525.0;
    final l0 = (280.46646 + 36000.76983 * t) % 360.0;
    final m = (357.52911 + 35999.05029 * t) % 360.0;
    final mRad = m * math.pi / 180.0;
    final c = 1.914602 * math.sin(mRad) + 0.019993 * math.sin(2 * mRad);
    final sunTrueLon = l0 + c;
    final eps = (23.439291 - 0.0130042 * t) * math.pi / 180.0;
    final lambda = sunTrueLon * math.pi / 180.0;
    final delta = math.asin(math.sin(eps) * math.sin(lambda));
    final alpha = math.atan2(math.cos(eps) * math.sin(lambda), math.cos(lambda));
    final gmst = (280.46061837 + 360.98564736629 * (jd - 2451545.0)) % 360.0;
    final lst = (gmst + lon) * math.pi / 180.0;
    final hourAngle = lst - alpha;
    final phi = lat * math.pi / 180.0;
    final sinAlt = math.sin(phi) * math.sin(delta) + math.cos(phi) * math.cos(delta) * math.cos(hourAngle);
    final alt = math.asin(sinAlt.clamp(-1.0, 1.0)) * 180.0 / math.pi;
    final y = -math.cos(delta) * math.sin(hourAngle);
    final x = math.sin(delta) * math.cos(phi) - math.cos(delta) * math.sin(phi) * math.cos(hourAngle);
    double az = (math.atan2(y, x) * 180.0 / math.pi) % 360.0;
    if (az < 0) az += 360.0;
    final visualAlt = alt + _atmosphericRefraction(alt);
    return CelestialPosition(azimuth: az, altitude: visualAlt, distance: 1.0, isAboveHorizon: visualAlt > -0.833);
  }

  static CelestialPosition _dartMoonPosition(DateTime d, int h, int min, double utcOffset, double lat, double lon) {
    final jd = _julianDate(d, h, min, utcOffset);
    final deltaD = jd - 2451543.5;

    // Orbital elements of the Moon
    final n = (125.1228 - 0.0529538083 * deltaD) % 360.0;
    final i = 5.1454;
    final w = (318.0634 + 0.1643573223 * deltaD) % 360.0;
    final a = 60.2666; // in Earth radii
    final e = 0.054900;
    final mm = (115.3654 + 13.0649929509 * deltaD) % 360.0;

    // Sun elements at same time
    final ws = (282.9404 + 4.70935e-5 * deltaD) % 360.0;
    final ms = (356.0470 + 0.9856002585 * deltaD) % 360.0;
    final ls = (ms + ws) % 360.0;

    final lm = (mm + w + n) % 360.0;
    final dElong = (lm - ls) % 360.0;
    final f = (lm - n) % 360.0;

    final mmRad = mm * math.pi / 180.0;
    double bigE = mm + (180.0 / math.pi) * e * math.sin(mmRad) * (1.0 + e * math.cos(mmRad));
    for (int iter = 0; iter < 3; ++iter) {
      final bigERad = bigE * math.pi / 180.0;
      bigE = bigE - (bigE - (180.0 / math.pi) * e * math.sin(bigERad) - mm) / (1.0 - e * math.cos(bigERad));
    }
    final bigERad = bigE * math.pi / 180.0;

    final xv = a * (math.cos(bigERad) - e);
    final yv = a * (math.sqrt(1.0 - e * e) * math.sin(bigERad));

    final v = math.atan2(yv, xv) * 180.0 / math.pi;
    double r = math.sqrt(xv * xv + yv * yv);

    final vRad = v * math.pi / 180.0;
    final wRad = w * math.pi / 180.0;
    final nRad = n * math.pi / 180.0;
    final iRad = i * math.pi / 180.0;

    final xh = r * (math.cos(nRad) * math.cos(vRad + wRad) - math.sin(nRad) * math.sin(vRad + wRad) * math.cos(iRad));
    final yh = r * (math.sin(nRad) * math.cos(vRad + wRad) + math.cos(nRad) * math.sin(vRad + wRad) * math.cos(iRad));
    final zh = r * (math.sin(vRad + wRad) * math.sin(iRad));

    double lonecl = math.atan2(yh, xh) * 180.0 / math.pi;
    double latecl = math.atan2(zh, math.sqrt(xh * xh + yh * yh)) * 180.0 / math.pi;

    final dRad = dElong * math.pi / 180.0;
    final msRad = ms * math.pi / 180.0;
    final fRad = f * math.pi / 180.0;

    // 10 Major Perturbations (Evection, Variation, Yearly Equation, etc.)
    lonecl += -1.274 * math.sin(mmRad - 2.0 * dRad)
        + 0.658 * math.sin(2.0 * dRad)
        - 0.186 * math.sin(msRad)
        - 0.059 * math.sin(2.0 * mmRad - 2.0 * dRad)
        - 0.057 * math.sin(mmRad - 2.0 * dRad + msRad)
        + 0.053 * math.sin(mmRad + 2.0 * dRad)
        + 0.046 * math.sin(2.0 * dRad - msRad)
        + 0.041 * math.sin(mmRad - msRad)
        - 0.035 * math.sin(dRad)
        - 0.031 * math.sin(mmRad + msRad);

    latecl += -0.173 * math.sin(fRad - 2.0 * dRad)
        - 0.055 * math.sin(mmRad - fRad - 2.0 * dRad)
        - 0.046 * math.sin(mmRad + fRad - 2.0 * dRad)
        + 0.033 * math.sin(fRad + 2.0 * dRad)
        + 0.017 * math.sin(2.0 * mmRad + fRad);

    r += -0.58 * math.cos(mmRad - 2.0 * dRad) - 0.46 * math.cos(2.0 * dRad);

    final loneclRad = lonecl * math.pi / 180.0;
    final lateclRad = latecl * math.pi / 180.0;

    final xg = r * math.cos(lateclRad) * math.cos(loneclRad);
    final yg = r * math.cos(lateclRad) * math.sin(loneclRad);
    final zg = r * math.sin(lateclRad);

    final eps = (23.4393 - 3.563e-7 * deltaD) * math.pi / 180.0;
    final xe = xg;
    final ye = yg * math.cos(eps) - zg * math.sin(eps);
    final ze = yg * math.sin(eps) + zg * math.cos(eps);

    final raDeg = (math.atan2(ye, xe) * 180.0 / math.pi + 360.0) % 360.0;
    final decDeg = math.atan2(ze, math.sqrt(xe * xe + ye * ye)) * 180.0 / math.pi;

    // Topocentric parallax correction matching C++ & JS
    final tCent = (jd - 2451545.0) / 36525.0;
    final gmst = (280.46061837 +
            360.98564736629 * (jd - 2451545.0) +
            0.000387933 * tCent * tCent -
            (tCent * tCent * tCent) / 38710000.0) %
        360.0;
    final lstDeg = (gmst + lon + 360.0) % 360.0;
    final hRad = (lstDeg - raDeg) * math.pi / 180.0;
    final phiRad = lat * math.pi / 180.0;
    final decRad = decDeg * math.pi / 180.0;

    // Exact, singularity-free 3D topocentric parallax correction
    // (valid everywhere including Equator lat=0°, Poles lat=±90°, and H=±90°)
    final sinPi = 1.0 / r;
    final cosDec = math.cos(decRad);
    final sinDec = math.sin(decRad);
    final cosH = math.cos(hRad);
    final sinH = math.sin(hRad);
    final cosPhi = math.cos(phiRad);
    final sinPhi = math.sin(phiRad);

    final xT = cosDec * cosH - sinPi * cosPhi;
    final yT = cosDec * sinH;
    final zT = sinDec - sinPi * sinPhi;
    final topHRad = math.atan2(yT, xT);
    final topDecRad = math.atan2(zT, math.sqrt(xT * xT + yT * yT));

    final sinAlt = math.sin(phiRad) * math.sin(topDecRad) +
        math.cos(phiRad) * math.cos(topDecRad) * math.cos(topHRad);
    final altRad = math.asin(sinAlt.clamp(-1.0, 1.0));
    final altDeg = altRad * 180.0 / math.pi;

    final yAz = -math.cos(topDecRad) * math.sin(topHRad);
    final xAz = math.sin(topDecRad) * math.cos(phiRad) -
        math.cos(topDecRad) * math.sin(phiRad) * math.cos(topHRad);
    double azDeg = (math.atan2(yAz, xAz) * 180.0 / math.pi + 360.0) % 360.0;

    // Atmospheric refraction (Saemundsson with continuous taper over [-2.0°, -0.5°])
    final visualAlt = altDeg + _atmosphericRefraction(altDeg);

    return CelestialPosition(
      azimuth: azDeg,
      altitude: visualAlt,
      distance: r * 6378.137, // Earth radii to km (~384,400 km)
      isAboveHorizon: visualAlt > -0.583,
    );
  }

  static double _atmosphericRefraction(double altDeg) {
    if (altDeg <= -2.0) return 0.0;
    final h = math.max(altDeg, -0.5);
    final rDeg = (1.02 / math.tan((h + 10.3 / (h + 5.11)) * math.pi / 180.0)) / 60.0;
    if (altDeg < -0.5) {
      return rDeg * ((altDeg + 2.0) / 1.5);
    }
    return rDeg;
  }

  static SolarTimesData _dartSolarTimes(DateTime d, double utcOffset, double lat, double lon) {
    final jdNoon = _julianDate(d, 12, 0, 0) - (utcOffset / 24.0);
    final t = (jdNoon - 2451545.0) / 36525.0;
    final l0 = (280.46646 + 36000.76983 * t + 0.0003032 * t * t) % 360.0;
    final m = (357.52911 + 35999.05029 * t - 0.0001537 * t * t) % 360.0;
    final e = 0.016708634 - 0.000042037 * t;
    double yVal = math.tan((23.439291 / 2.0) * math.pi / 180.0);
    yVal *= yVal;

    final mRad = m * math.pi / 180.0;
    final l0Rad = l0 * math.pi / 180.0;

    final eqTimeMin = 4.0 * (180.0 / math.pi) * (yVal * math.sin(2.0 * l0Rad) -
        2.0 * e * math.sin(mRad) +
        4.0 * e * yVal * math.sin(mRad) * math.cos(2.0 * l0Rad) -
        0.5 * yVal * yVal * math.sin(4.0 * l0Rad) -
        1.25 * e * e * math.sin(2.0 * mRad));

    double solarNoonHours = 12.0 - (lon / 15.0) + utcOffset - (eqTimeMin / 60.0);
    solarNoonHours = (solarNoonHours % 24.0 + 24.0) % 24.0;

    final c = (1.914602 - 0.004817 * t) * math.sin(mRad) + 0.019993 * math.sin(2.0 * mRad);
    final lambda = l0 + c;
    final eps = (23.439291 - 0.0130042 * t) * math.pi / 180.0;
    final deltaRad = math.asin(math.sin(eps) * math.sin(lambda * math.pi / 180.0));
    final phiRad = lat * math.pi / 180.0;

    final maxAlt = math.asin((math.sin(phiRad) * math.sin(deltaRad) +
            math.cos(phiRad) * math.cos(deltaRad)).clamp(-1.0, 1.0)) * 180.0 / math.pi;

    String formatHours(double hours) {
      if (hours.isNaN || hours.isInfinite) return "--:--";
      final totalMin = (hours * 60.0).round();
      final normMin = (totalMin % (24 * 60) + (24 * 60)) % (24 * 60);
      final h = normMin ~/ 60;
      final min = normMin % 60;
      return '${h.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
    }

    (double, double)? calcEvent(double targetAltDeg) {
      final h0 = targetAltDeg * math.pi / 180.0;
      final cosH0 = (math.sin(h0) - math.sin(phiRad) * math.sin(deltaRad)) /
          (math.cos(phiRad) * math.cos(deltaRad));
      if (cosH0 > 1.0 || cosH0 < -1.0) return null;
      final h0Deg = math.acos(cosH0.clamp(-1.0, 1.0)) * 180.0 / math.pi;
      final deltaHours = h0Deg / 15.0;
      return (solarNoonHours - deltaHours, solarNoonHours + deltaHours);
    }

    final riseSet = calcEvent(-0.833);
    final goldenM4 = calcEvent(-4.0);
    final goldenP6 = calcEvent(6.0);
    final civil = calcEvent(-6.0);
    final nautical = calcEvent(-12.0);
    final astro = calcEvent(-18.0);

    final sunriseStr = riseSet != null ? formatHours(riseSet.$1) : "--:--";
    final sunsetStr = riseSet != null ? formatHours(riseSet.$2) : "--:--";
    final noonStr = formatHours(solarNoonHours);

    double dayLen = 0.0;
    if (riseSet != null) {
      dayLen = (riseSet.$2 - riseSet.$1) % 24.0;
      if (dayLen < 0) dayLen += 24.0;
    } else {
      dayLen = (maxAlt > -0.833) ? 24.0 : 0.0;
    }

    return SolarTimesData(
      sunrise: sunriseStr,
      sunset: sunsetStr,
      solarNoon: noonStr,
      solarNoonAltitude: (maxAlt * 10).round() / 10.0,
      dayLengthHours: (dayLen * 10).round() / 10.0,
      goldenHourMorning: goldenM4 != null && goldenP6 != null
          ? '${formatHours(goldenM4.$1)} - ${formatHours(goldenP6.$1)}'
          : "--:--",
      goldenHourEvening: goldenP6 != null && goldenM4 != null
          ? '${formatHours(goldenP6.$2)} - ${formatHours(goldenM4.$2)}'
          : "--:--",
      blueHourMorning: civil != null && goldenM4 != null
          ? '${formatHours(civil.$1)} - ${formatHours(goldenM4.$1)}'
          : "--:--",
      blueHourEvening: goldenM4 != null && civil != null
          ? '${formatHours(goldenM4.$2)} - ${formatHours(civil.$2)}'
          : "--:--",
      civilDawn: civil != null ? formatHours(civil.$1) : "--:--",
      civilDusk: civil != null ? formatHours(civil.$2) : "--:--",
      nauticalDawn: nautical != null ? formatHours(nautical.$1) : "--:--",
      nauticalDusk: nautical != null ? formatHours(nautical.$2) : "--:--",
      astroDawn: astro != null ? formatHours(astro.$1) : "--:--",
      astroDusk: astro != null ? formatHours(astro.$2) : "--:--",
    );
  }

  static MoonPhaseData _dartMoonPhase(DateTime d, int h, int min, double utcOffset) {
    final jd = _julianDate(d, h, min, utcOffset);
    final daysSince = jd - 2451549.25972;
    const synodicMonth = 29.530588853;
    final cycle = (daysSince / synodicMonth) - (daysSince / synodicMonth).floor();
    final illum = (1.0 - math.cos(cycle * 2.0 * math.pi)) / 2.0;

    final daysToFull = (cycle < 0.5)
        ? (0.5 - cycle) * synodicMonth
        : (1.5 - cycle) * synodicMonth;
    final daysToNew = (1.0 - cycle) * synodicMonth;

    final phaseIndex = cycle * 8.0;
    int phaseType = 0;
    if (phaseIndex < 0.5 || phaseIndex >= 7.5) {
      phaseType = 0;
    } else if (phaseIndex < 1.5) {
      phaseType = 1;
    } else if (phaseIndex < 2.5) {
      phaseType = 2;
    } else if (phaseIndex < 3.5) {
      phaseType = 3;
    } else if (phaseIndex < 4.5) {
      phaseType = 4;
    } else if (phaseIndex < 5.5) {
      phaseType = 5;
    } else if (phaseIndex < 6.5) {
      phaseType = 6;
    } else {
      phaseType = 7;
    }

    return MoonPhaseData(
      phaseType: phaseType,
      name: _phaseName(phaseType),
      illuminationFraction: illum.clamp(0.0, 1.0),
      illuminationPercent: (illum.clamp(0.0, 1.0) * 100).round(),
      ageDays: ((cycle * synodicMonth) * 10).round() / 10.0,
      daysToFullMoon: (daysToFull * 10).round() / 10.0,
      daysToNewMoon: (daysToNew * 10).round() / 10.0,
    );
  }

  static LunarTimesData _dartLunarTimes(DateTime d, double utcOffset, double lat, double lon) {
    const samples = 48;
    final alts = <double>[];
    final hours = <double>[];
    double maxAlt = -999.0;
    double maxAltHour = 12.0;
    int maxIdx = 0;

    double moonAltAt(double hLocal) {
      final totalMins = hLocal * 60.0;
      final hInt = totalMins.floor() ~/ 60;
      final remMins = totalMins - hInt * 60.0;
      final minInt = remMins.floor();
      final secFrac = (remMins - minInt) / 60.0;
      // Evaluate continuous hour by adjusting utcOffset slightly for sub-minute fractional offset
      return _dartMoonPosition(d, hInt, minInt, utcOffset - secFrac / 60.0, lat, lon).altitude;
    }

    for (int i = 0; i <= samples; ++i) {
      final hFraction = i * (24.0 / samples);
      hours.add(hFraction);
      final alt = moonAltAt(hFraction);
      alts.add(alt);

      if (alt > maxAlt) {
        maxAlt = alt;
        maxAltHour = hFraction;
        maxIdx = i;
      }
    }

    // Parabolic vertex refinement for sub-minute lunar transit accuracy
    if (maxIdx > 0 && maxIdx < samples) {
      final y0 = alts[maxIdx - 1];
      final y1 = alts[maxIdx];
      final y2 = alts[maxIdx + 1];
      final denom = y0 - 2.0 * y1 + y2;
      if (denom.abs() > 1e-9) {
        final delta = 0.5 * (y0 - y2) / denom;
        if (delta >= -1.0 && delta <= 1.0) {
          final refinedH = hours[maxIdx] + delta * (24.0 / samples);
          final refinedAlt = moonAltAt(refinedH);
          if (refinedAlt >= maxAlt) {
            maxAlt = refinedAlt;
            maxAltHour = refinedH;
          }
        }
      }
    }

    const moonHorizon = -0.583;
    double? riseHour;
    double? setHour;

    double refineCrossing(double hLo, double yLo, double hHi, double yHi) {
      double a = hLo, b = hHi, ya = yLo, yb = yHi;
      for (int iter = 0; iter < 6; ++iter) {
        final mid = 0.5 * (a + b);
        final ym = moonAltAt(mid) - moonHorizon;
        if ((ya <= 0.0 && ym <= 0.0) || (ya >= 0.0 && ym >= 0.0)) {
          a = mid;
          ya = ym;
        } else {
          b = mid;
          yb = ym;
        }
      }
      final dy = yb - ya;
      if (dy.abs() > 1e-9) {
        return a + (-ya / dy).clamp(0.0, 1.0) * (b - a);
      }
      return 0.5 * (a + b);
    }

    for (int i = 0; i < samples; ++i) {
      final y1 = alts[i] - moonHorizon;
      final y2 = alts[i + 1] - moonHorizon;

      if (y1 * y2 <= 0.0 && (y1.abs() > 1e-9 || y2.abs() > 1e-9)) {
        final crossH = refineCrossing(hours[i], y1, hours[i + 1], y2);

        if (y1 < 0.0 && y2 >= 0.0 && riseHour == null) {
          riseHour = crossH;
        } else if (y1 >= 0.0 && y2 < 0.0 && setHour == null) {
          setHour = crossH;
        }
      }
    }

    String formatH(double? h) {
      if (h == null) return "--:--";
      final totalMin = (h * 60.0).round();
      final normMin = (totalMin % (24 * 60) + (24 * 60)) % (24 * 60);
      final hr = normMin ~/ 60;
      final mn = normMin % 60;
      return '${hr.toString().padLeft(2, '0')}:${mn.toString().padLeft(2, '0')}';
    }

    return LunarTimesData(
      moonrise: formatH(riseHour),
      moonset: formatH(setHour),
      transit: formatH(maxAltHour),
      transitAltitude: (maxAlt * 10).round() / 10.0,
      alwaysUp: riseHour == null && setHour == null && alts.isNotEmpty && alts[0] > moonHorizon,
      alwaysDown: riseHour == null && setHour == null && alts.isNotEmpty && alts[0] <= moonHorizon,
    );
  }

  /// Computes Earth magnetic declination in degrees (East positive, West negative)
  /// using the full degree-12 NOAA/BGS World Magnetic Model (WMM-2025) on WGS-84.
  static double calculateMagneticDeclination({
    required double lat,
    required double lon,
    DateTime? date,
    double? decimalYear,
    double altitudeKm = 0.0,
  }) {
    if (!lat.isFinite || !lon.isFinite || !altitudeKm.isFinite) return 0.0;
    final double yr;
    if (decimalYear != null && decimalYear.isFinite) {
      yr = decimalYear;
    } else {
      final d = (date ?? DateTime.now()).toUtc();
      final start = DateTime.utc(d.year, 1, 1);
      final next = DateTime.utc(d.year + 1, 1, 1);
      yr = d.year +
          d.difference(start).inMilliseconds /
              next.difference(start).inMilliseconds;
    }

    if (_nativeAvailable && _calcDeclination != null) {
      return _calcDeclination!(lat, lon, yr, altitudeKm);
    }
    return _dartWmm2025Declination(lat, lon, yr, altitudeKm);
  }

  // Official NOAA/BGS WMM-2025 degree-12 Gauss coefficients (public domain)
  // Flat tuples: [n, m, g_nm, h_nm, dg_nm, dh_nm]
  static const List<List<double>> _wmm2025Coeffs = [
    [1,  0, -29351.8,     0.0,  12.0,   0.0],
    [1,  1,  -1410.8,  4545.4,   9.7, -21.5],
    [2,  0,  -2556.6,     0.0, -11.6,   0.0],
    [2,  1,   2951.1, -3133.6,  -5.2, -27.7],
    [2,  2,   1649.3,  -815.1,  -8.0, -12.1],
    [3,  0,   1361.0,     0.0,  -1.3,   0.0],
    [3,  1,  -2404.1,   -56.6,  -4.2,   4.0],
    [3,  2,   1243.8,   237.5,   0.4,  -0.3],
    [3,  3,    453.6,  -549.5, -15.6,  -4.1],
    [4,  0,    895.0,     0.0,  -1.6,   0.0],
    [4,  1,    799.5,   278.6,  -2.4,  -1.1],
    [4,  2,     55.7,  -133.9,  -6.0,   4.1],
    [4,  3,   -281.1,   212.0,   5.6,   1.6],
    [4,  4,     12.1,  -375.6,  -7.0,  -4.4],
    [5,  0,   -233.2,     0.0,   0.6,   0.0],
    [5,  1,    368.9,    45.4,   1.4,  -0.5],
    [5,  2,    187.2,   220.2,   0.0,   2.2],
    [5,  3,   -138.7,  -122.9,   0.6,   0.4],
    [5,  4,   -142.0,    43.0,   2.2,   1.7],
    [5,  5,     20.9,   106.1,   0.9,   1.9],
    [6,  0,     64.4,     0.0,  -0.2,   0.0],
    [6,  1,     63.8,   -18.4,  -0.4,   0.3],
    [6,  2,     76.9,    16.8,   0.9,  -1.6],
    [6,  3,   -115.7,    48.8,   1.2,  -0.4],
    [6,  4,    -40.9,   -59.8,  -0.9,   0.9],
    [6,  5,     14.9,    10.9,   0.3,   0.7],
    [6,  6,    -60.7,    72.7,   0.9,   0.9],
    [7,  0,     79.5,     0.0,   0.0,   0.0],
    [7,  1,    -77.0,   -48.9,  -0.1,   0.6],
    [7,  2,     -8.8,   -14.4,  -0.1,   0.5],
    [7,  3,     59.3,    -1.0,   0.5,  -0.8],
    [7,  4,     15.8,    23.4,  -0.1,   0.0],
    [7,  5,      2.5,    -7.4,  -0.8,  -1.0],
    [7,  6,    -11.1,   -25.1,  -0.8,   0.6],
    [7,  7,     14.2,    -2.3,   0.8,  -0.2],
    [8,  0,     23.2,     0.0,  -0.1,   0.0],
    [8,  1,     10.8,     7.1,   0.2,  -0.2],
    [8,  2,    -17.5,   -12.6,   0.0,   0.5],
    [8,  3,      2.0,    11.4,   0.5,  -0.4],
    [8,  4,    -21.7,    -9.7,  -0.1,   0.4],
    [8,  5,     16.9,    12.7,   0.3,  -0.5],
    [8,  6,     15.0,     0.7,   0.2,  -0.6],
    [8,  7,    -16.8,    -5.2,   0.0,   0.3],
    [8,  8,      0.9,     3.9,   0.2,   0.2],
    [9,  0,      4.6,     0.0,   0.0,   0.0],
    [9,  1,      7.8,   -24.8,  -0.1,  -0.3],
    [9,  2,      3.0,    12.2,   0.1,   0.3],
    [9,  3,     -0.2,     8.3,   0.3,  -0.3],
    [9,  4,     -2.5,    -3.3,  -0.3,   0.3],
    [9,  5,    -13.1,    -5.2,   0.0,   0.2],
    [9,  6,      2.4,     7.2,   0.3,  -0.1],
    [9,  7,      8.6,    -0.6,  -0.1,  -0.2],
    [9,  8,     -8.7,     0.8,   0.1,   0.4],
    [9,  9,    -12.9,    10.0,  -0.1,   0.1],
    [10, 0,     -1.3,     0.0,   0.1,   0.0],
    [10, 1,     -6.4,     3.3,   0.0,   0.0],
    [10, 2,      0.2,     0.0,   0.1,   0.0],
    [10, 3,      2.0,     2.4,   0.1,  -0.2],
    [10, 4,     -1.0,     5.3,   0.0,   0.1],
    [10, 5,     -0.6,    -9.1,  -0.3,  -0.1],
    [10, 6,     -0.9,     0.4,   0.0,   0.1],
    [10, 7,      1.5,    -4.2,  -0.1,   0.0],
    [10, 8,      0.9,    -3.8,  -0.1,  -0.1],
    [10, 9,     -2.7,     0.9,   0.0,   0.2],
    [10, 10,    -3.9,    -9.1,   0.0,   0.0],
    [11, 0,      2.9,     0.0,   0.0,   0.0],
    [11, 1,     -1.5,     0.0,   0.0,   0.0],
    [11, 2,     -2.5,     2.9,   0.0,   0.1],
    [11, 3,      2.4,    -0.6,   0.0,   0.0],
    [11, 4,     -0.6,     0.2,   0.0,   0.1],
    [11, 5,     -0.1,     0.5,  -0.1,   0.0],
    [11, 6,     -0.6,    -0.3,   0.0,   0.0],
    [11, 7,     -0.1,    -1.2,   0.0,   0.1],
    [11, 8,      1.1,    -1.7,  -0.1,   0.0],
    [11, 9,     -1.0,    -2.9,   0.1,   0.0],
    [11, 10,    -0.2,    -1.8,  -0.1,   0.0],
    [11, 11,     2.6,    -2.3,  -0.1,   0.0],
    [12, 0,     -2.0,     0.0,   0.0,   0.0],
    [12, 1,     -0.2,    -1.3,   0.0,   0.0],
    [12, 2,      0.3,     0.7,   0.0,   0.0],
    [12, 3,      1.2,     1.0,   0.0,  -0.1],
    [12, 4,     -1.3,    -1.4,   0.0,   0.1],
    [12, 5,      0.6,     0.0,   0.0,   0.0],
    [12, 6,      0.6,     0.6,   0.1,   0.0],
    [12, 7,      0.5,    -0.1,   0.0,   0.0],
    [12, 8,     -0.1,     0.8,   0.0,   0.0],
    [12, 9,     -0.4,     0.1,   0.0,   0.0],
    [12, 10,    -0.2,    -1.0,  -0.1,   0.0],
    [12, 11,    -1.3,     0.1,   0.0,   0.0],
    [12, 12,    -0.7,     0.2,  -0.1,  -0.1],
  ];

  static double _dartWmm2025Declination(
    double latDeg,
    double lonDeg,
    double decimalYear,
    double altitudeKm,
  ) {
    const maxDeg = 12;
    const aWgs = 6378.137;
    const fWgs = 1.0 / 298.257223563;
    const e2Wgs = fWgs * (2.0 - fWgs);
    const aRef = 6371.2;

    final latClamped = latDeg.clamp(-89.99, 89.99);
    final dt = (decimalYear - 2025.0).clamp(-5.0, 10.0);

    final phi = latClamped * math.pi / 180.0;
    final lam = lonDeg * math.pi / 180.0;
    final sinPhi = math.sin(phi);
    final cosPhi = math.cos(phi);

    final rc = aWgs / math.sqrt(1.0 - e2Wgs * sinPhi * sinPhi);
    final xp = (rc + altitudeKm) * cosPhi;
    final zp = (rc * (1.0 - e2Wgs) + altitudeKm) * sinPhi;
    final r = math.sqrt(xp * xp + zp * zp);
    final sinPhiGc = zp / r;
    final cosPhiGc = xp / r;

    final p = List<List<double>>.generate(
      maxDeg + 1,
      (_) => List<double>.filled(maxDeg + 1, 0.0),
    );
    final dp = List<List<double>>.generate(
      maxDeg + 1,
      (_) => List<double>.filled(maxDeg + 1, 0.0),
    );
    p[0][0] = 1.0;

    for (int n = 1; n <= maxDeg; n++) {
      for (int m = 0; m <= n; m++) {
        if (m == n) {
          p[n][m] = cosPhiGc * p[n - 1][m - 1];
          dp[n][m] = cosPhiGc * dp[n - 1][m - 1] - sinPhiGc * p[n - 1][m - 1];
          if (n > 1) {
            final s = math.sqrt((2 * n - 1) / (2 * n));
            p[n][m] *= s;
            dp[n][m] *= s;
          }
        } else if (m == n - 1) {
          final s = math.sqrt(2 * n - 1);
          p[n][m] = s * sinPhiGc * p[n - 1][m];
          dp[n][m] = s * (sinPhiGc * dp[n - 1][m] + cosPhiGc * p[n - 1][m]);
        } else {
          final denom = ((n - m) * (n + m)).toDouble();
          final k1 = math.sqrt(((2 * n - 1) * (2 * n - 1)) / denom);
          final k2 = math.sqrt(((n - 1 - m) * (n - 1 + m)) / denom);
          p[n][m] = k1 * sinPhiGc * p[n - 1][m] - k2 * p[n - 2][m];
          dp[n][m] = k1 * (sinPhiGc * dp[n - 1][m] + cosPhiGc * p[n - 1][m]) -
              k2 * dp[n - 2][m];
        }
      }
    }

    final cosM = List<double>.filled(maxDeg + 1, 0.0);
    final sinM = List<double>.filled(maxDeg + 1, 0.0);
    cosM[0] = 1.0;
    cosM[1] = math.cos(lam);
    sinM[1] = math.sin(lam);
    for (int m = 2; m <= maxDeg; m++) {
      cosM[m] = cosM[m - 1] * cosM[1] - sinM[m - 1] * sinM[1];
      sinM[m] = sinM[m - 1] * cosM[1] + cosM[m - 1] * sinM[1];
    }

    final ratio = aRef / r;
    final rpow = List<double>.filled(maxDeg + 1, 0.0);
    rpow[0] = ratio * ratio;
    for (int n = 1; n <= maxDeg; n++) {
      rpow[n] = rpow[n - 1] * ratio;
    }

    double bxGc = 0.0;
    double byGc = 0.0;
    double bzGc = 0.0;

    for (final c in _wmm2025Coeffs) {
      final n = c[0].toInt();
      final m = c[1].toInt();
      final gnm = c[2] + dt * c[4];
      final hnm = c[3] + dt * c[5];
      final cTerm = gnm * cosM[m] + hnm * sinM[m];
      final sTerm = gnm * sinM[m] - hnm * cosM[m];
      final rp = rpow[n];

      bxGc -= rp * cTerm * dp[n][m];
      if (cosPhiGc.abs() > 1e-10) {
        byGc += rp * m * sTerm * p[n][m] / cosPhiGc;
      }
      bzGc -= rp * (n + 1) * cTerm * p[n][m];
    }

    final psi = math.atan2(sinPhiGc, cosPhiGc) - phi;
    final bx = bxGc * math.cos(psi) - bzGc * math.sin(psi);
    final by = byGc;

    return math.atan2(by, bx) * 180.0 / math.pi;
  }
}
