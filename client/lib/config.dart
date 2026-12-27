// AI-assisted (Claude), TUR-13. Needs human review.
import 'package:firebase_core/firebase_core.dart';

// The values come from config/dev.json when the app is built:
// flutter run -d chrome --web-port 8080 --dart-define-from-file=config/dev.json
const apiUrl = String.fromEnvironment(
  'API_URL',
  defaultValue: 'http://localhost:8000',
);

const firebaseOptions = FirebaseOptions(
  apiKey: String.fromEnvironment('FIREBASE_API_KEY'),
  appId: String.fromEnvironment('FIREBASE_APP_ID'),
  messagingSenderId: String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID'),
  projectId: String.fromEnvironment('FIREBASE_PROJECT_ID'),
  authDomain: String.fromEnvironment('FIREBASE_AUTH_DOMAIN'),
);

bool get hasFirebaseConfig =>
    firebaseOptions.apiKey.isNotEmpty &&
    firebaseOptions.appId.isNotEmpty &&
    firebaseOptions.projectId.isNotEmpty;
