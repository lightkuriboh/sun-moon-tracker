import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ja.dart';
import 'app_localizations_vi.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ja'),
    Locale('vi'),
    Locale('zh'),
    Locale('zh', 'CN'),
    Locale('zh', 'TW'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Stellar Vista'**
  String get appTitle;

  /// No description provided for @navArSky.
  ///
  /// In en, this message translates to:
  /// **'AR Sky View'**
  String get navArSky;

  /// No description provided for @navEphemeris.
  ///
  /// In en, this message translates to:
  /// **'Ephemeris'**
  String get navEphemeris;

  /// No description provided for @nav3dCompass.
  ///
  /// In en, this message translates to:
  /// **'3D Compass'**
  String get nav3dCompass;

  /// No description provided for @navFieldKit.
  ///
  /// In en, this message translates to:
  /// **'Field Kit'**
  String get navFieldKit;

  /// No description provided for @filterBoth.
  ///
  /// In en, this message translates to:
  /// **'☀️🌙 Both'**
  String get filterBoth;

  /// No description provided for @filterSun.
  ///
  /// In en, this message translates to:
  /// **'☀️ Sun'**
  String get filterSun;

  /// No description provided for @filterMoon.
  ///
  /// In en, this message translates to:
  /// **'🌙 Moon'**
  String get filterMoon;

  /// No description provided for @filterMilkyWay.
  ///
  /// In en, this message translates to:
  /// **'🌌 Milky Way'**
  String get filterMilkyWay;

  /// No description provided for @filterStars.
  ///
  /// In en, this message translates to:
  /// **'✨ Stars ({count})'**
  String filterStars(int count);

  /// No description provided for @filterMeteors.
  ///
  /// In en, this message translates to:
  /// **'☄️ Meteors'**
  String get filterMeteors;

  /// No description provided for @filterComets.
  ///
  /// In en, this message translates to:
  /// **'💫 Comets'**
  String get filterComets;

  /// No description provided for @filterChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose'**
  String get filterChoose;

  /// No description provided for @sunrise.
  ///
  /// In en, this message translates to:
  /// **'Sunrise'**
  String get sunrise;

  /// No description provided for @sunset.
  ///
  /// In en, this message translates to:
  /// **'Sunset'**
  String get sunset;

  /// No description provided for @solarNoon.
  ///
  /// In en, this message translates to:
  /// **'Solar Noon'**
  String get solarNoon;

  /// No description provided for @dayLength.
  ///
  /// In en, this message translates to:
  /// **'Day Length'**
  String get dayLength;

  /// No description provided for @goldenHourMorning.
  ///
  /// In en, this message translates to:
  /// **'Golden Hour (Morning)'**
  String get goldenHourMorning;

  /// No description provided for @goldenHourEvening.
  ///
  /// In en, this message translates to:
  /// **'Golden Hour (Evening)'**
  String get goldenHourEvening;

  /// No description provided for @blueHourMorning.
  ///
  /// In en, this message translates to:
  /// **'Blue Hour (Morning)'**
  String get blueHourMorning;

  /// No description provided for @blueHourEvening.
  ///
  /// In en, this message translates to:
  /// **'Blue Hour (Evening)'**
  String get blueHourEvening;

  /// No description provided for @civilDawn.
  ///
  /// In en, this message translates to:
  /// **'Civil Dawn'**
  String get civilDawn;

  /// No description provided for @civilDusk.
  ///
  /// In en, this message translates to:
  /// **'Civil Dusk'**
  String get civilDusk;

  /// No description provided for @nauticalDawn.
  ///
  /// In en, this message translates to:
  /// **'Nautical Dawn'**
  String get nauticalDawn;

  /// No description provided for @nauticalDusk.
  ///
  /// In en, this message translates to:
  /// **'Nautical Dusk'**
  String get nauticalDusk;

  /// No description provided for @astronomicalDawn.
  ///
  /// In en, this message translates to:
  /// **'Astronomical Dawn'**
  String get astronomicalDawn;

  /// No description provided for @astronomicalDusk.
  ///
  /// In en, this message translates to:
  /// **'Astronomical Dusk'**
  String get astronomicalDusk;

  /// No description provided for @moonrise.
  ///
  /// In en, this message translates to:
  /// **'Moonrise'**
  String get moonrise;

  /// No description provided for @moonset.
  ///
  /// In en, this message translates to:
  /// **'Moonset'**
  String get moonset;

  /// No description provided for @moonTransit.
  ///
  /// In en, this message translates to:
  /// **'Moon Transit'**
  String get moonTransit;

  /// No description provided for @moonIllumination.
  ///
  /// In en, this message translates to:
  /// **'Illumination'**
  String get moonIllumination;

  /// No description provided for @moonAge.
  ///
  /// In en, this message translates to:
  /// **'Age'**
  String get moonAge;

  /// No description provided for @moonPhaseNewMoon.
  ///
  /// In en, this message translates to:
  /// **'New Moon'**
  String get moonPhaseNewMoon;

  /// No description provided for @moonPhaseWaxingCrescent.
  ///
  /// In en, this message translates to:
  /// **'Waxing Crescent'**
  String get moonPhaseWaxingCrescent;

  /// No description provided for @moonPhaseFirstQuarter.
  ///
  /// In en, this message translates to:
  /// **'First Quarter'**
  String get moonPhaseFirstQuarter;

  /// No description provided for @moonPhaseWaxingGibbous.
  ///
  /// In en, this message translates to:
  /// **'Waxing Gibbous'**
  String get moonPhaseWaxingGibbous;

  /// No description provided for @moonPhaseFullMoon.
  ///
  /// In en, this message translates to:
  /// **'Full Moon'**
  String get moonPhaseFullMoon;

  /// No description provided for @moonPhaseWaningGibbous.
  ///
  /// In en, this message translates to:
  /// **'Waning Gibbous'**
  String get moonPhaseWaningGibbous;

  /// No description provided for @moonPhaseLastQuarter.
  ///
  /// In en, this message translates to:
  /// **'Last Quarter'**
  String get moonPhaseLastQuarter;

  /// No description provided for @moonPhaseWaningCrescent.
  ///
  /// In en, this message translates to:
  /// **'Waning Crescent'**
  String get moonPhaseWaningCrescent;

  /// No description provided for @photoTipGoldenHour.
  ///
  /// In en, this message translates to:
  /// **'✨ Prime Golden Hour: Warm directional amber light with long cinematic shadows.'**
  String get photoTipGoldenHour;

  /// No description provided for @photoTipBlueHour.
  ///
  /// In en, this message translates to:
  /// **'🌌 Prime Blue Hour: Deep electric indigo sky balanced with city & landscape ambient.'**
  String get photoTipBlueHour;

  /// No description provided for @photoTipNightAstro.
  ///
  /// In en, this message translates to:
  /// **'⭐ Astrophotography Window: Astronomical twilight or night sky with minimal lunar interference.'**
  String get photoTipNightAstro;

  /// No description provided for @photoTipDaylight.
  ///
  /// In en, this message translates to:
  /// **'☀️ Broad Daylight: High contrast illumination ideal for polarized landscapes.'**
  String get photoTipDaylight;

  /// No description provided for @daysUnit.
  ///
  /// In en, this message translates to:
  /// **'days'**
  String get daysUnit;

  /// No description provided for @hoursUnit.
  ///
  /// In en, this message translates to:
  /// **'hrs'**
  String get hoursUnit;

  /// No description provided for @minutesUnit.
  ///
  /// In en, this message translates to:
  /// **'mins'**
  String get minutesUnit;

  /// No description provided for @fieldKitTitle.
  ///
  /// In en, this message translates to:
  /// **'Field Kit'**
  String get fieldKitTitle;

  /// No description provided for @fovCalcTitle.
  ///
  /// In en, this message translates to:
  /// **'FOV Calculator'**
  String get fovCalcTitle;

  /// No description provided for @focusStackCalcTitle.
  ///
  /// In en, this message translates to:
  /// **'Focus Stack Calculator'**
  String get focusStackCalcTitle;

  /// No description provided for @nightExposureCalcTitle.
  ///
  /// In en, this message translates to:
  /// **'Night Exposure Calculator'**
  String get nightExposureCalcTitle;

  /// No description provided for @ndFilterCalcTitle.
  ///
  /// In en, this message translates to:
  /// **'ND Filter Calculator'**
  String get ndFilterCalcTitle;

  /// No description provided for @apparentSizeCalcTitle.
  ///
  /// In en, this message translates to:
  /// **'Moon Size Calculator'**
  String get apparentSizeCalcTitle;

  /// No description provided for @sunTerrainCalcTitle.
  ///
  /// In en, this message translates to:
  /// **'Sun & Terrain Elevation'**
  String get sunTerrainCalcTitle;

  /// No description provided for @distanceBearingCalcTitle.
  ///
  /// In en, this message translates to:
  /// **'Distance & Bearing'**
  String get distanceBearingCalcTitle;

  /// No description provided for @calculateBtn.
  ///
  /// In en, this message translates to:
  /// **'Calculate'**
  String get calculateBtn;

  /// No description provided for @resultsTitle.
  ///
  /// In en, this message translates to:
  /// **'Results'**
  String get resultsTitle;

  /// No description provided for @pressBackAgainToExit.
  ///
  /// In en, this message translates to:
  /// **'Press back again to exit'**
  String get pressBackAgainToExit;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ja', 'vi', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when language+country codes are specified.
  switch (locale.languageCode) {
    case 'zh':
      {
        switch (locale.countryCode) {
          case 'CN':
            return AppLocalizationsZhCn();
          case 'TW':
            return AppLocalizationsZhTw();
        }
        break;
      }
  }

  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ja':
      return AppLocalizationsJa();
    case 'vi':
      return AppLocalizationsVi();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
