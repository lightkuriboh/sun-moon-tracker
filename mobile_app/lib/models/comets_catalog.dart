import 'dart:math' as math;

/// Static definition of a comet in the embedded catalog.
class CometInfo {
  final String id;
  final String name;
  final String type;
  final String perihelionDate;
  final double perihelionDistAu;
  final double peakMagnitude;
  final String constellation;
  final String observabilityWindow;
  final String notes;
  final double raHours;
  final double decDeg;

  const CometInfo({
    required this.id,
    required this.name,
    required this.type,
    required this.perihelionDate,
    required this.perihelionDistAu,
    required this.peakMagnitude,
    required this.constellation,
    required this.observabilityWindow,
    required this.notes,
    required this.raHours,
    required this.decDeg,
  });

  static const List<CometInfo> majorComets = [
    CometInfo(
      id: 'c2023_a3',
      name: 'C/2023 A3 (Tsuchinshan-ATLAS)',
      type: 'Non-periodic / Oort Cloud',
      perihelionDate: '2024-09-27',
      perihelionDistAu: 0.39,
      peakMagnitude: 1.5,
      constellation: 'Serpens / Ophiuchus',
      observabilityWindow: 'Evening twilight post-sunset',
      notes: 'Spectacular forward-scattering dust tail and anti-tail structure.',
      raHours: 15.50,
      decDeg: 2.1,
    ),
    CometInfo(
      id: '12p_pons_brooks',
      name: '12P/Pons-Brooks',
      type: 'Halley-type Periodic (71 yr)',
      perihelionDate: '2024-04-21',
      perihelionDistAu: 0.78,
      peakMagnitude: 4.2,
      constellation: 'Aries / Taurus',
      observabilityWindow: 'Early spring dusk',
      notes: 'Famous "Devil Comet" known for explosive cryovolcanic outbursts.',
      raHours: 3.12,
      decDeg: 18.5,
    ),
    CometInfo(
      id: '1p_halley',
      name: '1P/Halley',
      type: 'Periodic (76 yr)',
      perihelionDate: '2061-07-28',
      perihelionDistAu: 0.59,
      peakMagnitude: 0.5,
      constellation: 'Hydra / Canis Major',
      observabilityWindow: 'Historic return 2061',
      notes: 'Parent comet of Orionids and Eta Aquariids meteor showers.',
      raHours: 8.33,
      decDeg: -15.0,
    ),
    CometInfo(
      id: 'c2020_f3',
      name: 'C/2020 F3 (NEOWISE)',
      type: 'Long-period (6,800 yr)',
      perihelionDate: '2020-07-03',
      perihelionDistAu: 0.29,
      peakMagnitude: 1.0,
      constellation: 'Ursa Major',
      observabilityWindow: 'Northern summer twilight',
      notes: 'Pristine twin ion and curved dust tails visible to naked eye.',
      raHours: 10.35,
      decDeg: 41.5,
    ),
  ];
}

/// Calculated topocentric horizontal position for a comet.
class CometPosition {
  final CometInfo info;
  final double azimuth;
  final double altitude;
  final bool isAboveHorizon;

  const CometPosition({
    required this.info,
    required this.azimuth,
    required this.altitude,
    required this.isAboveHorizon,
  });

  static double _getJulianDate(int year, int month, int day, int hour, int minute, double utcOffset) {
    int y = year;
    int m = month;
    if (m <= 2) {
      y -= 1;
      m += 12;
    }
    final a = (y / 100).floor();
    final b = 2 - a + (a / 4).floor();
    final jd = (365.25 * (y + 4716)).floor() + (30.6001 * (m + 1)).floor() + day + b - 1524.5;
    return jd + (hour + minute / 60.0 - utcOffset) / 24.0;
  }

  static Map<String, double> _raDecToHorizontal(double raHours, double decDeg, double jd, double latDeg, double lonDeg) {
    final raDeg = (raHours * 15.0) % 360.0;
    final alphaRad = raDeg * math.pi / 180.0;
    final deltaRad = decDeg * math.pi / 180.0;
    final phiRad = latDeg * math.pi / 180.0;

    final gmst = (280.46061837 + 360.98564736629 * (jd - 2451545.0)) % 360.0;
    final lstRad = (gmst + lonDeg) * math.pi / 180.0;
    final hourAngle = lstRad - alphaRad;

    final sinAlt = math.sin(phiRad) * math.sin(deltaRad) + math.cos(phiRad) * math.cos(deltaRad) * math.cos(hourAngle);
    final altDeg = math.asin(sinAlt.clamp(-1.0, 1.0)) * 180.0 / math.pi;

    final y = -math.cos(deltaRad) * math.sin(hourAngle);
    final x = math.sin(deltaRad) * math.cos(phiRad) - math.cos(deltaRad) * math.sin(phiRad) * math.cos(hourAngle);
    var azDeg = (math.atan2(y, x) * 180.0 / math.pi) % 360.0;
    if (azDeg < 0) azDeg += 360.0;

    return {'azimuth': azDeg, 'altitude': altDeg};
  }

  static List<CometPosition> calculateAll({
    required DateTime date,
    required int hour,
    required int minute,
    required double utcOffset,
    required double latitude,
    required double longitude,
  }) {
    final jd = _getJulianDate(date.year, date.month, date.day, hour, minute, utcOffset);

    return CometInfo.majorComets.map((comet) {
      final horiz = _raDecToHorizontal(comet.raHours, comet.decDeg, jd, latitude, longitude);
      final alt = horiz['altitude']!;
      final az = horiz['azimuth']!;
      return CometPosition(
        info: comet,
        azimuth: az,
        altitude: alt,
        isAboveHorizon: alt > 0,
      );
    }).toList();
  }
}
