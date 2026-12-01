import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/auth_session.dart';

/// Nothing but a sign-out button for now — there's no profile data worth
/// showing yet (no client-side JWT decoding exists anywhere in the app;
/// the dashboard gets its venue data from the backend, not the token).
/// Signing out doesn't navigate anywhere directly: the router's redirect
/// (see `app_router.dart`) reacts to `AuthSession.isSignedIn` flipping and
/// sends the user to `/sign-in` on its own.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: Center(
        child: ElevatedButton(
          onPressed: () => context.read<AuthSession?>()!.signOut(),
          child: const Text('Sign out'),
        ),
      ),
    );
  }
}
