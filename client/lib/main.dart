// AI-assisted (Claude), TUR-13. Needs human review.
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'api_client.dart';
import 'appointments/appointments_api.dart';
import 'auth/auth_service.dart';
import 'auth/profile_api.dart';
import 'auth/session.dart';
import 'businesses/businesses_api.dart';
import 'config.dart';
import 'diary/diary_api.dart';
import 'screens/auth_screen.dart';
import 'screens/business_name_screen.dart';
import 'screens/home_screen.dart';
import 'screens/message_screen.dart';
import 'screens/profile_screen.dart';
import 'services/services_api.dart';
import 'working_hours/working_hours_api.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!hasFirebaseConfig) {
    runApp(
      const TurimApp(
        home: MessageScreen(
          'חסרות הגדרות Firebase. ההסבר נמצא ב-client/README.md.',
        ),
      ),
    );
    return;
  }
  await Firebase.initializeApp(options: firebaseOptions);
  final auth = FirebaseAuthService(FirebaseAuth.instance);
  final api = ApiClient(http.Client(), apiUrl, auth.token);
  final session = Session(auth, ProfileApi(api));
  runApp(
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
}

class TurimApp extends StatelessWidget {
  const TurimApp({required this.home, super.key});

  final Widget home;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TurimApp',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.teal,
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
        ),
      ),
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: home,
    );
  }
}

/// Shows the screen that fits the session, and nothing else.
///
/// Hiding a screen is not the protection: the server checks every request.
class SessionGate extends StatelessWidget {
  const SessionGate(
    this.session,
    this.workingHours,
    this.services,
    this.businesses,
    this.diary,
    this.appointments, {
    super.key,
  });

  final Session session;
  final WorkingHoursApi workingHours;
  final ServicesApi services;
  final BusinessesApi businesses;
  final DiaryApi diary;
  final AppointmentsApi appointments;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) => switch (session.status) {
        SessionStatus.loading => const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
        SessionStatus.signedOut => AuthScreen(session),
        SessionStatus.needsProfile => ProfileScreen(session),
        SessionStatus.needsBusinessName => BusinessNameScreen(session),
        SessionStatus.serverError => MessageScreen(
          session.errorMessage,
          onRetry: session.restore,
          onSignOut: session.signOut,
        ),
        SessionStatus.signedIn => HomeScreen(
          session,
          workingHours,
          services,
          businesses,
          diary,
          appointments,
        ),
      },
    );
  }
}
