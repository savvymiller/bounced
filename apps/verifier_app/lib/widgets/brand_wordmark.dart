import 'package:flutter/material.dart';

/// A small "Bounced" wordmark for screens that otherwise have no brand
/// presence beyond the OS-level app name/icon — currently just the
/// auth screens, which are plain forms.
class BrandWordmark extends StatelessWidget {
  const BrandWordmark({super.key});

  @override
  Widget build(BuildContext context) {
    return Text(
      'Bounced',
      style: Theme.of(context).textTheme.headlineMedium
          ?.copyWith(color: Theme.of(context).colorScheme.primary),
    );
  }
}
