import 'dart:math' as math;

/// Static definition of a meteor shower.
class MeteorShowerInfo {
  final String id;
  final String name;
  final double radiantRaDeg; // Right Ascension in degrees (J2000)
  final double radiantDecDeg; // Declination in degrees (J2000)
  final double peakZhr; // Zenithal Hourly Rate at peak
  final int peakMonth;
  final int peakDay;
  final int activeStartMonth;
  final int activeStartDay;
  final int activeEndMonth;
  final int activeEndDay;
  final String parentBody;

  const MeteorShowerInfo({
    required this.id,
    required this.name,
    required this.radiantRaDeg,
    required this.radiantDecDeg,
    required this.peakZhr,
    required this.peakMonth,
    required this.peakDay,
    required this.activeStartMonth,
    required this.activeStartDay,
    required this.activeEndMonth,
    required this.activeEndDay,
    required this.parentBody,
  });

  /// 12 Major Annual Meteor Showers (Embedded Offline Catalog)
  static const List<MeteorShowerInfo> majorShowers = [
    MeteorShowerInfo(
      id: 'quadrantids',
      name: 'Quadrantids',
      radiantRaDeg: 229.5, // 15h 18m
      radiantDecDeg: 49.7,
      peakZhr: 120,
      peakMonth: 1,
      peakDay: 4,
      activeStartMonth: 12,
      activeStartDay: 28,
      activeEndMonth: 1,
      activeEndDay: 12,
      parentBody: '2003 EH1 (Asteroid)',
    ),
    MeteorShowerInfo(
      id: 'lyrids',
      name: 'Lyrids',
      radiantRaDeg: 271.0, // 18h 04m
      radiantDecDeg: 33.3,
      peakZhr: 18,
      peakMonth: 4,
      peakDay: 22,
      activeStartMonth: 4,
      activeStartDay: 14,
      activeEndMonth: 4,
      activeEndDay: 30,
      parentBody: 'C/1861 G1 Thatcher',
    ),
    MeteorShowerInfo(
      id: 'eta_aquariids',
      name: 'Eta Aquariids',
      radiantRaDeg: 338.0, // 22h 32m
      radiantDecDeg: -1.0,
      peakZhr: 50,
      peakMonth: 5,
      peakDay: 6,
      activeStartMonth: 4,
      activeStartDay: 19,
      activeEndMonth: 5,
      activeEndDay: 28,
      parentBody: '1P/Halley',
    ),
    MeteorShowerInfo(
      id: 'delta_aquariids',
      name: 'Southern Delta Aquariids',
      radiantRaDeg: 340.0, // 22h 40m
      radiantDecDeg: -16.3,
      peakZhr: 25,
      peakMonth: 7,
      peakDay: 30,
      activeStartMonth: 7,
      activeStartDay: 12,
      activeEndMonth: 8,
      activeEndDay: 23,
      parentBody: '96P/Machholz',
    ),
    MeteorShowerInfo(
      id: 'perseids',
      name: 'Perseids',
      radiantRaDeg: 48.25, // 03h 13m
      radiantDecDeg: 58.0,
      peakZhr: 100,
      peakMonth: 8,
      peakDay: 13,
      activeStartMonth: 7,
      activeStartDay: 17,
      activeEndMonth: 8,
      activeEndDay: 24,
      parentBody: '109P/Swift-Tuttle',
    ),
    MeteorShowerInfo(
      id: 'draconids',
      name: 'Draconids',
      radiantRaDeg: 262.0, // 17h 28m
      radiantDecDeg: 54.0,
      peakZhr: 10,
      peakMonth: 10,
      peakDay: 8,
      activeStartMonth: 10,
      activeStartDay: 6,
      activeEndMonth: 10,
      activeEndDay: 10,
      parentBody: '21P/Giacobini-Zinner',
    ),
    MeteorShowerInfo(
      id: 'orionids',
      name: 'Orionids',
      radiantRaDeg: 95.0, // 06h 20m
      radiantDecDeg: 15.6,
      peakZhr: 20,
      peakMonth: 10,
      peakDay: 21,
      activeStartMonth: 10,
      activeStartDay: 2,
      activeEndMonth: 11,
      activeEndDay: 7,
      parentBody: '1P/Halley',
    ),
    MeteorShowerInfo(
      id: 'taurids_south',
      name: 'Southern Taurids',
      radiantRaDeg: 52.0, // 03h 28m
      radiantDecDeg: 14.0,
      peakZhr: 5,
      peakMonth: 11,
      peakDay: 5,
      activeStartMonth: 9,
      activeStartDay: 10,
      activeEndMonth: 11,
      activeEndDay: 20,
      parentBody: '2P/Encke',
    ),
    MeteorShowerInfo(
      id: 'taurids_north',
      name: 'Northern Taurids',
      radiantRaDeg: 58.0, // 03h 52m
      radiantDecDeg: 22.0,
      peakZhr: 5,
      peakMonth: 11,
      peakDay: 12,
      activeStartMonth: 10,
      activeStartDay: 20,
      activeEndMonth: 12,
      activeEndDay: 10,
      parentBody: '2P/Encke',
    ),
    MeteorShowerInfo(
      id: 'leonids',
      name: 'Leonids',
      radiantRaDeg: 153.0, // 10h 12m
      radiantDecDeg: 21.6,
      peakZhr: 15,
      peakMonth: 11,
      peakDay: 17,
      activeStartMonth: 11,
      activeStartDay: 6,
      activeEndMonth: 11,
      activeEndDay: 30,
      parentBody: '55P/Tempel-Tuttle',
    ),
    MeteorShowerInfo(
      id: 'geminids',
      name: 'Geminids',
      radiantRaDeg: 112.0, // 07h 28m
      radiantDecDeg: 32.2,
      peakZhr: 150,
      peakMonth: 12,
      peakDay: 14,
      activeStartMonth: 12,
      activeStartDay: 4,
      activeEndMonth: 12,
      activeEndDay: 17,
      parentBody: '3200 Phaethon',
    ),
    MeteorShowerInfo(
      id: 'ursids',
      name: 'Ursids',
      radiantRaDeg: 217.0, // 14h 28m
      radiantDecDeg: 75.9,
      peakZhr: 10,
      peakMonth: 12,
      peakDay: 22,
      activeStartMonth: 12,
      activeStartDay: 17,
      activeEndMonth: 12,
      activeEndDay: 26,
      parentBody: '8P/Tuttle',
    ),
  ];
}

