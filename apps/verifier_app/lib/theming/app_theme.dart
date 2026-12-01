import 'package:flutter/material.dart';

/// A nightlife-appropriate violet rather than the generic "default Flutter
/// starter" indigo this replaced.
const _seedColor = Color(0xFF8E24AA);

const _headlineStyle = TextStyle(
  fontWeight: FontWeight.w800,
  letterSpacing: -0.5,
);

/// Light/dark Material 3 themes for the app shell — every screen pulls from
/// one definition instead of `MaterialApp` defaults.
abstract final class AppTheme {
  static final ThemeData light = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: _seedColor,
      brightness: Brightness.light,
    ),
    textTheme: const TextTheme(headlineMedium: _headlineStyle),
  );

  static final ThemeData dark = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: _seedColor,
      brightness: Brightness.dark,
    ),
    textTheme: const TextTheme(headlineMedium: _headlineStyle),
  );
}
