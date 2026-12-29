// AI-assisted (Claude), TUR-13. Needs human review.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:turimapp/api_client.dart';
import 'package:turimapp/appointments/appointments_api.dart';
import 'package:turimapp/auth/auth_service.dart';
import 'package:turimapp/auth/profile_api.dart';
import 'package:turimapp/auth/session.dart';
import 'package:turimapp/businesses/businesses_api.dart';
import 'package:turimapp/diary/diary_api.dart';
import 'package:turimapp/main.dart';
import 'package:turimapp/screens/message_screen.dart';
import 'package:turimapp/services/services_api.dart';
import 'package:turimapp/working_hours/working_hours_api.dart';

/// Keeps accounts in memory, instead of Firebase.
class FakeAuth implements AuthService {
  final accounts = <String, String>{};
  final resetEmails = <String>[];
  String? user;

  @override
  Future<bool> isSignedIn() async => user != null;

  @override
  Future<String?> token() async => 'token-of-$user';

  @override
  Future<void> signUp(String email, String password) async {
    if (accounts.containsKey(email)) {
      throw AppError(authErrorMessage('email-already-in-use'));
    }
    accounts[email] = password;
    user = email;
  }

  @override
  Future<void> signIn(String email, String password) async {
    if (accounts[email] != password) {
      throw AppError(authErrorMessage('invalid-credential'));
    }
    user = email;
  }

  @override
  Future<void> sendPasswordReset(String email) async => resetEmails.add(email);

  @override
  Future<void> signOut() async => user = null;
}

/// Answers like server/app/main.py.
class FakeServer {
  final profiles = <String, String>{};
  bool down = false;

  late final client = MockClient((request) async {
    if (down) throw http.ClientException('no connection');
    final token = request.headers['Authorization']!;
    if (request.url.path == '/me/business') {
      final name = (jsonDecode(request.body) as Map)['name'];
      final old = jsonDecode(profiles[token]!) as Map;
      profiles[token] = jsonEncode({...old, 'business_name': name});
      return http.Response('{}', 200);
    }
    if (request.method == 'POST') {
      if (profiles.containsKey(token)) return http.Response('{}', 409);
      profiles[token] = request.body;
    }
    final profile = profiles[token];
    if (profile == null) return http.Response('{}', 404);
    return http.Response.bytes(utf8.encode(profile), 200);
  });
}

