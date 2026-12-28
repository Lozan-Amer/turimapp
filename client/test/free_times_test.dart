// AI-assisted (Claude), TUR-16 and TUR-17. Needs human review.
import 'dart:async';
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

  /// The appointments that the client asked for.
  late List<Object?> booked;

  /// The status of the answer to a booking.
  late int bookingStatus;

  /// When it is set, the server waits for it before it answers a booking.
  Completer<void>? hold;
  late BusinessesApi api;

  const services = '/businesses/b1/services';
  const freeTimes = '$services/s1/free-times';
  const appointments = '$services/s1/appointments';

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
    booked = [];
    bookingStatus = 201;
    hold = null;
    api = BusinessesApi(
      ApiClient(
        MockClient((request) async {
          if (down) throw http.ClientException('no connection');
          if (request.method == 'POST') {
            expect(request.url.path, appointments);
            booked.add(jsonDecode(request.body));
            await hold?.future;
            return http.Response('{}', bookingStatus);
          }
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
    expect(booked, isEmpty);
  });

  Future<void> chooseTime(WidgetTester tester) async {
    await openBusiness(tester);
    await tap(tester, 'תספורת');
    expect(find.text('קביעת התור'), findsNothing);
    await tap(tester, 'חמישי 31.12');
    await tap(tester, '16:00');
  }

  testWidgets('a customer books the chosen time', (tester) async {
    await chooseTime(tester);
    await tap(tester, 'קביעת התור');

    expect(booked, [
      {'day': '2026-12-31', 'starts': '16:00'},
    ]);
    expect(find.text('התור נקבע!'), findsOneWidget);
    expect(find.text('המספרה של דנה'), findsOneWidget);
    expect(find.text('תספורת, 45 דקות'), findsOneWidget);
    expect(find.text('יום חמישי 31.12 בשעה 16:00'), findsOneWidget);

    await tap(tester, 'חזרה למסך הראשי');
    expect(find.text('בחירת עסק'), findsOneWidget);
  });

  testWidgets('a second tap does not book twice', (tester) async {
    hold = Completer();
    await chooseTime(tester);
    await tester.tap(find.text('קביעת התור'));
    await tester.pump();
    await tester.tap(find.text('רק רגע…'));
    hold!.complete();
    await tester.pumpAndSettle();
    expect(booked, hasLength(1));
    expect(find.text('התור נקבע!'), findsOneWidget);
  });

  testWidgets('when booking fails, the customer sees it and can retry', (
    tester,
  ) async {
    await chooseTime(tester);
    down = true;
    await tap(tester, 'קביעת התור');
    expect(find.textContaining('אין חיבור לשרת'), findsOneWidget);
    expect(find.text('התור נקבע!'), findsNothing);

    down = false;
    await tap(tester, 'קביעת התור');
    expect(find.text('התור נקבע!'), findsOneWidget);
  });

  testWidgets('any refusal of the server is not shown as a booking', (
    tester,
  ) async {
    await chooseTime(tester);
    bookingStatus = 409;
    await tap(tester, 'קביעת התור');
    expect(find.textContaining('השרת לא הצליח'), findsOneWidget);

    bookingStatus = 404;
    await tap(tester, 'קביעת התור');
    expect(find.textContaining('השירות הזה כבר לא קיים'), findsOneWidget);
    expect(find.text('התור נקבע!'), findsNothing);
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
