// AI-assisted (Claude), TUR-15. Needs human review.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:turimapp/api_client.dart';
import 'package:turimapp/appointments/appointments_api.dart';
import 'package:turimapp/auth/profile_api.dart';
import 'package:turimapp/auth/session.dart';
import 'package:turimapp/businesses/businesses_api.dart';
import 'package:turimapp/diary/diary_api.dart';
import 'package:turimapp/main.dart';
import 'package:turimapp/screens/services_screen.dart';
import 'package:turimapp/services/services_api.dart';
import 'package:turimapp/working_hours/working_hours_api.dart';

import 'main_test.dart' show FakeAuth;

void main() {
  /// What the server keeps: the services by id.
  late Map<String, Map<String, Object?>> saved;
  late bool down;
  late String role;
  late ApiClient api;

  http.Response answer(http.Request request) {
    final path = request.url.pathSegments;
    if (path.length == 1) {
      return http.Response(
        '{"name": "Dana", "role": "$role", "business_name": "Hair"}',
        200,
      );
    }
    if (request.method == 'GET') {
      return http.Response.bytes(
        utf8.encode(
          jsonEncode([
            for (final MapEntry(key: id, value: service) in saved.entries)
              {'id': id, ...service},
          ]),
        ),
        200,
      );
    }
    final id = path.length == 3 ? path.last : 'new';
    if (path.length == 3 && !saved.containsKey(id)) {
      return http.Response('{}', 404);
    }
    if (request.method == 'DELETE') {
      saved.remove(id);
      return http.Response('', 204);
    }
    final service = (jsonDecode(request.body) as Map).cast<String, Object?>();
    if (saved.entries.any(
      (other) => other.key != id && other.value['name'] == service['name'],
    )) {
      return http.Response('{}', 409);
    }
    saved[id] = service;
    return http.Response('{}', request.method == 'POST' ? 201 : 200);
  }

  setUp(() {
    saved = {};
    down = false;
    role = 'owner';
    api = ApiClient(
      MockClient((request) async {
        if (down) throw http.ClientException('no connection');
        return answer(request);
      }),
      'http://server',
      () async => 'token',
    );
  });

  Future<void> openScreen(WidgetTester tester) async {
    await tester.pumpWidget(TurimApp(home: ServicesScreen(ServicesApi(api))));
    await tester.pumpAndSettle();
  }

  Future<void> openHome(WidgetTester tester) async {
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

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  const haircut = {'name': 'תספורת', 'duration_minutes': 45};
  final nameField = find.byType(TextFormField);

  testWidgets('an owner opens the screen from home', (tester) async {
    await openHome(tester);
    await tap(tester, find.text('שירותים'));
    expect(find.byType(ServicesScreen), findsOneWidget);
    expect(find.text('עוד אין שירותים.'), findsOneWidget);
  });

  testWidgets('a customer has no services button', (tester) async {
    role = 'customer';
    await openHome(tester);
    expect(find.text('שירותים'), findsNothing);
  });

  testWidgets('an owner adds a service and picks its duration', (tester) async {
    await openScreen(tester);
    await tap(tester, find.text('הוספת שירות'));
    await tester.enterText(nameField, ' תספורת ');
    await tap(tester, find.text('30 דקות'));
    await tap(tester, find.text('45 דקות').last);
    await tap(tester, find.text('שמירה'));

    expect(saved.values, [haircut]);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('תספורת'), findsOneWidget);
    expect(find.text('45 דקות'), findsOneWidget);
  });

  testWidgets('a service without a name is not saved', (tester) async {
    await openScreen(tester);
    await tap(tester, find.text('הוספת שירות'));
    await tester.enterText(nameField, '  ');
    await tap(tester, find.text('שמירה'));

    expect(find.text('צריך למלא שם.'), findsOneWidget);
    expect(saved, isEmpty);
  });

  testWidgets('editing starts from the saved details', (tester) async {
    saved = {'1': haircut};
    await openScreen(tester);
    await tap(tester, find.byTooltip('עריכת תספורת'));
    expect(find.widgetWithText(AlertDialog, '45 דקות'), findsOneWidget);
    await tester.enterText(nameField, 'תספורת וזקן');
    await tap(tester, find.text('שמירה'));

    expect(saved, {
      '1': {'name': 'תספורת וזקן', 'duration_minutes': 45},
    });
    expect(find.text('תספורת וזקן'), findsOneWidget);
  });

  testWidgets('a name that is already in use is explained', (tester) async {
    saved = {'1': haircut};
    await openScreen(tester);
    await tap(tester, find.text('הוספת שירות'));
    await tester.enterText(nameField, 'תספורת');
    await tap(tester, find.text('שמירה'));

    expect(find.text('כבר יש שירות בשם הזה.'), findsOneWidget);
    expect(saved, hasLength(1));
  });

  testWidgets('deleting asks first', (tester) async {
    saved = {'1': haircut};
    await openScreen(tester);

    await tap(tester, find.byTooltip('מחיקת תספורת'));
    await tap(tester, find.text('ביטול'));
    expect(saved, hasLength(1));

    await tap(tester, find.byTooltip('מחיקת תספורת'));
    await tap(tester, find.text('מחיקה'));
    expect(saved, isEmpty);
    expect(find.text('עוד אין שירותים.'), findsOneWidget);
  });

  testWidgets('a service that another tab deleted', (tester) async {
    saved = {'1': haircut};
    await openScreen(tester);
    saved = {};

    await tap(tester, find.byTooltip('עריכת תספורת'));
    await tap(tester, find.text('שמירה'));
    expect(find.text('השירות הזה כבר נמחק.'), findsOneWidget);
    await tap(tester, find.text('ביטול'));

    await tap(tester, find.byTooltip('מחיקת תספורת'));
    await tap(tester, find.text('מחיקה'));
    expect(find.text('עוד אין שירותים.'), findsOneWidget);
  });

  testWidgets('when the server is down, nothing is lost', (tester) async {
    down = true;
    await openScreen(tester);
    expect(find.textContaining('אין חיבור לשרת'), findsOneWidget);

    down = false;
    await tap(tester, find.text('לנסות שוב'));
    await tap(tester, find.text('הוספת שירות'));
    await tester.enterText(nameField, 'צבע');

    down = true;
    await tap(tester, find.text('שמירה'));
    expect(find.textContaining('אין חיבור לשרת'), findsOneWidget);
    expect(find.text('צבע'), findsOneWidget);

    down = false;
    await tap(tester, find.text('שמירה'));
    expect(saved, hasLength(1));
  });

  test('durationText', () {
    expect([15, 45, 60, 75, 90, 105, 120, 150, 180, 480].map(durationText), [
      '15 דקות',
      '45 דקות',
      'שעה',
      'שעה ורבע',
      'שעה וחצי',
      'שעה ו-45 דקות',
      'שעתיים',
      'שעתיים וחצי',
      '3 שעות',
      '8 שעות',
    ]);
  });
}
