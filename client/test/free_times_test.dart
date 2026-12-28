// AI-assisted (Claude), TUR-16. Needs human review.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:turimapp/api_client.dart';
import 'package:turimapp/businesses/businesses_api.dart';
import 'package:turimapp/main.dart';
import 'package:turimapp/screens/businesses_screen.dart';

void main() {
  /// What the server answers to each path. Any other path gets 404.
  late Map<String, Object> answers;
  late bool down;
  late BusinessesApi api;

  const services = '/businesses/b1/services';
  const freeTimes = '$services/s1/free-times';

  setUp(() {
    answers = {
      '/businesses': [
        {'id': 'b1', 'name': 'המספרה של דנה'},
      ],
      services: [
        {'id': 's1', 'name': 'תספורת', 'duration_minutes': 45},
        {'id': 's2', 'name': 'צבע', 'duration_minutes': 120},
      ],
      // 2026-12-29 is a Tuesday.
      freeTimes: [
        {'day': '2026-12-29', 'times': <String>[]},
        {
          'day': '2026-12-30',
          'times': ['09:00', '09:15'],
        },
        {
          'day': '2026-12-31',
          'times': ['09:15', '16:00'],
        },
      ],
    };
    down = false;
    api = BusinessesApi(
      ApiClient(
        MockClient((request) async {
          if (down) throw http.ClientException('no connection');
          final answer = answers[request.url.path];
          return http.Response.bytes(
            utf8.encode(jsonEncode(answer)),
            answer == null ? 404 : 200,
          );
        }),
        'http://server',
        () async => 'token',
      ),
    );
  });

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  Future<void> openBusiness(WidgetTester tester) async {
    await tester.pumpWidget(TurimApp(home: BusinessesScreen(api)));
    await tester.pumpAndSettle();
    await tap(tester, 'המספרה של דנה');
  }

  ChoiceChip chip(WidgetTester tester, String label) =>
      tester.widget(find.widgetWithText(ChoiceChip, label));

  testWidgets('a customer chooses a service, a day and a time', (tester) async {
    await openBusiness(tester);
    expect(find.text('שעתיים'), findsOneWidget);
    await tap(tester, 'תספורת');

    // The first day with free times is already open.
    expect(chip(tester, 'רביעי 30.12').selected, isTrue);
    expect(find.text('09:00'), findsOneWidget);
    expect(find.text('16:00'), findsNothing);

    await tap(tester, 'חמישי 31.12');
    expect(find.text('09:00'), findsNothing);
    await tap(tester, '16:00');
    expect(find.text('בחרת: יום חמישי 31.12 בשעה 16:00.'), findsOneWidget);
    expect(find.textContaining('התור עוד לא נקבע'), findsOneWidget);
  });

  testWidgets('another day clears the time, even if it has the same one', (
    tester,
  ) async {
    await openBusiness(tester);
    await tap(tester, 'תספורת');
    await tap(tester, '09:15');
    await tap(tester, 'חמישי 31.12');
    expect(chip(tester, '09:15').selected, isFalse);
    expect(find.textContaining('בחרת'), findsNothing);
  });

  testWidgets('a day without free times cannot be chosen', (tester) async {
    await openBusiness(tester);
    await tap(tester, 'תספורת');
    expect(chip(tester, 'שלישי 29.12').onSelected, isNull);
  });

  testWidgets('without any free time, the screen says so', (tester) async {
    answers[freeTimes] = [
      {'day': '2026-12-29', 'times': <String>[]},
    ];
    await openBusiness(tester);
    await tap(tester, 'תספורת');
    expect(find.text('אין שעות פנויות בשבועיים הקרובים.'), findsOneWidget);
  });

  testWidgets('a business without services says so', (tester) async {
    answers[services] = <Object>[];
    await openBusiness(tester);
    expect(find.text('העסק עוד לא הוסיף שירותים.'), findsOneWidget);
  });

  testWidgets('a service that the owner just deleted is explained', (
    tester,
  ) async {
    await openBusiness(tester);
    answers.remove(freeTimes);
    await tap(tester, 'תספורת');
    expect(find.textContaining('השירות הזה כבר לא קיים'), findsOneWidget);
  });

  testWidgets('when the server is down, the customer can retry', (
    tester,
  ) async {
    await openBusiness(tester);
    down = true;
    await tap(tester, 'תספורת');
    expect(find.textContaining('אין חיבור לשרת'), findsOneWidget);

    down = false;
    await tap(tester, 'לנסות שוב');
    expect(find.text('09:00'), findsOneWidget);
  });
}
