import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/ephemeris_models.dart';
import 'package:mobile_app/views/timeline_scrubber.dart';

void main() {
  testWidgets('TimelineScrubber renders time readout and responds to interactions', (WidgetTester tester) async {
    int updatedMinute = -1;
    bool resetNowCalled = false;

    const sampleSolar = SolarTimesData(
      sunrise: '06:15',
      sunset: '17:45',
      solarNoon: '12:00',
      solarNoonAltitude: 55.0,
      dayLengthHours: 11.5,
      goldenHourMorning: '05:55 - 06:50',
      goldenHourEvening: '17:10 - 18:05',
      blueHourMorning: '05:45 - 05:55',
      blueHourEvening: '18:05 - 18:15',
      civilDawn: '05:45',
      civilDusk: '18:15',
      nauticalDawn: '05:15',
      nauticalDusk: '18:45',
      astroDawn: '04:45',
      astroDusk: '19:15',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TimelineScrubber(
            currentMinute: 720, // 12:00
            solarTimes: sampleSolar,
            onMinuteChanged: (m) => updatedMinute = m,
            onResetNow: () => resetNowCalled = true,
            photographyTip: "✨ Prime Golden Hour Glow",
          ),
        ),
      ),
    );

    // Verify time readout displays 12:00
    expect(find.text('12:00'), findsOneWidget);

    // Verify photography tip text
    expect(find.text('✨ Prime Golden Hour Glow'), findsOneWidget);

    // Verify quick-jump photographer preset chips & tap Sunset (17:45 -> 1065 min)
    expect(find.text('🌅 Sunrise'), findsOneWidget);
    expect(find.text('🌇 Sunset'), findsOneWidget);
    expect(find.text('🌌 Dark'), findsOneWidget);
    await tester.tap(find.text('🌇 Sunset'));
    await tester.pump();
    expect(updatedMinute, equals(17 * 60 + 45));

    // Tap timelapse speed toggle (2x -> 4x -> 1x)
    expect(find.text('2x'), findsOneWidget);
    await tester.tap(find.text('2x'));
    await tester.pump();
    expect(find.text('4x'), findsOneWidget);

    // Tap "Now" button
    await tester.tap(find.text('Now'));
    expect(resetNowCalled, isTrue);

    // Drag slider
    final slider = find.byType(Slider);
    expect(slider, findsOneWidget);
    await tester.drag(slider, const Offset(50, 0));
    await tester.pump();

    expect(updatedMinute, isNot(-1));

    // Tap Play button
    final playBtn = find.byIcon(Icons.play_circle_fill);
    expect(playBtn, findsOneWidget);
    await tester.tap(playBtn);
    await tester.pump(const Duration(milliseconds: 100));

    // Button should change to pause
    expect(find.byIcon(Icons.pause_circle_filled), findsOneWidget);
  });
}
