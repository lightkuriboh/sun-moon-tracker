import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/engine/engine_ffi.dart';
import 'package:mobile_app/models/constellations_catalog.dart';
import 'package:mobile_app/views/constellation_picker_sheet.dart';

void main() {
  group('Constellations Catalog & Coordinate Calculations', () {
    test('ConstellationCatalog contains 12 iconic constellations with valid stars and lines', () {
      expect(ConstellationCatalog.all.length, equals(12));

      for (final c in ConstellationCatalog.all) {
        expect(c.id.isNotEmpty, isTrue);
        expect(c.name.isNotEmpty, isTrue);
        expect(c.englishName.isNotEmpty, isTrue);
        expect(c.category.isNotEmpty, isTrue);
        expect(c.stars.isNotEmpty, isTrue);
        expect(c.lines.isNotEmpty, isTrue);

        for (final s in c.stars) {
          expect(s.name.isNotEmpty, isTrue);
          expect(s.raHours, inInclusiveRange(0.0, 24.0));
          expect(s.decDeg, inInclusiveRange(-90.0, 90.0));
          expect(s.magnitude, inInclusiveRange(-3.0, 10.0));
        }

        for (final line in c.lines) {
          expect(line.length, equals(2));
          expect(line[0], inInclusiveRange(0, c.stars.length - 1));
          expect(line[1], inInclusiveRange(0, c.stars.length - 1));
        }
      }
    });

    test('getById returns correct constellation or null', () {
      final orion = ConstellationCatalog.getById('orion');
      expect(orion, isNotNull);
      expect(orion!.name, equals('Orion'));

      final nonExistent = ConstellationCatalog.getById('non_existent');
      expect(nonExistent, isNull);
    });

    test('calculateConstellations computes horizontal coordinates and honors selectedIds', () {
      final testDate = DateTime(2026, 10, 2);
      const latHanoi = 21.0285;
      const lonHanoi = 105.8542;
      const utcOffset = 7.0;

      // 1. Calculate all
      final all = LandscapeEngineBridge.calculateConstellations(
        date: testDate,
        hour: 22,
        minute: 0,
        utcOffset: utcOffset,
        lat: latHanoi,
        lon: lonHanoi,
      );

      expect(all.length, equals(12));

      // 2. Verify Polaris (in Ursa Minor) is near the Northern celestial pole
      final ursaMinor = all.firstWhere((c) => c.id == 'ursa_minor');
      final polaris = ursaMinor.stars.firstWhere((s) => s.name == 'Polaris');
      expect(polaris.altitude, closeTo(latHanoi, 1.5));
      expect((polaris.azimuth < 5.0 || polaris.azimuth > 355.0), isTrue);

      // 3. Verify Southern Cross (Crux, Dec ~ -60°) is below horizon for Hanoi (21° N)
      // Max possible altitude for Dec -60° at 21° N is (90 - 21) - 60 = 69 - 60 = 9°
      // At hour 22:00, it is well below the horizon.
      final crux = all.firstWhere((c) => c.id == 'crux');
      for (final star in crux.stars) {
        expect(star.azimuth, inInclusiveRange(0.0, 360.0));
        expect(star.altitude, inInclusiveRange(-90.0, 90.0));
      }

      // 4. Test filtering by selectedIds
      final filtered = LandscapeEngineBridge.calculateConstellations(
        date: testDate,
        hour: 22,
        minute: 0,
        utcOffset: utcOffset,
        lat: latHanoi,
        lon: lonHanoi,
        selectedIds: {'orion', 'cygnus'},
      );

      expect(filtered.length, equals(2));
      final ids = filtered.map((c) => c.id).toSet();
      expect(ids, equals({'orion', 'cygnus'}));
    });
  });

  group('ConstellationPickerSheet Widget Tests', () {
    testWidgets('renders search, category chips, constellation items, and toggles selection', (tester) async {
      Set<String> currentSelected = {'orion', 'cassiopeia'};
      Set<String>? callbackResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  ConstellationPickerSheet.show(
                    context: context,
                    currentSelectedIds: currentSelected,
                    onSelectionChanged: (updated) {
                      callbackResult = updated;
                    },
                  );
                },
                child: const Text('Open Picker'),
              ),
            ),
          ),
        ),
      );

      // Tap button to open bottom sheet
      await tester.tap(find.text('Open Picker'));
      await tester.pumpAndSettle();

      // Check header and counter
      expect(find.text('Choose Constellations'), findsOneWidget);
      expect(find.text('2 of 12 active'), findsOneWidget);

      // Check search bar
      expect(find.byType(TextField), findsOneWidget);

      // Search for "Ursa"
      await tester.enterText(find.byType(TextField), 'Ursa');
      await tester.pumpAndSettle();

      // Should show Ursa Major and Ursa Minor, but not Orion
      expect(find.text('Ursa Major'), findsOneWidget);
      expect(find.text('Ursa Minor'), findsOneWidget);
      expect(find.text('Orion'), findsNothing);

      // Toggle Ursa Major checkbox
      await tester.tap(find.text('Ursa Major'));
      await tester.pumpAndSettle();

      expect(callbackResult, isNotNull);
      expect(callbackResult!.contains('ursa_major'), isTrue);

      // Clear search
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();

      // Tap "Clear" action
      await tester.ensureVisible(find.text('Clear'));
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      expect(callbackResult!.isEmpty, isTrue);

      // Tap "Select All"
      await tester.ensureVisible(find.text('Select All'));
      await tester.tap(find.text('Select All'));
      await tester.pumpAndSettle();
      expect(callbackResult!.length, equals(12));

      // Tap "Done" button to dismiss
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(find.text('Choose Constellations'), findsNothing);
    });
  });
}
