// AI-assisted (Claude), TUR-13. Needs human review.
import 'package:firebase_auth/firebase_auth.dart';

/// A problem that the user should read about, in words that suit the screen.
class AppError implements Exception {
  const AppError(this.message);

  final String message;
}

/// What the app needs from a sign-in service. The tests use a fake one.
abstract class AuthService {
  /// Whether someone is signed in, also from an earlier visit.
  Future<bool> isSignedIn();

  /// The proof of identity that goes with every request to our server.
  Future<String?> token();

  Future<void> signUp(String email, String password);
  Future<void> signIn(String email, String password);
  Future<void> sendPasswordReset(String email);
  Future<void> signOut();
}

/// Firebase keeps the emails and passwords. Our code only passes them on.
class FirebaseAuthService implements AuthService {
  FirebaseAuthService(this._firebase);

  final FirebaseAuth _firebase;

  @override
  Future<bool> isSignedIn() async =>
      await _firebase.authStateChanges().first != null;

  @override
  Future<String?> token() async => _firebase.currentUser?.getIdToken();

  @override
  Future<void> signUp(String email, String password) => _explainErrors(
    () => _firebase.createUserWithEmailAndPassword(
      email: email,
      password: password,
    ),
  );

  @override
  Future<void> signIn(String email, String password) => _explainErrors(
    () =>
        _firebase.signInWithEmailAndPassword(email: email, password: password),
  );

  @override
  Future<void> sendPasswordReset(String email) async {
    try {
      await _explainErrors(
        () => _firebase.sendPasswordResetEmail(email: email),
      );
    } on _UnknownAccount {
      // Say nothing, so that nobody can find out who has an account.
    }
  }

  @override
  Future<void> signOut() => _firebase.signOut();

  Future<void> _explainErrors(Future<void> Function() action) async {
    try {
      await action();
    } on FirebaseAuthException catch (error) {
      if (error.code == 'user-not-found') throw const _UnknownAccount();
      throw AppError(authErrorMessage(error.code));
    }
  }
}

class _UnknownAccount extends AppError {
  const _UnknownAccount() : super(wrongDetailsMessage);
}

const wrongDetailsMessage = 'המייל או הסיסמה לא נכונים.';

/// Turns a Firebase error code into a sentence for the user.
String authErrorMessage(String code) => switch (code) {
  // One message for both cases, so that it does not reveal who has an account.
  'user-not-found' ||
  'wrong-password' ||
  'invalid-credential' ||
  'invalid-login-credentials' => wrongDetailsMessage,
  'email-already-in-use' =>
    'לא הצלחנו להירשם עם המייל הזה. אם כבר נרשמת, אפשר להתחבר.',
  'invalid-email' => 'כתובת המייל לא תקינה.',
  'weak-password' ||
  'password-does-not-meet-requirements' => 'הסיסמה חלשה מדי.',
  'too-many-requests' => 'היו יותר מדי ניסיונות. אפשר לנסות שוב בעוד כמה דקות.',
  'network-request-failed' => 'אין חיבור לאינטרנט.',
  _ => 'משהו השתבש. אפשר לנסות שוב.',
};
