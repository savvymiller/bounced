import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../api/auth_session.dart';
import '../api/cognito_auth_client.dart';
import '../api/tapid_api_client.dart';
import '../rails/verification_rail.dart';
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
class AppShell extends StatelessWidget {
  AppShell({
    super.key,
    required this.rail,
    this.apiClient,
    this.authSession,
    this.authClient,
    GlobalKey<NavigatorState>? navigatorKey,
  }) : _router = buildAppRouter(
         navigatorKey: navigatorKey,
         authSession: authSession,
       );

  final VerificationRail rail;
  final TapidApiClient? apiClient;
  final AuthSession? authSession;
  final CognitoAuthClient? authClient;
  final GoRouter _router;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<VerificationRail>.value(value: rail),
        Provider<TapidApiClient?>.value(value: apiClient),
        if (authSession != null)
          ChangeNotifierProvider<AuthSession>.value(value: authSession!),
        Provider<CognitoAuthClient?>.value(value: authClient),
      ],
      child: MaterialApp.router(
        title: 'TapID',
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: ThemeMode.system,
        routerConfig: _router,
      ),
    );
  }
}
