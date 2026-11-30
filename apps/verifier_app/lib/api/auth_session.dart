import 'package:flutter/foundation.dart';

/// Holds the current signed-in session's ID token in memory — not
/// persisted across app launches (a demo-scoped simplification; real
/// persistence/refresh-token handling is future work, not an oversight).
///
/// A [ChangeNotifier] so the router and anything else that cares can react
/// to sign-in/sign-out as it happens, rather than reading a value frozen
/// at app launch.
class AuthSession extends ChangeNotifier {
  String? _idToken;

  bool get isSignedIn => _idToken != null;
  String? get idToken => _idToken;

  void signIn({required String idToken}) {
    _idToken = idToken;
    notifyListeners();
  }

  void signOut() {
    _idToken = null;
    notifyListeners();
  }
}
