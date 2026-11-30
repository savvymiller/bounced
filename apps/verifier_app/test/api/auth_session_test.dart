import 'package:flutter_test/flutter_test.dart';
import 'package:verifier_app/api/auth_session.dart';
import 'package:verifier_app/api/token_store.dart';

class _FakeTokenStore implements SecureTokenStore {
  StoredTokens? stored;

  @override
  Future<void> save({
    required String idToken,
    required String refreshToken,
  }) async {
    stored = StoredTokens(idToken: idToken, refreshToken: refreshToken);
  }

  @override
  Future<StoredTokens?> read() async => stored;

  @override
  Future<void> clear() async => stored = null;
}

void main() {
  test('starts signed out', () {
    final session = AuthSession();
    expect(session.isSignedIn, isFalse);
    expect(session.idToken, isNull);
  });

  test('signIn stores the token and notifies listeners', () async {
    final session = AuthSession();
    var notified = 0;
    session.addListener(() => notified++);

    await session.signIn(idToken: 'abc.def.ghi', refreshToken: 'rt-1');

    expect(session.isSignedIn, isTrue);
    expect(session.idToken, 'abc.def.ghi');
    expect(notified, 1);
  });

  test('signOut clears the token and notifies listeners', () async {
    final session = AuthSession();
    await session.signIn(idToken: 'abc.def.ghi', refreshToken: 'rt-1');
    var notified = 0;
    session.addListener(() => notified++);

    await session.signOut();

    expect(session.isSignedIn, isFalse);
    expect(session.idToken, isNull);
    expect(notified, 1);
  });

  test('signIn persists both tokens when a token store is supplied', () async {
    final store = _FakeTokenStore();
    final session = AuthSession(tokenStore: store);

    await session.signIn(idToken: 'abc.def.ghi', refreshToken: 'rt-1');

    expect(store.stored?.idToken, 'abc.def.ghi');
    expect(store.stored?.refreshToken, 'rt-1');
  });

  test('signOut clears a supplied token store', () async {
    final store = _FakeTokenStore();
    final session = AuthSession(tokenStore: store);
    await session.signIn(idToken: 'abc.def.ghi', refreshToken: 'rt-1');

    await session.signOut();

    expect(store.stored, isNull);
  });

  group('restore', () {
    test('no-ops when nothing is stored', () async {
      final session = AuthSession(tokenStore: _FakeTokenStore());

      await session.restore(
        refreshIdToken: (_) async => 'should not be called',
      );

      expect(session.isSignedIn, isFalse);
      expect(session.isRestoring, isFalse);
    });

    test('signs in with a freshly-minted ID token on success', () async {
      final store = _FakeTokenStore()
        ..stored = const StoredTokens(idToken: 'stale', refreshToken: 'rt-1');
      final session = AuthSession(tokenStore: store);

      await session.restore(refreshIdToken: (rt) async => 'fresh-for-$rt');

      expect(session.isSignedIn, isTrue);
      expect(session.idToken, 'fresh-for-rt-1');
      expect(session.isRestoring, isFalse);
    });

    test('clears the store and stays signed out when refresh fails', () async {
      final store = _FakeTokenStore()
        ..stored = const StoredTokens(idToken: 'stale', refreshToken: 'rt-1');
      final session = AuthSession(tokenStore: store);

      await session.restore(
        refreshIdToken: (_) async => throw Exception('expired'),
      );

      expect(session.isSignedIn, isFalse);
      expect(store.stored, isNull);
      expect(session.isRestoring, isFalse);
    });

    test('isRestoring is true for the duration of the attempt', () async {
      final store = _FakeTokenStore()
        ..stored = const StoredTokens(idToken: 'stale', refreshToken: 'rt-1');
      final session = AuthSession(tokenStore: store);

      final future = session.restore(refreshIdToken: (rt) async => 'fresh');
      expect(session.isRestoring, isTrue);

      await future;
      expect(session.isRestoring, isFalse);
    });
  });
}
