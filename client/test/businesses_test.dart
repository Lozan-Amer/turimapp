// AI-assisted (Claude), TUR-34. Needs human review.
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
import 'package:turimapp/screens/businesses_screen.dart';
import 'package:turimapp/services/services_api.dart';
import 'package:turimapp/working_hours/working_hours_api.dart';

import 'main_test.dart' show FakeAuth;

void main() {
  late List<Map<String, Object?>> businesses;
  late Map<String, Object?> profile;
  late bool down;
  late ApiClient api;

  setUp(() {
    businesses = [
      {'id': '1', 'name': 'המוסך של סעיד'},
      {'id': '2', 'name': 'המספרה של דנה'},
    ];
    profile = {'name': 'נועה', 'role': 'customer', 'business_name': null};
    down = false;
    api = ApiClient(
      MockClient((request) async {
        if (down) throw http.ClientException('no connection');
        final answer = switch (request.url.path) {
          '/businesses' => businesses,
          '/me' => profile,
          _ => <Object>[], // the services of a business
        };
        return http.Response.bytes(utf8.encode(jsonEncode(answer)), 200);
      }),
      'http://server',
      () async => 'token',
    );
  });

  Future<void> openScreen(WidgetTester tester) async {
    await tester.pumpWidget(
      TurimApp(home: BusinessesScreen(BusinessesApi(api))),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openHome(WidgetTester tester) async {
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

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('a customer goes from home to the list and chooses a business', (
    tester,
  ) async {
    await openHome(tester);
    await tap(tester, find.text('קביעת תור'));
    expect(find.text('המוסך של סעיד'), findsOneWidget);

    await tap(tester, find.text('המספרה של דנה'));
    expect(find.widgetWithText(AppBar, 'המספרה של דנה'), findsOneWidget);
    expect(find.text('המוסך של סעיד'), findsNothing);
  });

  testWidgets('an owner has no list of businesses', (tester) async {
    profile = {'name': 'דנה', 'role': 'owner', 'business_name': 'המספרה'};
    await openHome(tester);
    expect(find.text('קביעת תור'), findsNothing);
  });

  testWidgets('without businesses, the screen says so', (tester) async {
    businesses = [];
    await openScreen(tester);
    expect(find.text('עוד אין עסקים באפליקציה.'), findsOneWidget);
  });

  testWidgets('when the server is down, the customer can retry', (
    tester,
  ) async {
    down = true;
    await openScreen(tester);
    expect(find.textContaining('אין חיבור לשרת'), findsOneWidget);

    down = false;
    await tap(tester, find.text('לנסות שוב'));
    expect(find.text('המוסך של סעיד'), findsOneWidget);
  });
}
