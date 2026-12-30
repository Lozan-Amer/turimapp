// AI-assisted (Claude), TUR-19 and TUR-36. Needs human review.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:turimapp/api_client.dart';
import 'package:turimapp/appointments/appointments_api.dart';
import 'package:turimapp/auth/profile_api.dart';
import 'package:turimapp/auth/session.dart';
import 'package:turimapp/businesses/businesses_api.dart';
import 'package:turimapp/diary/diary_api.dart';
import 'package:turimapp/main.dart';
import 'package:turimapp/services/services_api.dart';
import 'package:turimapp/working_hours/working_hours_api.dart';

import 'main_test.dart' show FakeAuth;

void main() {
  late Map<String, Object?> profile;
  late List<Map<String, String>> appointments;
  late List<Map<String, String>> tomorrow;
  late bool down;

  setUp(() {
    profile = {'name': 'דנה', 'role': 'owner', 'business_name': 'המספרה'};
    appointments = [
      {
        'id': '1',
        'starts': '09:00',
        'ends': '09:45',
        'service_name': 'תספורת',
        'customer_name': 'נועה',
      },
      {
        'id': '2',
        'starts': '16:30',
        'ends': '16:45',
        'service_name': 'זקן',
        'customer_name': 'עומר',
      },
    ];
    tomorrow = [];
    down = false;
  });

  Future<void> openHome(WidgetTester tester) async {
    final api = ApiClient(
      MockClient((request) async {
        if (down) throw http.ClientException('no connection');
        final answer = switch (request.url.path) {
          '/me' => profile,
          // 2026-12-29 is a Tuesday.
          '/me/appointments/days' => [
            for (var day = 0; day < 14; day++)
              {
                'day': DateTime.utc(
                  2026,
                  12,
                  29 + day,
                ).toIso8601String().substring(0, 10),
                'appointments': switch (day) {
                  0 => appointments,
                  1 => tomorrow,
                  _ => <Object>[],
                },
              },
          ],
          _ => null,
        };
        return http.Response.bytes(
          utf8.encode(jsonEncode(answer)),
          answer == null ? 404 : 200,
        );
      }),
      'http://server',
      () async => 'token',
    );
    final session = Session(FakeAuth()..user = 'dana', ProfileApi(api));
    await tester.pumpWidget(
      TurimApp(
        home: SessionGate(
          session,
          WorkingHoursApi(api),
          ServicesApi(api),
          BusinessesApi(api),
          DiaryApi(api),
          AppointmentsApi(api),
        ),
      ),
    );
    await session.restore();
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  testWidgets('an owner opens the diary and sees the day in order', (
    tester,
  ) async {
    await openHome(tester);
    await tap(tester, 'יומן התורים');

    expect(find.text('היום, יום שלישי 29.12'), findsOneWidget);
    expect(find.text('2 תורים'), findsOneWidget);
    expect(find.text('09:00'), findsOneWidget);
    expect(find.text('נועה'), findsOneWidget);
    expect(find.text('תספורת, עד 09:45'), findsOneWidget);
    expect(find.text('זקן, עד 16:45'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('נועה')).dy,
      lessThan(tester.getTopLeft(find.text('עומר')).dy),
    );
  });

  testWidgets('the owner moves to tomorrow and back', (tester) async {
    tomorrow = [
      {
        'id': '3',
        'starts': '11:00',
        'ends': '11:45',
        'service_name': 'תספורת',
        'customer_name': 'יעל',
      },
    ];
    await openHome(tester);
    await tap(tester, 'יומן התורים');
    expect(find.text('יעל'), findsNothing);

    // The row shows how many appointments a day has before it is chosen.
    await tester.tap(find.bySemanticsLabel('רביעי 30.12, תור אחד'));
    await tester.pumpAndSettle();
    expect(find.text('מחר, יום רביעי 30.12'), findsOneWidget);
    expect(find.text('תור אחד'), findsOneWidget);
    expect(find.text('יעל'), findsOneWidget);
    expect(find.text('נועה'), findsNothing);

    await tester.tap(find.bySemanticsLabel('שלישי 29.12, 2 תורים'));
    await tester.pumpAndSettle();
    expect(find.text('נועה'), findsOneWidget);
    expect(find.text('יעל'), findsNothing);
  });

  testWidgets('the last day can be reached, also when it is empty', (
    tester,
  ) async {
    await openHome(tester);
    await tap(tester, 'יומן התורים');
    final last = find.bySemanticsLabel('שני 11.1, אין');
    await tester.ensureVisible(last);
    await tester.pumpAndSettle();
    await tester.tap(last);
    await tester.pumpAndSettle();
    expect(find.text('יום שני 11.1'), findsOneWidget);
    expect(find.text('אין תורים ביום הזה.'), findsOneWidget);
  });

  testWidgets('one appointment is counted in the singular', (tester) async {
    appointments.removeLast();
    await openHome(tester);
    await tap(tester, 'יומן התורים');
    expect(find.text('תור אחד'), findsOneWidget);
  });

  testWidgets('a day without appointments says so', (tester) async {
    appointments = [];
    await openHome(tester);
    await tap(tester, 'יומן התורים');
    expect(find.text('היום, יום שלישי 29.12'), findsOneWidget);
    expect(find.text('אין תורים ביום הזה.'), findsOneWidget);
  });

  testWidgets('opening the diary again shows a new appointment', (
    tester,
  ) async {
    final later = appointments.removeLast();
    await openHome(tester);
    await tap(tester, 'יומן התורים');
    expect(find.text('עומר'), findsNothing);

    appointments.add(later);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, 'יומן התורים');
    expect(find.text('עומר'), findsOneWidget);
  });

  testWidgets('when the server is down, the owner can retry', (tester) async {
    await openHome(tester);
    down = true;
    await tap(tester, 'יומן התורים');
    expect(find.textContaining('אין חיבור לשרת'), findsOneWidget);

    down = false;
    await tap(tester, 'לנסות שוב');
    expect(find.text('נועה'), findsOneWidget);
  });

  testWidgets('a customer has no diary', (tester) async {
    profile = {'name': 'נועה', 'role': 'customer', 'business_name': null};
    await openHome(tester);
    expect(find.text('קביעת תור'), findsOneWidget);
    expect(find.text('יומן התורים'), findsNothing);
  });
}
