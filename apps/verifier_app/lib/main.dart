import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'api/auth_session.dart';
import 'api/cognito_auth_client.dart';
import 'api/tapid_api_client.dart';
import 'api/token_store.dart';
import 'app/app_shell.dart';
import 'rails/pdf417_rail.dart';

/// Backend connection details, supplied at build/run time via
/// `--dart-define`. Never hardcoded, never committed.
///
/// `COGNITO_APP_CLIENT_ID`/`COGNITO_REGION` gate sign-in: both non-empty
/// means the app has a sign-in screen and gates the door screen behind it
/// (see `app_router.dart`); either empty means no sign-in exists at all —
/// the app runs exactly as it did before auth existed.
///
/// `API_BASE_URL` additionally gates whether a signed-in session actually
/// reports anywhere — see `TapidApiClient`'s doc comment.
const _apiBaseUrl = String.fromEnvironment('API_BASE_URL');
const _cognitoAppClientId = String.fromEnvironment('COGNITO_APP_CLIENT_ID');
const _cognitoRegion = String.fromEnvironment('COGNITO_REGION');

/// The composition root. `Pdf417Rail` is the production rail — it reads the
/// barcode on the back of a physical ID via the device camera, needing no
/// Apple entitlement. `MockRail` remains available for widget tests and the
/// contract suite; it is no longer constructed here.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final navigatorKey = GlobalKey<NavigatorState>();
  final scannerController = MobileScannerController(
    formats: const [BarcodeFormat.pdf417],
  );
  final rail = Pdf417Rail.live(controller: scannerController);

  AuthSession? authSession;
  CognitoAuthClient? authClient;
  TapidApiClient? apiClient;

  if (_cognitoAppClientId.isNotEmpty && _cognitoRegion.isNotEmpty) {
    final session = AuthSession(tokenStore: SecureTokenStore.device());
    final client = CognitoAuthClient(
      region: _cognitoRegion,
      appClientId: _cognitoAppClientId,
    );
    authSession = session;
    authClient = client;

    unawaited(
      session.restore(
        refreshIdToken: (refreshToken) =>
            client.refresh(refreshToken: refreshToken),
      ),
    );

    if (_apiBaseUrl.isNotEmpty) {
      apiClient = TapidApiClient(
        baseUrl: Uri.parse(_apiBaseUrl),
        getToken: () async => session.idToken,
      );
    }
  }

  runApp(
    AppShell(
      rail: rail,
      apiClient: apiClient,
      authSession: authSession,
      authClient: authClient,
      scannerController: scannerController,
      navigatorKey: navigatorKey,
    ),
  );
}
