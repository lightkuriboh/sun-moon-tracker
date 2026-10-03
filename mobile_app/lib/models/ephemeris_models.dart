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

class ConstellationStarDef {
  final String name;
  final double raHours; // Right ascension in hours (0.0 - 24.0)
  final double decDeg;  // Declination in degrees (-90.0 to +90.0)
  final double magnitude; // Apparent visual magnitude (lower is brighter)

  const ConstellationStarDef({
    required this.name,
    required this.raHours,
    required this.decDeg,
    required this.magnitude,
  });
}

class ConstellationDef {
  final String id;
  final String name;
  final String englishName;
  final String category;
  final String description;
  final List<ConstellationStarDef> stars;
  final List<List<int>> lines; // pairs of star indices [i, j]

  const ConstellationDef({
    required this.id,
    required this.name,
    required this.englishName,
    required this.category,
    required this.description,
    required this.stars,
    required this.lines,
  });
}

class ConstellationStar {
  final String name;
  final double azimuth;
  final double altitude;
  final double magnitude;
  final bool isAboveHorizon;

  const ConstellationStar({
    required this.name,
    required this.azimuth,
    required this.altitude,
    required this.magnitude,
    required this.isAboveHorizon,
  });
}

class ConstellationData {
  final String id;
  final String name;
  final String englishName;
  final String category;
  final String description;
  final List<ConstellationStar> stars;
  final List<List<int>> lines;
  final double centerAzimuth;
  final double centerAltitude;
  final bool isAnyStarAboveHorizon;

  const ConstellationData({
    required this.id,
    required this.name,
    required this.englishName,
    required this.category,
    required this.description,
    required this.stars,
    required this.lines,
    required this.centerAzimuth,
    required this.centerAltitude,
    required this.isAnyStarAboveHorizon,
  });
}

/// Display mode for the Milky Way on AR screen:
/// - [virtual]: realistic photographic celestial image with actual opacity and starry glow.
/// - [line]: purple vector galactic spine outline.
enum MilkyWayDisplayMode {
  virtual,
  line,
}

