import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/main.dart';
import 'package:mobile_app/views/ar_camera_view.dart';
import 'package:mobile_app/views/compass_3d_view.dart';
import 'package:mobile_app/views/ephemeris_cards_view.dart';
import 'package:mobile_app/views/field_kit_view.dart';

void main() {
  group('MainHomeScreen & App Widget Tests', () {
    testWidgets('LandscapeHelperApp smoke test and tab switching', (WidgetTester tester) async {
      await tester.pumpWidget(const LandscapeHelperApp());
      await tester.pumpAndSettle();

      // Verify brand and essential widgets appear
      expect(find.text('Stellar Vista'), findsOneWidget);
      expect(find.text('AR Sky View'), findsOneWidget);
      expect(find.text('Ephemeris'), findsOneWidget);
      expect(find.text('3D Compass'), findsOneWidget);
      expect(find.text('Field Kit'), findsOneWidget);

      // On Android (default test platform), defaults to 3D Compass tab (tab 2)
      expect(find.byType(Compass3DView), findsOneWidget);

      // Tap "AR Sky View" bottom nav destination
      await tester.tap(find.text('AR Sky View'));
      await tester.pumpAndSettle();
      expect(find.byType(ARCameraView), findsOneWidget);

      // Tap "Ephemeris" bottom nav destination
      await tester.tap(find.text('Ephemeris'));
      await tester.pumpAndSettle();
      expect(find.byType(EphemerisCardsView), findsOneWidget);

      // Tap "3D Compass" bottom nav destination
      await tester.tap(find.text('3D Compass'));
      await tester.pumpAndSettle();
      expect(find.byType(Compass3DView), findsOneWidget);

      // Tap "Field Kit" bottom nav destination
      await tester.tap(find.text('Field Kit'));
      await tester.pumpAndSettle();
      expect(find.byType(FieldKitView), findsOneWidget);
    });

    testWidgets('Platform tab defaults: Android -> 3D Compass, iOS -> AR Sky View', (WidgetTester tester) async {
      try {
        // Test Android platform default
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        await tester.pumpWidget(const LandscapeHelperApp(key: Key('android')));
        await tester.pumpAndSettle();
        expect(find.byType(Compass3DView), findsOneWidget);

        // Test iOS platform default
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        await tester.pumpWidget(const LandscapeHelperApp(key: Key('ios')));
        await tester.pumpAndSettle();
        expect(find.byType(ARCameraView), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('Date navigation and Today button', (WidgetTester tester) async {
      await tester.pumpWidget(const LandscapeHelperApp());
      await tester.pumpAndSettle();

      // Tap left chevron (previous day)
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();

      // Tap right chevron (next day)
      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();

      // Tap "Today"
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
    });

    testWidgets('Location presets popup menu selection', (WidgetTester tester) async {
      await tester.pumpWidget(const LandscapeHelperApp());
      await tester.pumpAndSettle();

      // Tap presets icon button
      final presetButtonFinder = find.byIcon(Icons.location_city);
      expect(presetButtonFinder, findsOneWidget);
      await tester.tap(presetButtonFinder);
      await tester.pumpAndSettle();

      // Select preset item
      final tokyoFinder = find.textContaining('Tokyo');
      if (tokyoFinder.evaluate().isNotEmpty) {
        await tester.tap(tokyoFinder.first);
        await tester.pumpAndSettle();
      }
    });

    testWidgets('Filter pills toggle celestial modes', (WidgetTester tester) async {
      await tester.pumpWidget(const LandscapeHelperApp(initialTabIndex: 0));
      await tester.pumpAndSettle();

      // Tap "☀️ Sun" filter
      final sunFilter = find.textContaining('Sun');
      if (sunFilter.evaluate().isNotEmpty) {
        await tester.tap(sunFilter.first);
        await tester.pumpAndSettle();
      }

      // Tap "🌙 Moon" filter
      final moonFilter = find.textContaining('Moon');
      if (moonFilter.evaluate().isNotEmpty) {
        await tester.tap(moonFilter.first);
        await tester.pumpAndSettle();
      }

      // Tap "☀️🌙 Both" filter
      final bothFilter = find.textContaining('Both');
      if (bothFilter.evaluate().isNotEmpty) {
        await tester.tap(bothFilter.first);
        await tester.pumpAndSettle();
      }

      // Tap "🌌 Milky Way" filter
      final mwFilter = find.textContaining('Milky Way');
      if (mwFilter.evaluate().isNotEmpty) {
        await tester.tap(mwFilter.first);
        await tester.pumpAndSettle();
      }

      // Tap "🧭 3D Compass" filter
      final compassFilter = find.textContaining('3D Compass');
      if (compassFilter.evaluate().isNotEmpty) {
        await tester.tap(compassFilter.first);
        await tester.pumpAndSettle();
      }

      // Tap "Choose" constellations button to open picker
      final chooseButton = find.text('Choose');
      if (chooseButton.evaluate().isNotEmpty) {
        await tester.tap(chooseButton.first);
        await tester.pumpAndSettle();

        // Dismiss picker with "Done"
        final doneButton = find.text('Done');
        if (doneButton.evaluate().isNotEmpty) {
          await tester.tap(doneButton.first);
          await tester.pumpAndSettle();
        }
      }
    });

    testWidgets('Timeline scrubber interaction and Reset to NOW', (WidgetTester tester) async {
      await tester.pumpWidget(const LandscapeHelperApp());
      await tester.pumpAndSettle();

      // Tap "NOW" button if present
      final nowButton = find.text('NOW');
      if (nowButton.evaluate().isNotEmpty) {
        await tester.tap(nowButton.first);
        await tester.pumpAndSettle();
      }

      // Drag slider if present
      final sliderFinder = find.byType(Slider);
      if (sliderFinder.evaluate().isNotEmpty) {
        await tester.drag(sliderFinder.first, const Offset(50, 0));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('Back gesture intercepts exit and displays SnackBar toast', (WidgetTester tester) async {
      await tester.pumpWidget(const LandscapeHelperApp());
      await tester.pumpAndSettle();

      // Trigger system back navigation / gesture
      final popHandled = await tester.binding.handlePopRoute();
      expect(popHandled, isTrue);
      await tester.pump();

      // Verify exit confirmation SnackBar is displayed
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Press back again to exit'), findsOneWidget);
    });

    testWidgets('Second back gesture within 2s triggers SystemNavigator.pop exit', (WidgetTester tester) async {
      bool exitInvoked = false;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall methodCall) async {
          if (methodCall.method == 'SystemNavigator.pop') {
            exitInvoked = true;
          }
          return null;
        },
      );

      await tester.pumpWidget(const LandscapeHelperApp());
      await tester.pumpAndSettle();

      // First back press shows SnackBar
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(exitInvoked, isFalse);
      expect(find.text('Press back again to exit'), findsOneWidget);

      // Second back press within 2s invokes SystemNavigator.pop
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(exitInvoked, isTrue);

      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });
  });
}
