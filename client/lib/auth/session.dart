// AI-assisted (Claude), TUR-13. Needs human review.
import 'package:flutter/foundation.dart';

import 'auth_service.dart';
import 'profile_api.dart';

enum SessionStatus {
  loading,
  signedOut,

  /// The Firebase account exists, but our server has no name and role for it.
  /// It happens when the connection drops in the middle of a sign-up.
  needsProfile,

  /// Signed in, but our server did not answer.
  serverError,
  signedIn,
}

/// Knows who uses the app now. The screens listen to it and change with it.
class Session extends ChangeNotifier {
  Session(this._auth, this._profiles);

  final AuthService _auth;
  final ProfileApi _profiles;

  SessionStatus status = SessionStatus.loading;
  Profile? profile;

  /// The problem to show in [SessionStatus.serverError].
  String errorMessage = '';

  /// Called when the app opens: a user who signed in before stays signed in.
  Future<void> restore() async {
    _change(SessionStatus.loading);
    if (await _auth.isSignedIn()) {
      await _loadProfile();
    } else {
      _change(SessionStatus.signedOut);
    }
  }

  Future<void> signIn(String email, String password) async {
    await _auth.signIn(email, password);
    await _loadProfile();
  }

  Future<void> signUp(String email, String password, Profile profile) async {
    await _auth.signUp(email, password);
    try {
      await createProfile(profile);
    } on AppError {
      _change(SessionStatus.needsProfile);
    }
  }

  Future<void> createProfile(Profile newProfile) async {
    profile = await _profiles.create(newProfile);
    _change(SessionStatus.signedIn);
  }

  Future<void> sendPasswordReset(String email) =>
      _auth.sendPasswordReset(email);

  Future<void> signOut() async {
    await _auth.signOut();
    profile = null;
    _change(SessionStatus.signedOut);
  }

  Future<void> _loadProfile() async {
    try {
      profile = await _profiles.load();
      _change(
        profile == null ? SessionStatus.needsProfile : SessionStatus.signedIn,
      );
    } on AppError catch (error) {
      errorMessage = error.message;
      _change(SessionStatus.serverError);
    }
  }

  void _change(SessionStatus newStatus) {
    status = newStatus;
    notifyListeners();
  }
}
