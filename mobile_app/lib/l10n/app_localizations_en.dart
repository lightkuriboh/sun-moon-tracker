// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Stellar Vista';

  @override
  String get navArSky => 'AR Sky View';

  @override
  String get navEphemeris => 'Ephemeris';

  @override
  String get nav3dCompass => '3D Compass';

  @override
  String get navFieldKit => 'Field Kit';

  @override
  String get filterBoth => '☀️🌙 Both';

  @override
  String get filterSun => '☀️ Sun';

  @override
  String get filterMoon => '🌙 Moon';

  @override
  String get filterMilkyWay => '🌌 Milky Way';

  @override
  String filterStars(int count) {
    return '✨ Stars ($count)';
  }

  @override
  String get filterMeteors => '☄️ Meteors';

  @override
  String get filterComets => '💫 Comets';

  @override
  String get filterChoose => 'Choose';

  @override
  String get sunrise => 'Sunrise';

  @override
  String get sunset => 'Sunset';

  @override
  String get solarNoon => 'Solar Noon';

  @override
  String get dayLength => 'Day Length';

  @override
  String get goldenHourMorning => 'Golden Hour (Morning)';

  @override
  String get goldenHourEvening => 'Golden Hour (Evening)';

  @override
  String get blueHourMorning => 'Blue Hour (Morning)';

  @override
  String get blueHourEvening => 'Blue Hour (Evening)';

  @override
  String get civilDawn => 'Civil Dawn';

  @override
  String get civilDusk => 'Civil Dusk';

  @override
  String get nauticalDawn => 'Nautical Dawn';

  @override
  String get nauticalDusk => 'Nautical Dusk';

  @override
  String get astronomicalDawn => 'Astronomical Dawn';

  @override
  String get astronomicalDusk => 'Astronomical Dusk';

  @override
  String get moonrise => 'Moonrise';

  @override
  String get moonset => 'Moonset';

  @override
  String get moonTransit => 'Moon Transit';

  @override
  String get moonIllumination => 'Illumination';

  @override
  String get moonAge => 'Age';

  @override
  String get moonPhaseNewMoon => 'New Moon';

  @override
  String get moonPhaseWaxingCrescent => 'Waxing Crescent';

  @override
  String get moonPhaseFirstQuarter => 'First Quarter';

  @override
  String get moonPhaseWaxingGibbous => 'Waxing Gibbous';

  @override
  String get moonPhaseFullMoon => 'Full Moon';

  @override
  String get moonPhaseWaningGibbous => 'Waning Gibbous';

  @override
  String get moonPhaseLastQuarter => 'Last Quarter';

  @override
  String get moonPhaseWaningCrescent => 'Waning Crescent';

  @override
  String get photoTipGoldenHour =>
      '✨ Prime Golden Hour: Warm directional amber light with long cinematic shadows.';

  @override
  String get photoTipBlueHour =>
      '🌌 Prime Blue Hour: Deep electric indigo sky balanced with city & landscape ambient.';

  @override
  String get photoTipNightAstro =>
      '⭐ Astrophotography Window: Astronomical twilight or night sky with minimal lunar interference.';

  @override
  String get photoTipDaylight =>
      '☀️ Broad Daylight: High contrast illumination ideal for polarized landscapes.';

  @override
  String get daysUnit => 'days';

  @override
  String get hoursUnit => 'hrs';

  @override
  String get minutesUnit => 'mins';

  @override
  String get fieldKitTitle => 'Field Kit';

  @override
  String get fovCalcTitle => 'FOV Calculator';

  @override
  String get focusStackCalcTitle => 'Focus Stack Calculator';

  @override
  String get nightExposureCalcTitle => 'Night Exposure Calculator';

  @override
  String get ndFilterCalcTitle => 'ND Filter Calculator';

  @override
  String get apparentSizeCalcTitle => 'Moon Size Calculator';

  @override
  String get sunTerrainCalcTitle => 'Sun & Terrain Elevation';

  @override
  String get distanceBearingCalcTitle => 'Distance & Bearing';

  @override
  String get calculateBtn => 'Calculate';

  @override
  String get resultsTitle => 'Results';

  @override
  String get pressBackAgainToExit => 'Press back again to exit';

  @override
  String get compassSensorCalibration => 'Compass Sensor Calibration';

  @override
  String get wavePhoneFigure8 => 'Wave phone in a Figure-8 (∞) pattern';

  @override
  String get figure8Instruction =>
      'Hold your phone firmly and smoothly wave it through the air in an infinity (∞) shape for 5-10 seconds while rotating your wrist.';

  @override
  String get figure8Note =>
      '💡 Camera autofocus magnets and metal/magnetic cases can temporarily distort the Android magnetometer. Figure-8 movement allows Android to reset its sensor calibration matrix.';

  @override
  String sensorStatus(String status) {
    return 'Sensor Status: $status';
  }

  @override
  String get accHigh => 'High Accuracy (Calibrated)';

  @override
  String get accMedium => 'Medium Accuracy';

  @override
  String get accLow => 'Low Accuracy (Needs calibration)';

  @override
  String get accUnreliable => 'Unreliable (Wave phone in figure-8)';

  @override
  String get calibDoneBtn => 'Done';

  @override
  String get compassHeadingTrim => 'Compass Heading Trim';

  @override
  String currentOffset(String offset) {
    return 'Current Offset: $offset°';
  }

  @override
  String alignToSunAngle(String azimuth) {
    return 'Align Current Heading to Sun ($azimuth°)';
  }

  @override
  String get resetBtn => 'Reset';

  @override
  String get uncalibratedWave => 'Compass Uncalibrated • Tap to Wave ∞';

  @override
  String get toolFovSubtitle =>
      'Field of view across focal lengths & sensor sizes';

  @override
  String get toolFocusStackSubtitle =>
      'Depth of field, hyperfocal, & step distribution';

  @override
  String get toolNightExposureSubtitle =>
      '500 Rule & NPF Rule to avoid star trailing';

  @override
  String get toolNdFilterSubtitle =>
      'Shutter speed adjustment & bulb exposure timer';

  @override
  String get toolMoonSizeSubtitle =>
      'Apparent sensor disk diameter & telephoto focal coverage';

  @override
  String get toolSunTerrainSubtitle =>
      'Sun clearing angle over hills & terrain topography';

  @override
  String get toolDistanceBearingSubtitle =>
      'Geodesic line of sight & compass heading to landmarks';

  @override
  String get meteorRadarTitle => '☄️ Annual Meteor Showers Status';

  @override
  String get meteorRadarSubtitle => 'IMO Meteor Radar';

  @override
  String get cometsTitle => '💫 Observable & Periodic Comets';

  @override
  String get cometsSubtitle => 'Ephemeris, Perihelion & Magnitude';

  @override
  String get stellarsTitle => '✨ Bright Stars & Constellations';

  @override
  String get stellarsSubtitle => 'Photographic & Navigational Asterisms';

  @override
  String get peakTonight => '🔥 PEAK TONIGHT';

  @override
  String get active => '✨ ACTIVE';

  @override
  String get inactive => 'Inactive';

  @override
  String get aboveHorizon => 'Above Horizon';

  @override
  String get belowHorizon => 'Below Horizon';

  @override
  String get peakZhr => 'Peak ZHR';

  @override
  String get radiant => 'Radiant';

  @override
  String get todayBtn => 'Today';

  @override
  String get filterBarTitle => 'Filter:';
}
