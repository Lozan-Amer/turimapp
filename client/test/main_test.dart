// AI-assisted (Claude), TUR-10. Needs human review.
import 'package:flutter_test/flutter_test.dart';
import 'package:turimapp/main.dart';

void main() {
  testWidgets('shows the app name', (tester) async {
    await tester.pumpWidget(const TurimApp());

    expect(find.text('TurimApp'), findsOneWidget);
  });
}
