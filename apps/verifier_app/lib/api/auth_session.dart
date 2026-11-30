import 'package:flutter/foundation.dart';

import 'token_store.dart';

/// Holds the current signed-in session's ID token in memory, and — when a
/// [SecureTokenStore] is supplied — persists it (plus a refresh token)
/// across app launches via [restore].
///
/// A [ChangeNotifier] so the router and anything else that cares can react
/// to sign-in/sign-out/restore as it happens, rather than reading a value
/// frozen at app launch.
class AuthSession extends ChangeNotifier {
  AuthSession({this.tokenStore});

  final SecureTokenStore? tokenStore;

  String? _idToken;
  bool _isRestoring = false;

  bool get isSignedIn => _idToken != null;
  String? get idToken => _idToken;

  /// True from construction (when a [SecureTokenStore] was supplied) until
  /// [restore] finishes — the router should show a loading state rather
  /// than flashing the sign-in screen while this resolves.
  bool get isRestoring => _isRestoring;

  Future<void> signIn({
    required String idToken,
    required String refreshToken,
  }) async {
    _idToken = idToken;
    notifyListeners();
    await tokenStore?.save(idToken: idToken, refreshToken: refreshToken);
  }

  Future<void> signOut() async {
    _idToken = null;
    notifyListeners();
    await tokenStore?.clear();
  }

  /// Attempts to silently re-establish a session from whatever's in the
  /// token store, using [refreshIdToken] (normally
  /// `CognitoAuthClient.refresh`) to mint a fresh ID token rather than
  /// trusting a possibly-stale persisted one. No-ops if there's nothing
  /// stored. Clears the store and leaves the session signed out if the
  /// refresh token has expired, been revoked, or the call otherwise fails.
  ///
  /// Call this once at startup, without awaiting it before `runApp()` —
  /// [isRestoring] covers the gap instead of blocking the first frame.
  Future<void> restore({
    required Future<String> Function(String refreshToken) refreshIdToken,
  }) async {
    _isRestoring = true;
    notifyListeners();

    final stored = await tokenStore?.read();
    if (stored == null) {
      _isRestoring = false;
      notifyListeners();
      return;
    }

    try {
      final freshIdToken = await refreshIdToken(stored.refreshToken);
      await signIn(idToken: freshIdToken, refreshToken: stored.refreshToken);
    } catch (_) {
      await tokenStore?.clear();
    }

    _isRestoring = false;
    notifyListeners();
  }
}
