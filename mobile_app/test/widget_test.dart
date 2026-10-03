import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/main.dart';

void main() {
  testWidgets('LandscapeHelperApp smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const LandscapeHelperApp());
    await tester.pumpAndSettle();

    // Verify brand and essential widgets appear
    expect(find.text('LandscapeHelper'), findsOneWidget);
    expect(find.text('AR Sky View'), findsOneWidget);
    expect(find.text('Ephemeris'), findsOneWidget);
    expect(find.text('3D Compass'), findsOneWidget);
    expect(find.text('Field Kit'), findsOneWidget);
  });
}