void main() {
  late FakeAuth auth;
  late FakeServer server;
  late ApiClient apiClient;
  late Session session;

  setUp(() {
    auth = FakeAuth();
    server = FakeServer();
    apiClient = ApiClient(server.client, 'http://server', auth.token);
    session = Session(auth, ProfileApi(apiClient));
  });

  Future<void> openApp(WidgetTester tester) async {
    await tester.pumpWidget(
      TurimApp(
        home: SessionGate(
          session,
          WorkingHoursApi(apiClient),
          ServicesApi(apiClient),
          BusinessesApi(apiClient),
          DiaryApi(apiClient),
          AppointmentsApi(apiClient),
        ),
      ),
    );
    await session.restore();
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester, String label, String text) =>
      tester.enterText(find.widgetWithText(TextFormField, label), text);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder button(String label) => find.widgetWithText(FilledButton, label);

  Future<void> signUp(WidgetTester tester, {bool owner = false}) async {
    await tap(tester, find.text('אין לי חשבון, להרשמה'));
    if (owner) await tap(tester, find.text('בעל/ת עסק'));
    await fill(tester, 'שם', 'דנה');
    if (owner) await fill(tester, 'שם העסק', 'המספרה של דנה');
    await fill(tester, 'מייל', 'dana@example.com');
    await fill(tester, 'סיסמה', 'password1');
    await tap(tester, button('הרשמה'));
  }

  testWidgets('a customer signs up, signs out and signs in', (tester) async {
    await openApp(tester);
    await signUp(tester);
    expect(find.text('שלום דנה'), findsOneWidget);
    expect(find.textContaining('חשבון של לקוח/ה'), findsOneWidget);

    await tap(tester, find.text('התנתקות'));
    expect(find.text('התחברות ל-TurimApp'), findsOneWidget);
    expect(auth.user, isNull);

    await fill(tester, 'מייל', 'dana@example.com');
    await fill(tester, 'סיסמה', 'password1');
    await tester.testTextInput.receiveAction(TextInputAction.done); // Enter
    await tester.pumpAndSettle();
    expect(find.text('שלום דנה'), findsOneWidget);
  });

  testWidgets('a business owner signs up as an owner', (tester) async {
    await openApp(tester);
    await signUp(tester, owner: true);

    expect(find.textContaining('חשבון של בעל/ת עסק'), findsOneWidget);
    expect(jsonDecode(server.profiles.values.single), {
      'name': 'דנה',
      'role': 'owner',
      'business_name': 'המספרה של דנה',
    });
    expect(find.text('המספרה של דנה'), findsOneWidget);
  });

  testWidgets('an owner cannot sign up without a business name', (
    tester,
  ) async {
    await openApp(tester);
    await tap(tester, find.text('אין לי חשבון, להרשמה'));
    expect(find.text('שם העסק'), findsNothing);
    await tap(tester, find.text('בעל/ת עסק'));
    await tap(tester, button('הרשמה'));

    expect(find.text('צריך למלא את שם העסק.'), findsOneWidget);
    expect(auth.accounts, isEmpty);
  });

  testWidgets('a business name typed before switching to customer is dropped', (
    tester,
  ) async {
    await openApp(tester);
    await tap(tester, find.text('אין לי חשבון, להרשמה'));
    await tap(tester, find.text('בעל/ת עסק'));
    await fill(tester, 'שם העסק', 'המספרה');
    await tap(tester, find.text('לקוח/ה'));
    await fill(tester, 'שם', 'נועה');
    await fill(tester, 'מייל', 'noa@example.com');
    await fill(tester, 'סיסמה', 'password1');
    await tap(tester, button('הרשמה'));

    expect(jsonDecode(server.profiles.values.single), {
      'name': 'נועה',
      'role': 'customer',
    });
  });

  testWidgets('an owner from before TUR-34 gives the business name once', (
    tester,
  ) async {
    auth.user = 'saeed@example.com';
    server.profiles['Bearer token-of-saeed@example.com'] =
        '{"name": "סעיד", "role": "owner", "business_name": null}';
    await openApp(tester);
    expect(find.text('איך קוראים לעסק?'), findsOneWidget);
    await tap(tester, button('שמירה'));
    expect(find.text('צריך למלא את שם העסק.'), findsOneWidget);

    await fill(tester, 'שם העסק', ' המספרה של סעיד ');
    server.down = true;
    await tap(tester, button('שמירה'));
    expect(find.textContaining('אין חיבור לשרת'), findsOneWidget);

    server.down = false;
    await tap(tester, button('שמירה'));
    expect(find.text('שלום סעיד'), findsOneWidget);
    expect(find.text('המספרה של סעיד'), findsOneWidget);

    await session.restore();
    await tester.pumpAndSettle();
    expect(find.text('שלום סעיד'), findsOneWidget);
  });

  testWidgets('a returning user stays signed in', (tester) async {
    auth.user = 'dana@example.com';
    server.profiles['Bearer token-of-dana@example.com'] =
        '{"name": "דנה", "role": "customer"}';
    await openApp(tester);

    expect(find.text('שלום דנה'), findsOneWidget);
  });

  testWidgets('wrong input shows what to fix and sends nothing', (
    tester,
  ) async {
    await openApp(tester);
    await tap(tester, button('התחברות'));
    expect(find.text('צריך כתובת מייל תקינה.'), findsOneWidget);
    expect(find.text('צריך למלא סיסמה.'), findsOneWidget);

    await tap(tester, find.text('אין לי חשבון, להרשמה'));
    await fill(tester, 'סיסמה', 'short');
    await tap(tester, button('הרשמה'));
    expect(find.text('צריך למלא שם.'), findsOneWidget);
    expect(find.text('צריך לפחות 8 תווים.'), findsOneWidget);
    expect(auth.accounts, isEmpty);
  });

  testWidgets('a wrong password and an unknown email look the same', (
    tester,
  ) async {
    auth.accounts['dana@example.com'] = 'password1';
    await openApp(tester);

    for (final email in ['dana@example.com', 'nobody@example.com']) {
      await fill(tester, 'מייל', email);
      await fill(tester, 'סיסמה', 'wrong-password');
      await tap(tester, button('התחברות'));
      expect(find.text(wrongDetailsMessage), findsOneWidget);
    }
  });

  testWidgets('a sign-up that lost the server can be finished', (tester) async {
    server.down = true;
    await openApp(tester);
    await signUp(tester);
    expect(find.text('עוד צעד אחד'), findsOneWidget);

    await fill(tester, 'שם', 'דנה');
    await tap(tester, button('שמירה'));
    expect(find.textContaining('אין חיבור לשרת'), findsOneWidget);

    server.down = false;
    await tap(tester, button('שמירה'));
    expect(find.text('שלום דנה'), findsOneWidget);
  });

  testWidgets('an owner finishes a sign-up that lost the server', (
    tester,
  ) async {
    server.down = true;
    await openApp(tester);
    await signUp(tester, owner: true);
    server.down = false;

    await fill(tester, 'שם', 'דנה');
    await tap(tester, find.text('בעל/ת עסק'));
    await fill(tester, 'שם העסק', 'המספרה של דנה');
    await tap(tester, button('שמירה'));
    expect(find.text('שלום דנה'), findsOneWidget);
    expect(find.text('המספרה של דנה'), findsOneWidget);
  });

  testWidgets('when the server is down, the user can retry', (tester) async {
    auth.user = 'dana@example.com';
    server.profiles['Bearer token-of-dana@example.com'] =
        '{"name": "דנה", "role": "customer"}';
    server.down = true;
    await openApp(tester);
    expect(find.textContaining('אין חיבור לשרת'), findsOneWidget);

    server.down = false;
    await tap(tester, button('לנסות שוב'));
    expect(find.text('שלום דנה'), findsOneWidget);
  });

  testWidgets('password reset does not say whether the account exists', (
    tester,
  ) async {
    await openApp(tester);
    await tap(tester, find.text('שכחתי סיסמה'));
    await fill(tester, 'מייל', 'nobody@example.com');
    await tap(tester, button('שליחת קישור למייל'));

    expect(auth.resetEmails, ['nobody@example.com']);
    expect(find.textContaining('אם יש חשבון'), findsOneWidget);
    expect(find.text('התחברות ל-TurimApp'), findsOneWidget);
  });

  testWidgets('a missing configuration is explained', (tester) async {
    await tester.pumpWidget(const TurimApp(home: MessageScreen('הודעה')));
    expect(find.text('הודעה'), findsOneWidget);
  });

  test('a profile that already exists is loaded, not created again', () async {
    auth.user = 'dana@example.com';
    server.profiles['Bearer token-of-dana@example.com'] =
        '{"name": "דנה", "role": "owner"}';
    final api = ProfileApi(apiClient);

    final profile = await api.create(
      const Profile(name: 'דנה', role: Role.customer),
    );
    expect(profile.role, Role.owner);
  });
}
