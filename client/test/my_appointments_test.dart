// AI-assisted (Claude), TUR-35. Needs human review.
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
  late List<Map<String, Object>> appointments;
  late bool down;

  setUp(() {
    profile = {'name': 'נועה', 'role': 'customer', 'business_name': null};
    appointments = [
      {
        'id': 'a1',
        // 2026-12-29 is a Tuesday.
        'day': '2026-12-29',
        'starts': '09:00',
        'ends': '09:45',
        'business': {'id': 'b1', 'name': 'המספרה של דנה'},
        'service': {'id': 's1', 'name': 'תספורת'},
      },
      {
        'id': 'a2',
        'day': '2027-01-03',
        'starts': '16:00',
        'ends': '17:00',
        'business': {'id': 'b2', 'name': 'המוסך של סעיד'},
        'service': {'id': 's2', 'name': 'החלפת שמן'},
      },
    ];
    down = false;
  });

  Future<void> openHome(WidgetTester tester) async {
    final api = ApiClient(
      MockClient((request) async {
        if (down) throw http.ClientException('no connection');
        final answer = switch (request.url.path) {
          '/me' => profile,
          '/me/appointments' => appointments,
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
    final session = Session(FakeAuth()..user = 'noa', ProfileApi(api));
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

  testWidgets('a customer sees the coming appointments in order', (
    tester,
  ) async {
    await openHome(tester);
    await tap(tester, 'התורים שלי');

    final first = find.text('יום שלישי 29.12 בשעה 09:00');
    final second = find.text('יום ראשון 3.1 בשעה 16:00');
    expect(find.text('המספרה של דנה\nתספורת, עד 09:45'), findsOneWidget);
    expect(find.text('המוסך של סעיד\nהחלפת שמן, עד 17:00'), findsOneWidget);
    expect(tester.getTopLeft(first).dy, lessThan(tester.getTopLeft(second).dy));
  });

  testWidgets('a customer without appointments is told so', (tester) async {
    appointments = [];
    await openHome(tester);
    await tap(tester, 'התורים שלי');
    expect(find.text('אין לך תורים קרובים.'), findsOneWidget);
  });

  testWidgets('opening the list again shows a new appointment', (tester) async {
    final later = appointments.removeLast();
    await openHome(tester);
    await tap(tester, 'התורים שלי');
    expect(find.textContaining('המוסך של סעיד'), findsNothing);

    appointments.add(later);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, 'התורים שלי');
    expect(find.textContaining('המוסך של סעיד'), findsOneWidget);
  });

  testWidgets('when the server is down, the customer can retry', (
    tester,
  ) async {
    await openHome(tester);
    down = true;
    await tap(tester, 'התורים שלי');
    expect(find.textContaining('אין חיבור לשרת'), findsOneWidget);

    down = false;
    await tap(tester, 'לנסות שוב');
    expect(find.textContaining('המספרה של דנה'), findsOneWidget);
  });

  testWidgets('an owner does not have this list', (tester) async {
    profile = {'name': 'דנה', 'role': 'owner', 'business_name': 'המספרה'};
    await openHome(tester);
    expect(find.text('התורים של היום'), findsOneWidget);
    expect(find.text('התורים שלי'), findsNothing);
  });
}
