import 'package:flutter/material.dart';

/// Shown only while [AuthSession.restore] is deciding whether a persisted
/// session is still good — covers the gap between `runApp()` and that
/// restore attempt resolving, so the sign-in screen never flashes for a
/// user who's actually still signed in.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}
