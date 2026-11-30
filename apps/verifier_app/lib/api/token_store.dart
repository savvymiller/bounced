import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// A persisted sign-in session's tokens.
class StoredTokens {
  const StoredTokens({required this.idToken, required this.refreshToken});
  final String idToken;
  final String refreshToken;
}

/// Where [AuthSession] persists its tokens across app launches — an
/// interface rather than a bare closure (unlike `getToken`/`scan`
/// elsewhere in this codebase) because it's stateful CRUD, not a single
/// call. [SecureTokenStore.device] wraps the platform Keychain/Keystore
/// via `flutter_secure_storage`; tests inject an in-memory fake instead,
/// so `flutter test` never touches a real secure-storage platform channel.
abstract class SecureTokenStore {
  factory SecureTokenStore.device() = _FlutterSecureTokenStore;

  Future<void> save({required String idToken, required String refreshToken});
  Future<StoredTokens?> read();
  Future<void> clear();
}

class _FlutterSecureTokenStore implements SecureTokenStore {
  static const _idTokenKey = 'tapid.idToken';
  static const _refreshTokenKey = 'tapid.refreshToken';

  final _storage = const FlutterSecureStorage();

  @override
  Future<void> save({
    required String idToken,
    required String refreshToken,
  }) async {
    await _storage.write(key: _idTokenKey, value: idToken);
    await _storage.write(key: _refreshTokenKey, value: refreshToken);
  }

  @override
  Future<StoredTokens?> read() async {
    final idToken = await _storage.read(key: _idTokenKey);
    final refreshToken = await _storage.read(key: _refreshTokenKey);
    if (idToken == null || refreshToken == null) return null;
    return StoredTokens(idToken: idToken, refreshToken: refreshToken);
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: _idTokenKey);
    await _storage.delete(key: _refreshTokenKey);
  }
}
