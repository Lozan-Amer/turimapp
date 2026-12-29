// AI-assisted (Claude), TUR-16, TUR-17 and TUR-18. Needs human review.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/rendering.dart' show RenderParagraph;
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

  /// What happens on the server when a booking arrives.
  void Function()? onBooking;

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
    onBooking = null;
    hold = null;
    api = BusinessesApi(
      ApiClient(
        MockClient((request) async {
          if (down) throw http.ClientException('no connection');
          if (request.method == 'POST') {
            expect(request.url.path, appointments);
            booked.add(jsonDecode(request.body));
            onBooking?.call();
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
    expect(chip(tester, 'רביעי\n30.12').selected, isTrue);
    expect(find.text('09:00'), findsOneWidget);
    expect(find.text('16:00'), findsNothing);

    await tap(tester, 'חמישי\n31.12');
    expect(find.text('09:00'), findsNothing);
    await tap(tester, '16:00');
    expect(find.text('בחרת: יום חמישי 31.12 בשעה 16:00.'), findsOneWidget);
    expect(booked, isEmpty);
  });

  Future<void> chooseTime(WidgetTester tester) async {
    await openBusiness(tester);
    await tap(tester, 'תספורת');
    expect(find.text('קביעת התור'), findsNothing);
    await tap(tester, 'חמישי\n31.12');
    await tap(tester, '16:00');
  }

  testWidgets('a day shows its date below its name', (tester) async {
    await openBusiness(tester);
    await tap(tester, 'תספורת');
    final day = tester.allRenderObjects
        .whereType<RenderParagraph>()
        .singleWhere((text) => text.text.toPlainText() == 'חמישי\n31.12');
    expect(day.didExceedMaxLines, isFalse);
  });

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
    bookingStatus = 500;
    await tap(tester, 'קביעת התור');
    expect(find.textContaining('השרת לא הצליח'), findsOneWidget);

    bookingStatus = 404;
    await tap(tester, 'קביעת התור');
    expect(find.textContaining('השירות הזה כבר לא קיים'), findsOneWidget);
    expect(find.text('התור נקבע!'), findsNothing);
  });

  /// Another customer books first, and these are the free times after that.
  void someoneElseBooks(List<Object> freeAfter) {
    bookingStatus = 409;
    onBooking = () => answers[freeTimes] = freeAfter;
  }

  testWidgets('a time that was just taken is explained, and the list updates', (
    tester,
  ) async {
    await chooseTime(tester);
    someoneElseBooks([
      {
        'day': '2026-12-30',
        'times': ['09:00'],
      },
      {
        'day': '2026-12-31',
        'times': ['09:15', '10:00'],
      },
    ]);
    await tap(tester, 'קביעת התור');

    expect(
      find.text(
        'השעה 16:00 ביום חמישי 31.12 כבר לא פנויה, והתור לא נקבע. '
        'הרשימה עודכנה ואפשר לבחור שעה אחרת.',
      ),
      findsOneWidget,
    );
    expect(find.text('התור נקבע!'), findsNothing);
    // Still the same day, without the taken time and without a choice.
    expect(chip(tester, 'חמישי\n31.12').selected, isTrue);
    expect(find.text('16:00'), findsNothing);
    expect(find.text('קביעת התור'), findsNothing);

    bookingStatus = 201;
    await tap(tester, '10:00');
    await tap(tester, 'קביעת התור');
    expect(booked.last, {'day': '2026-12-31', 'starts': '10:00'});
    expect(find.text('התור נקבע!'), findsOneWidget);
  });

  testWidgets('when the day is now full, the next free day opens', (
    tester,
  ) async {
    await chooseTime(tester);
    someoneElseBooks([
      {
        'day': '2026-12-30',
        'times': ['09:00'],
      },
      {'day': '2026-12-31', 'times': <String>[]},
    ]);
    await tap(tester, 'קביעת התור');
    expect(find.textContaining('כבר לא פנויה'), findsOneWidget);
    expect(chip(tester, 'חמישי\n31.12').onSelected, isNull);
    expect(chip(tester, 'רביעי\n30.12').selected, isTrue);
  });

  testWidgets('when the last free time was taken, the screen says so', (
    tester,
  ) async {
    await chooseTime(tester);
    someoneElseBooks([
      {'day': '2026-12-31', 'times': <String>[]},
    ]);
    await tap(tester, 'קביעת התור');
    expect(find.textContaining('כבר לא פנויה'), findsOneWidget);
    expect(find.textContaining('אפשר לבחור'), findsNothing);
    expect(find.text('אין שעות פנויות בשבועיים הקרובים.'), findsOneWidget);
  });

  testWidgets('when the new list does not load, the customer still knows', (
    tester,
  ) async {
    await chooseTime(tester);
    bookingStatus = 409;
    onBooking = () => down = true;
    await tap(tester, 'קביעת התור');
    expect(find.textContaining('כבר לא פנויה'), findsOneWidget);
    expect(find.textContaining('אין חיבור לשרת'), findsOneWidget);
    expect(find.text('קביעת התור'), findsOneWidget);
  });

  testWidgets('the message is visible also on a small screen', (tester) async {
    tester.view.physicalSize = const Size(360, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final many = [
      for (var hour = 10; hour < 20; hour++)
        for (final minutes in ['00', '15', '30', '45']) '$hour:$minutes',
    ];
    answers[freeTimes] = [
      {'day': '2026-12-31', 'times': many},
    ];
    await openBusiness(tester);
    await tap(tester, 'תספורת');
    await tap(tester, '10:00');
    // The button stays in sight, also when the times do not fit.
    expect(find.text('קביעת התור').hitTestable(), findsOneWidget);
    someoneElseBooks([
      {'day': '2026-12-31', 'times': many.sublist(1)},
    ]);
    await tap(tester, 'קביעת התור');
    expect(find.textContaining('כבר לא פנויה').hitTestable(), findsOneWidget);
  });

  testWidgets('another day clears the time, even if it has the same one', (
    tester,
  ) async {
    await openBusiness(tester);
    await tap(tester, 'תספורת');
    await tap(tester, '09:15');
    await tap(tester, 'חמישי\n31.12');
    expect(chip(tester, '09:15').selected, isFalse);
    expect(find.textContaining('בחרת'), findsNothing);
  });

  testWidgets('a day without free times cannot be chosen', (tester) async {
    await openBusiness(tester);
    await tap(tester, 'תספורת');
    expect(chip(tester, 'שלישי\n29.12').onSelected, isNull);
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