/// Dynamic observed state of a meteor shower at an observer's location and time.
class MeteorShowerPosition {
  final MeteorShowerInfo info;
  final double radiantAzimuth; // 0-360 degrees from North
  final double radiantAltitude; // degrees above/below horizon
  final bool isRadiantAboveHorizon;
  final bool isCurrentlyActive;
  final bool isPeakToday;
  final double estimatedVisibleRate; // meteors/hour visible to naked eye

  const MeteorShowerPosition({
    required this.info,
    required this.radiantAzimuth,
    required this.radiantAltitude,
    required this.isRadiantAboveHorizon,
    required this.isCurrentlyActive,
    required this.isPeakToday,
    required this.estimatedVisibleRate,
  });

  /// Converts Right Ascension (deg) and Declination (deg) to Azimuth/Altitude horizontal coordinates.
  static ({double azimuth, double altitude}) raDecToHorizontal({
    required double raDeg,
    required double decDeg,
    required double jd,
    required double latDeg,
    required double lonDeg,
  }) {
    final alphaRad = raDeg * math.pi / 180.0;
    final deltaRad = decDeg * math.pi / 180.0;
    final phiRad = latDeg * math.pi / 180.0;

    final gmst = (280.46061837 + 360.98564736629 * (jd - 2451545.0)) % 360.0;
    final lstRad = (gmst + lonDeg) * math.pi / 180.0;
    final hourAngle = lstRad - alphaRad;

    final sinAlt = math.sin(phiRad) * math.sin(deltaRad) +
        math.cos(phiRad) * math.cos(deltaRad) * math.cos(hourAngle);
    final altDeg = math.asin(sinAlt.clamp(-1.0, 1.0)) * 180.0 / math.pi;

    final y = -math.cos(deltaRad) * math.sin(hourAngle);
    final x = math.sin(deltaRad) * math.cos(phiRad) -
        math.cos(deltaRad) * math.sin(phiRad) * math.cos(hourAngle);
    double azDeg = (math.atan2(y, x) * 180.0 / math.pi) % 360.0;
    if (azDeg < 0) azDeg += 360.0;

    return (azimuth: azDeg, altitude: altDeg);
  }

