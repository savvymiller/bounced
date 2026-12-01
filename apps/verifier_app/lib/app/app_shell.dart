import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../api/auth_session.dart';
import '../api/cognito_auth_client.dart';
import '../api/tapid_api_client.dart';
import '../rails/verification_rail.dart';
import '../screens/splash_screen.dart';
import '../theming/app_theme.dart';
import 'app_router.dart';

/// The composition root's widget: wires dependency injection ([rail],
/// [apiClient], [authSession], [authClient]), routing, and theming. No
/// feature screens live here.
///
/// [authSession] and [authClient] are nullable together — both exist only
/// when Cognito `--dart-define`s are supplied (see `main.dart`); when they
/// don't, the router has no sign-in route at all and the app behaves
/// exactly as it did before auth existed: scan-only, no backend reporting.
/// [apiClient] is nullable independently of those — it also needs
/// `API_BASE_URL` to be supplied.
///
/// While [AuthSession.isRestoring] is true, [SplashScreen] is shown
/// *instead of* the router entirely, rather than as one of the router's
/// own routes — go_router doesn't reliably rebuild a route's `builder`
/// output for a `refreshListenable` tick that doesn't change the matched
/// location (see `app_router.dart`'s doc comment), so gating pre-router
/// with a plain [ListenableBuilder] is what actually works.
class AppShell extends StatelessWidget {
  AppShell({
    super.key,
    required this.rail,
    this.apiClient,
    this.authSession,
    this.authClient,
    this.scannerController,
    GlobalKey<NavigatorState>? navigatorKey,
  }) : _router = buildAppRouter(
         navigatorKey: navigatorKey,
         authSession: authSession,
       );

  final VerificationRail rail;
  final TapidApiClient? apiClient;
  final AuthSession? authSession;
  final CognitoAuthClient? authClient;
  final MobileScannerController? scannerController;
  final GoRouter _router;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<VerificationRail>.value(value: rail),
        Provider<TapidApiClient?>.value(value: apiClient),
        // Nullable (unlike most ChangeNotifierProvider usage) so screens
        // that only exist when auth does (sign-in, account, ...) and
        // DoorScreen (which needs to check "does auth exist at all," to
        // decide whether to show the account icon) share one provider
        // entry instead of needing a second non-nullable one layered on
        // top — a plain `Provider<AuthSession?>` would trip provider's
        // own "you passed a Listenable to a non-reactive Provider" check.
        ChangeNotifierProvider<AuthSession?>.value(value: authSession),
        Provider<CognitoAuthClient?>.value(value: authClient),
        // MobileScannerController extends ValueNotifier, which is itself
        // a ChangeNotifier — same reasoning as AuthSession above, a plain
        // Provider trips provider's own Listenable check.
        ChangeNotifierProvider<MobileScannerController?>.value(
          value: scannerController,
        ),
      ],
      child: authSession == null
          ? _buildRouterApp()
          : ListenableBuilder(
              listenable: authSession!,
              builder: (context, _) => authSession!.isRestoring
                  ? const MaterialApp(home: SplashScreen())
                  : _buildRouterApp(),
            ),
    );
  }

  Widget _buildRouterApp() {
    return MaterialApp.router(
      title: 'Bounced',
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      routerConfig: _router,
    );
  }
}
