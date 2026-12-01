import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verifier_app/theming/app_theme.dart';

void main() {
  const seedColor = Color(0xFF8E24AA);

  test('light and dark themes use Material 3 and the matching brightness', () {
    expect(AppTheme.light.useMaterial3, isTrue);
    expect(AppTheme.light.brightness, Brightness.light);

    expect(AppTheme.dark.useMaterial3, isTrue);
    expect(AppTheme.dark.brightness, Brightness.dark);
  });

  test('both themes are seeded from the Bounced brand violet', () {
    expect(
      AppTheme.light.colorScheme.primary,
      ColorScheme.fromSeed(
        seedColor: seedColor,
        brightness: Brightness.light,
      ).primary,
    );
    expect(
      AppTheme.dark.colorScheme.primary,
      ColorScheme.fromSeed(
        seedColor: seedColor,
        brightness: Brightness.dark,
      ).primary,
    );
  });
}