  /// Calculates day of year (1-366) for a given DateTime.
  static int getDayOfYear(DateTime date) {
    final startOfYear = DateTime(date.year, 1, 1);
    return date.difference(startOfYear).inDays + 1;
  }

  /// Checks if a day-of-year falls within active date window (handles year boundary wrap).
  static bool isDateInWindow({
    required int month,
    required int day,
    required int startMonth,
    required int startDay,
    required int endMonth,
    required int endDay,
  }) {
    final currentDoy = getDayOfYear(DateTime(2024, month, day));
    final startDoy = getDayOfYear(DateTime(2024, startMonth, startDay));
    final endDoy = getDayOfYear(DateTime(2024, endMonth, endDay));

    if (startDoy <= endDoy) {
      return currentDoy >= startDoy && currentDoy <= endDoy;
    } else {
      // Year-wrap (e.g., Quadrantids Dec 28 - Jan 12)
      return currentDoy >= startDoy || currentDoy <= endDoy;
    }
  }

  /// Computes all meteor shower positions and rates for a given date, time, location, and moon state.
  static List<MeteorShowerPosition> calculateAll({
    required DateTime date,
    required int hour,
    required int minute,
    required double utcOffset,
    required double latitude,
    required double longitude,
    required double moonIlluminationFraction, // 0.0 to 1.0
  }) {
    // Julian date calculation
    int y = date.year;
    int m = date.month;
    if (m <= 2) {
      y -= 1;
      m += 12;
    }
    final a = y ~/ 100;
    final b = 2 - a + (a ~/ 4);
    final jd = (365.25 * (y + 4716)).floor() +
        (30.6001 * (m + 1)).floor() +
        date.day +
        b -
        1524.5 +
        (hour + minute / 60.0 - utcOffset) / 24.0;

    final results = <MeteorShowerPosition>[];

    for (final shower in MeteorShowerInfo.majorShowers) {
      final horiz = raDecToHorizontal(
        raDeg: shower.radiantRaDeg,
        decDeg: shower.radiantDecDeg,
        jd: jd,
        latDeg: latitude,
        lonDeg: longitude,
      );

      final isAbove = horiz.altitude > 0.0;
      final isActive = isDateInWindow(
        month: date.month,
        day: date.day,
        startMonth: shower.activeStartMonth,
        startDay: shower.activeStartDay,
        endMonth: shower.activeEndMonth,
        endDay: shower.activeEndDay,
      );

      // Peak today if within ±1 calendar day of peak date (handles month boundary)
      final peakDateThisYear = DateTime(date.year, shower.peakMonth, shower.peakDay);
      final daysDiff = (DateTime(date.year, date.month, date.day).difference(peakDateThisYear).inDays).abs();
      final isPeak = daysDiff <= 1;

      // Visible rate computation:
      // Rate = ZHR * sin(radiantAltitude) * moonDarknessFactor
      // If radiant is below horizon, visible rate = 0
      double visibleRate = 0.0;
      if (isAbove && isActive) {
        final altRad = horiz.altitude * math.pi / 180.0;
        final moonDarknessFactor =
            (1.0 - (moonIlluminationFraction.clamp(0.0, 1.0) * 0.8));
        visibleRate = shower.peakZhr * math.sin(altRad) * moonDarknessFactor;
        if (!isPeak) {
          // Off-peak days have reduced rate (~20-40% of peak ZHR)
          visibleRate *= 0.35;
        }
      }

      results.add(
        MeteorShowerPosition(
          info: shower,
          radiantAzimuth: horiz.azimuth,
          radiantAltitude: horiz.altitude,
          isRadiantAboveHorizon: isAbove,
          isCurrentlyActive: isActive,
          isPeakToday: isPeak,
          estimatedVisibleRate: math.max(0.0, visibleRate),
        ),
      );
    }

    return results;
  }
}
