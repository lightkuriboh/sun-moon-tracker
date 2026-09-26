import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/ephemeris_models.dart';
import 'package:mobile_app/views/ephemeris_cards_view.dart';

void main() {
  testWidgets('EphemerisCardsView renders solar, golden hour, moon and twilight cards', (WidgetTester tester) async {
    const solarTimes = SolarTimesData(
      sunrise: "05:52",
      sunset: "17:58",
      solarNoon: "11:55",
      solarNoonAltitude: 68.2,
      dayLengthHours: 12.1,
      goldenHourMorning: "05:32 - 06:14",
      goldenHourEvening: "17:36 - 18:18",
      blueHourMorning: "05:12 - 05:32",
      blueHourEvening: "18:18 - 18:38",
      civilDawn: "05:32",
      civilDusk: "18:18",
      nauticalDawn: "05:08",
      nauticalDusk: "18:42",
      astroDawn: "04:44",
      astroDusk: "19:06",
    );

    const lunarTimes = LunarTimesData(
      moonrise: "17:15",
      moonset: "04:40",
      transit: "23:10",
      transitAltitude: 64.5,
      alwaysUp: false,
      alwaysDown: false,
    );

    const moonPhase = MoonPhaseData(
      phaseType: 4,
      name: "Full Moon",
      illuminationFraction: 0.99,
      illuminationPercent: 99,
      ageDays: 14.8,
      daysToFullMoon: 0.2,
      daysToNewMoon: 14.7,
    );

    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: EphemerisCardsView(
            solarTimes: solarTimes,
            lunarTimes: lunarTimes,
            moonPhase: moonPhase,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify card titles
    expect(find.text('☀️ Solar Times & Trajectory'), findsOneWidget);
    expect(find.text('✨ Golden & Blue Hours'), findsOneWidget);
    expect(find.text('🌙 Moon Ephemeris & Phase'), findsOneWidget);
    expect(find.text('🌌 Astronomical Twilights'), findsOneWidget);

    // Verify values rendered
    expect(find.text('05:52'), findsOneWidget); // Sunrise
    expect(find.text('17:58'), findsOneWidget); // Sunset
    expect(find.text('Full Moon'), findsOneWidget); // Moon phase name
    expect(find.text('99% Illuminated'), findsOneWidget);
  });
}
