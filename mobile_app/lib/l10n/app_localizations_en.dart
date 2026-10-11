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
}
