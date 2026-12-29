// AI-assisted (Claude), TUR-35, TUR-21 and TUR-20. Needs human review.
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
import 'package:turimapp/services/services_api.dart';
import 'package:turimapp/working_hours/working_hours_api.dart';

import 'main_test.dart' show FakeAuth;

void main() {
  late Map<String, Object?> profile;
  late List<Map<String, Object>> appointments;
  late bool down;

  /// The answer to a request that cancels.
  late int cancelStatus;

  /// Where the first appointment can move, and the answers about moving it.
  late List<Object> freeTimes;
  late int freeTimesStatus;
  late int moveStatus;

  /// The times that the client asked to move to.
  late List<Object> moves;

  /// What happens on the server when a request to move arrives.
  void Function()? onMove;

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
        'can_change': true,
        'can_move': true,
      },
      {
        'id': 'a2',
        'day': '2027-01-03',
        'starts': '16:00',
        'ends': '17:00',
        'business': {'id': 'b2', 'name': 'המוסך של סעיד'},
        'service': {'id': 's2', 'name': 'החלפת שמן'},
        'can_change': true,
        'can_move': true,
      },
    ];
    down = false;
    cancelStatus = 204;
    freeTimes = [
      {
        'day': '2026-12-29',
        'times': ['09:15'],
      },
      {
        'day': '2026-12-31',
        'times': ['10:00', '16:00'],
      },
    ];
    freeTimesStatus = moveStatus = 200;
    moves = [];
    onMove = null;
  });

  Future<void> openHome(WidgetTester tester) async {
    final api = ApiClient(
      MockClient((request) async {
        if (down) throw http.ClientException('no connection');
        if (request.method == 'DELETE') {
          if (cancelStatus == 204) {
            final id = request.url.pathSegments.last;
            appointments.removeWhere((appointment) => appointment['id'] == id);
          }
          return http.Response('', cancelStatus);
        }
        if (request.method == 'PUT') {
          final wanted = jsonDecode(request.body) as Map<String, dynamic>;
          moves.add(wanted);
          onMove?.call();
          if (moveStatus == 200) appointments.first.addAll(wanted.cast());
          return http.Response('{}', moveStatus);
        }
        if (request.url.path == '/me/appointments/a1/free-times' &&
            freeTimesStatus != 200) {
          return http.Response('', freeTimesStatus);
        }
        final answer = switch (request.url.path) {
          '/me' => profile,
          '/me/appointments/a1/free-times' => freeTimes,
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

    final first = find.bySemanticsLabel('יום שלישי 29.12 בשעה 09:00');
    final second = find.bySemanticsLabel('יום ראשון 3.1 בשעה 16:00');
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

  // Cancelling (TUR-21)

  final cancelButton = find.widgetWithText(OutlinedButton, 'ביטול התור');
  final confirmButton = find.widgetWithText(FilledButton, 'ביטול התור');

  Future<void> openDialog(WidgetTester tester) async {
    await openHome(tester);
    await tap(tester, 'התורים שלי');
    await tester.tap(cancelButton.first);
    await tester.pumpAndSettle();
  }

  Future<void> confirm(WidgetTester tester) async {
    await tester.tap(confirmButton);
    await tester.pumpAndSettle();
  }

  testWidgets('a customer cancels one appointment', (tester) async {
    await openDialog(tester);
    expect(
      find.textContaining('תספורת, המספרה של דנה\nיום שלישי 29.12'),
      findsOneWidget,
    );
    await confirm(tester);

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('התור בוטל.'), findsOneWidget);
    expect(find.textContaining('המספרה של דנה'), findsNothing);
    expect(find.textContaining('המוסך של סעיד'), findsOneWidget);
  });

  testWidgets('nothing is cancelled without a confirmation', (tester) async {
    await openDialog(tester);
    await tap(tester, 'חזרה');
    expect(appointments, hasLength(2));
    expect(cancelButton, findsNWidgets(2));
  });

  testWidgets('after the deadline there is an explanation and no button', (
    tester,
  ) async {
    appointments.first['can_change'] = false;
    await openHome(tester);
    await tap(tester, 'התורים שלי');
    expect(cancelButton, findsOneWidget);
    expect(
      find.textContaining('לשנות או לבטל באפליקציה. צריך לפנות לעסק'),
      findsOneWidget,
    );
  });

  testWidgets('the deadline passes while the list is open', (tester) async {
    await openDialog(tester);
    cancelStatus = 409;
    appointments.first['can_change'] = false;
    await confirm(tester);
    expect(find.textContaining('צריך לפנות לעסק'), findsOneWidget);

    await tap(tester, 'חזרה');
    expect(find.text('התור בוטל.'), findsNothing);
    expect(cancelButton, findsOneWidget);
    expect(
      find.textContaining('לשנות או לבטל באפליקציה. צריך לפנות לעסק'),
      findsOneWidget,
    );
  });

  testWidgets('an appointment that another tab already cancelled', (
    tester,
  ) async {
    await openDialog(tester);
    cancelStatus = 404;
    appointments.removeAt(0);
    await confirm(tester);
    expect(find.text('התור בוטל.'), findsOneWidget);
    expect(find.textContaining('המספרה של דנה'), findsNothing);
  });

  testWidgets('without a connection, the customer can try again', (
    tester,
  ) async {
    await openDialog(tester);
    down = true;
    await confirm(tester);
    expect(find.textContaining('אין חיבור לשרת'), findsOneWidget);

    down = false;
    await confirm(tester);
    expect(find.text('התור בוטל.'), findsOneWidget);
    expect(appointments, hasLength(1));
  });

  // Moving (TUR-20)

  final moveButton = find.widgetWithText(OutlinedButton, 'שינוי מועד');

  Future<void> openMove(WidgetTester tester) async {
    await openHome(tester);
    await tap(tester, 'התורים שלי');
    await tester.tap(moveButton.first);
    await tester.pumpAndSettle();
  }

  Future<void> chooseTime(WidgetTester tester) async {
    await openMove(tester);
    await tap(tester, 'חמישי\n31.12');
    await tap(tester, '16:00');
  }

  testWidgets('a customer moves an appointment', (tester) async {
    await openMove(tester);
    expect(find.text('תספורת, המספרה של דנה'), findsOneWidget);
    expect(find.textContaining('יום שלישי 29.12 בשעה 09:00'), findsOneWidget);
    expect(find.text('שינוי המועד'), findsNothing);

    await tap(tester, 'חמישי\n31.12');
    await tap(tester, '16:00');
    await tap(tester, 'שינוי המועד');

    expect(moves, [
      {'day': '2026-12-31', 'starts': '16:00'},
    ]);
    expect(find.text('התור עבר ליום חמישי 31.12 בשעה 16:00.'), findsOneWidget);
    expect(find.bySemanticsLabel('יום חמישי 31.12 בשעה 16:00'), findsOneWidget);
    expect(find.bySemanticsLabel('יום שלישי 29.12 בשעה 09:00'), findsNothing);
  });

  testWidgets('going back moves nothing', (tester) async {
    await chooseTime(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(moves, isEmpty);
    expect(find.textContaining('התור עבר'), findsNothing);
    expect(find.bySemanticsLabel('יום שלישי 29.12 בשעה 09:00'), findsOneWidget);
  });

  testWidgets('a new time that was just taken leaves the old one', (
    tester,
  ) async {
    await chooseTime(tester);
    moveStatus = 409;
    onMove = () => freeTimes = [
      {
        'day': '2026-12-31',
        'times': ['10:00'],
      },
    ];
    await tap(tester, 'שינוי המועד');
    expect(
      find.text(
        'השעה 16:00 ביום חמישי 31.12 כבר לא פנויה, והתור נשאר במועד הקודם. '
        'הרשימה עודכנה ואפשר לבחור שעה אחרת.',
      ),
      findsOneWidget,
    );
    expect(find.text('16:00'), findsNothing);

    moveStatus = 200;
    await tap(tester, '10:00');
    await tap(tester, 'שינוי המועד');
    expect(find.bySemanticsLabel('יום חמישי 31.12 בשעה 10:00'), findsOneWidget);
  });

  testWidgets('the deadline passes while the customer chooses', (tester) async {
    await chooseTime(tester);
    moveStatus = 403;
    onMove = () {
      appointments.first['can_change'] = false;
      appointments.first['can_move'] = false;
    };
    await tap(tester, 'שינוי המועד');
    expect(find.textContaining('כבר אי אפשר לשנות את המועד'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('יום שלישי 29.12 בשעה 09:00'), findsOneWidget);
    expect(moveButton, findsOneWidget);
  });

  testWidgets('the deadline passed before the times loaded', (tester) async {
    freeTimesStatus = 403;
    await openMove(tester);
    expect(find.textContaining('כבר אי אפשר לשנות את המועד'), findsOneWidget);
  });

  testWidgets('an appointment that another tab cancelled cannot move', (
    tester,
  ) async {
    await chooseTime(tester);
    moveStatus = 404;
    await tap(tester, 'שינוי המועד');
    expect(find.text('התור הזה כבר לא קיים.'), findsOneWidget);
  });

  testWidgets('without a connection, the customer can try to move again', (
    tester,
  ) async {
    await chooseTime(tester);
    down = true;
    await tap(tester, 'שינוי המועד');
    expect(find.textContaining('אין חיבור לשרת'), findsOneWidget);

    down = false;
    await tap(tester, 'שינוי המועד');
    expect(find.textContaining('התור עבר'), findsOneWidget);
  });

  testWidgets('an appointment of a deleted service can only be cancelled', (
    tester,
  ) async {
    appointments.first['can_move'] = false;
    await openHome(tester);
    await tap(tester, 'התורים שלי');
    expect(find.textContaining('כבר לא מציע את השירות'), findsOneWidget);
    expect(moveButton, findsOneWidget);
    expect(cancelButton, findsNWidgets(2));
  });
}
