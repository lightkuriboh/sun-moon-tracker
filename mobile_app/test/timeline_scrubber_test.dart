import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/views/timeline_scrubber.dart';

void main() {
  testWidgets('TimelineScrubber renders time readout and responds to interactions', (WidgetTester tester) async {
    int updatedMinute = -1;
    bool resetNowCalled = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TimelineScrubber(
            currentMinute: 720, // 12:00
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
