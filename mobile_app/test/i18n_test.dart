import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/l10n/app_localizations.dart';

void main() {
  group('Internationalization (i18n) — 5-Language Completeness Tests', () {
    const supportedLocales = [
      Locale('en'),
      Locale('zh', 'TW'),
      Locale('zh', 'CN'),
      Locale('vi'),
      Locale('ja'),
    ];

    test('All 5 target languages are supported in AppLocalizations.supportedLocales', () {
      final appLocales = AppLocalizations.supportedLocales;
      for (final target in supportedLocales) {
        expect(
          appLocales.any((loc) =>
              loc.languageCode == target.languageCode &&
              (target.countryCode == null || loc.countryCode == target.countryCode)),
          isTrue,
          reason: 'Locale $target must be supported',
        );
      }
    });

    testWidgets('AppLocalizations loads correctly for English', (tester) async {
      late AppLocalizations l10n;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              l10n = AppLocalizations.of(context)!;
              return const SizedBox();
            },
          ),
        ),
      );

      expect(l10n.navArSky, 'AR Sky View');
      expect(l10n.navEphemeris, 'Ephemeris');
      expect(l10n.nav3dCompass, '3D Compass');
      expect(l10n.navFieldKit, 'Field Kit');
      expect(l10n.sunrise, 'Sunrise');
      expect(l10n.sunset, 'Sunset');
      expect(l10n.filterStars(5), '✨ Stars (5)');
      expect(l10n.fovCalcTitle, 'FOV Calculator');
    });

    testWidgets('AppLocalizations loads correctly for Vietnamese', (tester) async {
      late AppLocalizations l10n;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('vi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              l10n = AppLocalizations.of(context)!;
              return const SizedBox();
            },
          ),
        ),
      );

      expect(l10n.navArSky, 'AR Bầu trời');
      expect(l10n.navEphemeris, 'Lịch thiên văn');
      expect(l10n.nav3dCompass, 'La bàn 3D');
      expect(l10n.sunrise, 'Bình minh');
      expect(l10n.sunset, 'Hoàng hôn');
      expect(l10n.filterStars(8), '✨ Chòm sao (8)');
      expect(l10n.fieldKitTitle, 'Túi đồ nghề dã ngoại');
    });

    testWidgets('AppLocalizations loads correctly for Traditional Chinese (zh_TW)', (tester) async {
      late AppLocalizations l10n;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh', 'TW'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              l10n = AppLocalizations.of(context)!;
              return const SizedBox();
            },
          ),
        ),
      );

      expect(l10n.navArSky, 'AR 天空視圖');
      expect(l10n.sunrise, '日出');
      expect(l10n.sunset, '日落');
      expect(l10n.goldenHourMorning, '晨間黃金時刻');
      expect(l10n.fovCalcTitle, '視角 (FOV) 計算器');
    });

    testWidgets('AppLocalizations loads correctly for Simplified Chinese (zh_CN)', (tester) async {
      late AppLocalizations l10n;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh', 'CN'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              l10n = AppLocalizations.of(context)!;
              return const SizedBox();
            },
          ),
        ),
      );

      expect(l10n.navArSky, 'AR 天空视图');
      expect(l10n.sunrise, '日出');
      expect(l10n.sunset, '日落');
      expect(l10n.goldenHourMorning, '晨间黄金时刻');
      expect(l10n.fovCalcTitle, '视场 (FOV) 计算器');
    });

    testWidgets('AppLocalizations loads correctly for Japanese', (tester) async {
      late AppLocalizations l10n;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              l10n = AppLocalizations.of(context)!;
              return const SizedBox();
            },
          ),
        ),
      );

      expect(l10n.navArSky, 'AR スカイ');
      expect(l10n.sunrise, '日の出');
      expect(l10n.sunset, '日の入り');
      expect(l10n.filterStars(3), '✨ 星座 (3)');
      expect(l10n.fovCalcTitle, '画角 (FOV) 計算機');
    });
  });
}
