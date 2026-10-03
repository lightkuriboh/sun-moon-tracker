import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/l10n/app_localizations.dart';
import 'package:mobile_app/views/field_kit_view.dart';
import 'package:mobile_app/models/ephemeris_models.dart';
import 'package:mobile_app/views/ephemeris_cards_view.dart';
import 'package:mobile_app/services/feature_gate_service.dart';

void main() {
  group('Mobile App i18n & 5 Languages Localizations Tests', () {
    setUp(() async {
      FeatureGateService().reset();
      await FeatureGateService().initialize();
    });

    tearDown(() {
      FeatureGateService().reset();
    });

    test('Supported locales list contains 5 languages', () {
      final locales = AppLocalizations.supportedLocales;
      final languageCodes = locales.map((l) => l.languageCode).toSet();
      expect(languageCodes.contains('en'), isTrue);
      expect(languageCodes.contains('zh'), isTrue);
      expect(languageCodes.contains('vi'), isTrue);
      expect(languageCodes.contains('ja'), isTrue);
    });

    test('English (en) locale has valid translations', () async {
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      expect(l10n.appTitle, equals('LandscapeHelper'));
      expect(l10n.navArSky, equals('AR Sky View'));
      expect(l10n.navEphemeris, equals('Ephemeris'));
      expect(l10n.nav3dCompass, equals('3D Compass'));
      expect(l10n.navFieldKit, equals('Field Kit'));
      expect(l10n.sunrise, equals('Sunrise'));
      expect(l10n.sunset, equals('Sunset'));
      expect(l10n.fieldKitTitle, equals('Field Kit'));
      expect(l10n.fovCalcTitle, equals('FOV Calculator'));
      expect(l10n.filterStars(5), equals('✨ Stars (5)'));
    });

    test('Traditional Chinese (zh_TW) locale has valid translations', () async {
      final l10n = await AppLocalizations.delegate.load(const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant', countryCode: 'TW'));
      expect(l10n.navArSky, equals('AR 天空視圖'));
      expect(l10n.navEphemeris, equals('天文曆'));
      expect(l10n.nav3dCompass, equals('3D 羅盤'));
      expect(l10n.navFieldKit, equals('實地工具包'));
      expect(l10n.sunrise, equals('日出'));
      expect(l10n.sunset, equals('日落'));
      expect(l10n.fieldKitTitle, equals('實地工具包'));
      expect(l10n.fovCalcTitle, equals('視角 (FOV) 計算器'));
      expect(l10n.filterStars(3), equals('✨ 星座 (3)'));
    });

    test('Simplified Chinese (zh_CN) locale has valid translations', () async {
      final l10n = await AppLocalizations.delegate.load(const Locale.fromSubtags(languageCode: 'zh', countryCode: 'CN'));
      expect(l10n.navArSky, contains('天空'));
      expect(l10n.sunrise, equals('日出'));
      expect(l10n.sunset, equals('日落'));
      expect(l10n.fieldKitTitle, equals('实地工具包'));
    });

    test('Vietnamese (vi) locale has valid translations', () async {
      final l10n = await AppLocalizations.delegate.load(const Locale('vi'));
      expect(l10n.navArSky, equals('AR Bầu trời'));
      expect(l10n.navEphemeris, equals('Lịch thiên văn'));
      expect(l10n.nav3dCompass, equals('La bàn 3D'));
      expect(l10n.navFieldKit, equals('Túi đồ nghề'));
      expect(l10n.sunrise, equals('Bình minh'));
      expect(l10n.sunset, equals('Hoàng hôn'));
      expect(l10n.fieldKitTitle, equals('Túi đồ nghề dã ngoại'));
      expect(l10n.filterStars(4), equals('✨ Chòm sao (4)'));
    });

    test('Japanese (ja) locale has valid translations', () async {
      final l10n = await AppLocalizations.delegate.load(const Locale('ja'));
      expect(l10n.navArSky, equals('AR スカイ'));
      expect(l10n.navEphemeris, equals('天体暦'));
      expect(l10n.nav3dCompass, equals('3D コンパス'));
      expect(l10n.navFieldKit, equals('フィールドキット'));
      expect(l10n.sunrise, equals('日の出'));
      expect(l10n.sunset, equals('日の入り'));
      expect(l10n.fieldKitTitle, equals('フィールドキット'));
      expect(l10n.filterStars(2), equals('✨ 星座 (2)'));
    });

    testWidgets('FieldKitView renders translated titles with Vietnamese locale', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          locale: Locale('vi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: FieldKitView()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Túi đồ nghề dã ngoại'), findsWidgets);
      expect(find.text('Tính góc nhìn (FOV)'), findsOneWidget);
      expect(find.text('Tính chồng nét (Focus Stack)'), findsOneWidget);
    });

    testWidgets('FieldKitView renders translated titles with Japanese locale', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          locale: Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: FieldKitView()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('フィールドキット'), findsWidgets);
      expect(find.text('画角 (FOV) 計算機'), findsOneWidget);
      expect(find.text('フォーカス合成計算機'), findsOneWidget);
    });

    testWidgets('EphemerisCardsView renders localized metric labels in Japanese', (tester) async {
      final solar = SolarTimesData(
        sunrise: "05:30",
        sunset: "18:15",
        solarNoon: "11:52",
        solarNoonAltitude: 65.0,
        dayLengthHours: 12.75,
        goldenHourMorning: "05:15 - 05:45",
        goldenHourEvening: "18:00 - 18:30",
        blueHourMorning: "05:00 - 05:15",
        blueHourEvening: "18:30 - 18:45",
        civilDawn: "05:05",
        civilDusk: "18:40",
        nauticalDawn: "04:40",
        nauticalDusk: "19:05",
        astroDawn: "04:15",
        astroDusk: "19:30",
      );
      final lunar = LunarTimesData(
        moonrise: "19:30",
        moonset: "06:45",
        transit: "01:00",
        transitAltitude: 45.0,
        alwaysUp: false,
        alwaysDown: false,
      );
      final moon = MoonPhaseData(
        name: "Full Moon",
        phaseType: 4,
        illuminationFraction: 0.99,
        illuminationPercent: 99,
        ageDays: 14.8,
        daysToFullMoon: 0.0,
        daysToNewMoon: 14.8,
      );

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: EphemerisCardsView(
              solarTimes: solar,
              lunarTimes: lunar,
              moonPhase: moon,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('日の出'), findsOneWidget);
      expect(find.text('日の入り'), findsOneWidget);
      expect(find.text('月の出'), findsOneWidget);
      expect(find.text('月の入り'), findsOneWidget);
    });
  });
}
