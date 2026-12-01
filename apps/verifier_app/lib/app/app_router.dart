import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../api/auth_session.dart';
import '../screens/auth/account_screen.dart';
import '../screens/auth/create_account_screen.dart';
import '../screens/auth/sign_in_screen.dart';
import '../screens/dashboard/dashboard_screen.dart';
import '../screens/door/door_screen.dart';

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
///
/// Deliberately says nothing about [AuthSession.isRestoring] — this router
/// is swapped in by `AppShell` only once restoring is done (see its doc
/// comment). Encoding "same location, different builder output" here
/// doesn't reliably rebuild: go_router only re-runs a route's `builder`
/// when the matched location actually changes, not on every
/// `refreshListenable` tick, so `isRestoring` flipping without a location
/// change left the splash on screen forever the first time this was tried.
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
            final isAuthRoute =
                state.matchedLocation == '/sign-in' ||
                state.matchedLocation == '/create-account';
            if (!authSession.isSignedIn && !isAuthRoute) return '/sign-in';
            if (authSession.isSignedIn && isAuthRoute) return '/';
            return null;
          },
    routes: [
      GoRoute(
        path: '/',
        name: 'door',
        builder: (context, state) => const DoorScreen(),
      ),
      if (authSession != null)
        GoRoute(
          path: '/sign-in',
          name: 'sign-in',
          builder: (context, state) => const SignInScreen(),
        ),
      if (authSession != null)
        GoRoute(
          path: '/create-account',
          name: 'create-account',
          builder: (context, state) => const CreateAccountScreen(),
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
      if (authSession != null)
        GoRoute(
          path: '/account',
          name: 'account',
          builder: (context, state) => const AccountScreen(),
        ),
    ],
  );
}
