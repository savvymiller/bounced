import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../api/auth_session.dart';
import '../screens/auth/sign_in_screen.dart';
import '../screens/dashboard/dashboard_screen.dart';
import '../screens/door/door_screen.dart';
import '../screens/splash_screen.dart';

/// [DoorScreen], plus [SignInScreen] when [authSession] is non-null.
/// Using go_router from the start, even with few routes, so later screens
/// are additive route entries rather than a routing-framework migration.
///
/// [navigatorKey] is exposed so [Pdf417Rail.live] can push its full-screen
/// camera UI onto the same root navigator go_router manages, without the
/// door screen or router needing a route for it.
///
/// [authSession] is null exactly when no Cognito `--dart-define`s were
/// supplied (see `main.dart`) — in that case the app has no sign-in route
/// at all and behaves exactly as it did before auth existed: scan-only,
/// straight to [DoorScreen]. When it's non-null, a `redirect` gates
/// [DoorScreen] behind being signed in, re-evaluated automatically on
/// sign-in/sign-out via `refreshListenable` — the standard go_router
/// auth-gating pattern.
GoRouter buildAppRouter({
  GlobalKey<NavigatorState>? navigatorKey,
  AuthSession? authSession,
}) {
  return GoRouter(
    navigatorKey: navigatorKey,
    initialLocation: '/',
    refreshListenable: authSession,
    redirect: authSession == null
        ? null
        : (context, state) {
            if (authSession.isRestoring) return null;
            final goingToSignIn = state.matchedLocation == '/sign-in';
            if (!authSession.isSignedIn && !goingToSignIn) return '/sign-in';
            if (authSession.isSignedIn && goingToSignIn) return '/';
            return null;
          },
    routes: [
      GoRoute(
        path: '/',
        name: 'door',
        builder: (context, state) =>
            authSession != null && authSession.isRestoring
            ? const SplashScreen()
            : const DoorScreen(),
      ),
      if (authSession != null)
        GoRoute(
          path: '/sign-in',
          name: 'sign-in',
          builder: (context, state) => const SignInScreen(),
        ),
      // Only exists when sign-in does — no account to show data for
      // otherwise. Not a manager-only route: any signed-in user reaches
      // this for their own venue.
      if (authSession != null)
        GoRoute(
          path: '/dashboard',
          name: 'dashboard',
          builder: (context, state) => const DashboardScreen(),
        ),
    ],
  );
}
