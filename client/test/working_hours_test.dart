// AI-assisted (Claude), TUR-14. Needs human review.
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
import 'package:turimapp/screens/working_hours_screen.dart';
import 'package:turimapp/services/services_api.dart';
import 'package:turimapp/working_hours/working_hours_api.dart';

import 'main_test.dart' show FakeAuth;

void main() {
  /// What the server keeps.
  late List<Object?> saved;
  late bool down;
  late String role;
  late ApiClient api;

  setUp(() {
    saved = [];
    down = false;
    role = 'owner';
    api = ApiClient(
      MockClient((request) async {
        if (down) throw http.ClientException('no connection');
        if (request.url.path == '/me') {
          return http.Response(
            '{"name": "Dana", "role": "$role", "business_name": "Hair"}',
            200,
          );
        }
        if (request.method == 'PUT') saved = jsonDecode(request.body) as List;
        return http.Response(jsonEncode(saved), 200);
      }),
      'http://server',
      () async => 'token',
    );
  });

  Future<void> openScreen(WidgetTester tester) async {
    // Tall enough to show the whole week.
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      TurimApp(home: WorkingHoursScreen(WorkingHoursApi(api))),
    );
    await tester.pumpAndSettle();
  }

  Finder day(String name) =>
      find.ancestor(of: find.text('יום $name'), matching: find.byType(Card));

  Finder inDay(String name, Finder finder) =>
      find.descendant(of: day(name), matching: finder);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Picks a time in one of the fields of a day, counted from 0. The menu shows
  /// only a few rows around the current time, so pick one that is near it.
  Future<void> pick(
    WidgetTester tester,
    String name,
    int field,
    String time,
  ) async {
    await tap(
      tester,
      inDay(name, find.byType(DropdownButton<String>)).at(field),
    );
    await tap(tester, find.text(time).last);
  }

  final saveButton = find.widgetWithText(FilledButton, 'שמירה');
  bool canSave(WidgetTester tester) =>
      tester.widget<FilledButton>(saveButton).onPressed != null;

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

  testWidgets('an owner opens the screen from home', (tester) async {
    await openHome(tester);
    await tap(tester, find.text('שעות עבודה'));
    expect(find.byType(WorkingHoursScreen), findsOneWidget);
  });

  testWidgets('a customer has no working hours button', (tester) async {
    role = 'customer';
    await openHome(tester);
    expect(find.text('שעות עבודה'), findsNothing);
  });

  testWidgets('a new owner opens a day, changes an hour and saves', (
    tester,
  ) async {
    await openScreen(tester);
    expect(find.text('סגור'), findsNWidgets(7));

    await tap(tester, inDay('ראשון', find.byType(Switch)));
    await pick(tester, 'ראשון', 0, '09:30');
    await tap(tester, saveButton);

    expect(find.text('שעות העבודה נשמרו.'), findsOneWidget);
    expect(saved, [
      {'weekday': 7, 'opens': '09:30', 'closes': '17:00'},
    ]);

    await tap(tester, inDay('שני', find.byType(Switch)));
    expect(find.text('שעות העבודה נשמרו.'), findsNothing);
  });

  testWidgets('saved hours are shown on the right day', (tester) async {
    saved = [
      {'weekday': 5, 'opens': '08:00', 'closes': '13:00'},
    ];
    await openScreen(tester);

    expect(inDay('שישי', find.text('08:00')), findsOneWidget);
    expect(inDay('שישי', find.text('13:00')), findsOneWidget);
    expect(find.text('סגור'), findsNWidgets(6));
  });

  testWidgets('a day can get a break, and lose it again', (tester) async {
    saved = [
      {'weekday': 1, 'opens': '09:00', 'closes': '13:00'},
    ];
    await openScreen(tester);

    await tap(tester, inDay('שני', find.textContaining('עוד שעות')));
    await tap(tester, saveButton);
    expect(saved, [
      {'weekday': 1, 'opens': '09:00', 'closes': '13:00'},
      {'weekday': 1, 'opens': '14:00', 'closes': '16:00'},
    ]);

    await tap(tester, inDay('שני', find.byIcon(Icons.delete_outline)).first);
    await tap(tester, saveButton);
    expect(saved, [
      {'weekday': 1, 'opens': '14:00', 'closes': '16:00'},
    ]);
  });

  testWidgets('closing a day removes its hours', (tester) async {
    saved = [
      {'weekday': 6, 'opens': '09:00', 'closes': '13:00'},
    ];
    await openScreen(tester);

    await tap(tester, inDay('שבת', find.byType(Switch)));
    await tap(tester, saveButton);
    expect(saved, isEmpty);
  });

  testWidgets('a mistake is explained and cannot be saved', (tester) async {
    saved = [
      {'weekday': 7, 'opens': '09:00', 'closes': '09:15'},
    ];
    await openScreen(tester);
    expect(canSave(tester), isTrue);

    await pick(tester, 'ראשון', 0, '09:30');
    expect(find.textContaining('אחרי שעת הפתיחה'), findsOneWidget);
    expect(canSave(tester), isFalse);
  });

  testWidgets('when the server is down, nothing is lost', (tester) async {
    down = true;
    await openScreen(tester);
    expect(find.textContaining('אין חיבור לשרת'), findsOneWidget);

    down = false;
    await tap(tester, find.text('לנסות שוב'));
    await tap(tester, inDay('ראשון', find.byType(Switch)));

    down = true;
    await tap(tester, saveButton);
    expect(find.textContaining('אין חיבור לשרת'), findsOneWidget);
    expect(inDay('ראשון', find.text('09:00')), findsOneWidget);

    down = false;
    await tap(tester, saveButton);
    expect(saved, hasLength(1));
  });

  test('dayError finds overlaps, also when the ranges are out of order', () {
    const morning = (opens: '09:00', closes: '13:00');
    const noon = (opens: '12:45', closes: '15:00');
    const evening = (opens: '13:00', closes: '19:00');

    expect(dayError([evening, morning]), isNull);
    expect(dayError([noon, morning]), 'יש חפיפה בין השעות.');
  });
}
