class CelestialPosition {
  final double azimuth;
  final double altitude;
  final double distance;
  final bool isAboveHorizon;

  const CelestialPosition({
    required this.azimuth,
    required this.altitude,
    required this.distance,
    required this.isAboveHorizon,
  });
}

class TimePointData {
  final int hour;
  final int minute;
  final int second;
  final String formattedTime;
  final bool valid;

  const TimePointData({
    required this.hour,
    required this.minute,
    required this.second,
    required this.formattedTime,
    required this.valid,
  });
}

class SolarTimesData {
  final String sunrise;
  final String sunset;
  final String solarNoon;
  final double solarNoonAltitude;
  final double dayLengthHours;
  final String goldenHourMorning;
  final String goldenHourEvening;
  final String blueHourMorning;
  final String blueHourEvening;
  final String civilDawn;
  final String civilDusk;
  final String nauticalDawn;
  final String nauticalDusk;
  final String astroDawn;
  final String astroDusk;

  const SolarTimesData({
    required this.sunrise,
    required this.sunset,
    required this.solarNoon,
    required this.solarNoonAltitude,
    required this.dayLengthHours,
    required this.goldenHourMorning,
    required this.goldenHourEvening,
    required this.blueHourMorning,
    required this.blueHourEvening,
    required this.civilDawn,
    required this.civilDusk,
    required this.nauticalDawn,
    required this.nauticalDusk,
    required this.astroDawn,
    required this.astroDusk,
  });
}

class MoonPhaseData {
  final int phaseType;
  final String name;
  final double illuminationFraction;
  final int illuminationPercent;
  final double ageDays;
  final double daysToFullMoon;
  final double daysToNewMoon;

  const MoonPhaseData({
    required this.phaseType,
    required this.name,
    required this.illuminationFraction,
    required this.illuminationPercent,
    required this.ageDays,
    required this.daysToFullMoon,
    required this.daysToNewMoon,
  });
}

class LunarTimesData {
  final String moonrise;
  final String moonset;
  final String transit;
  final double transitAltitude;
  final bool alwaysUp;
  final bool alwaysDown;

  const LunarTimesData({
    required this.moonrise,
    required this.moonset,
    required this.transit,
    required this.transitAltitude,
    required this.alwaysUp,
    required this.alwaysDown,
  });
}

class TrajectoryPointData {
  final int hour;
  final int minute;
  final String timeStr;
  final double azimuth;
  final double altitude;
  final bool isAboveHorizon;

  const TrajectoryPointData({
    required this.hour,
    required this.minute,
    required this.timeStr,
    required this.azimuth,
    required this.altitude,
    required this.isAboveHorizon,
  });
}

class ObserverLocation {
  final String name;
  final double latitude;
  final double longitude;
  final double utcOffsetHours;

  const ObserverLocation({
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.utcOffsetHours,
  });
}

class MilkyWayData {
  final CelestialPosition corePosition;
  final List<TrajectoryPointData> planePoints;
  final bool isCoreAboveHorizon;

  const MilkyWayData({
    required this.corePosition,
    required this.planePoints,
    required this.isCoreAboveHorizon,
  });
}
