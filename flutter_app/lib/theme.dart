import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// The live app's look: white ground, one quiet green, soft grey containers.
class AppTheme {
  static const green = Color(0xFF2F7A5E);
  static const greenDark = Color(0xFF4CAF84);

  static ThemeData light() => _base(Brightness.light, const ColorScheme.light(
        primary: green,
        onPrimary: Colors.white,
        surface: Colors.white,
        onSurface: Color(0xFF111513),
        onSurfaceVariant: Color(0xFF6B726E),
        surfaceContainerHighest: Color(0xFFF4F5F4),
        outlineVariant: Color(0xFFE2E5E3),
        error: Color(0xFFE5484D),
      ));

  static ThemeData dark() => _base(Brightness.dark, const ColorScheme.dark(
        primary: greenDark,
        onPrimary: Colors.black,
        surface: Colors.black,
        onSurface: Color(0xFFF5F5F7),
        onSurfaceVariant: Color(0xFF8E8E93),
        surfaceContainerHighest: Color(0xFF1C1C1E),
        outlineVariant: Color(0xFF2C2C2E),
        error: Color(0xFFFF5A52),
      ));

  static ThemeData _base(Brightness b, ColorScheme c) => ThemeData(
        useMaterial3: true,
        brightness: b,
        colorScheme: c,
        scaffoldBackgroundColor: c.surface,
        splashFactory: NoSplash.splashFactory,
        highlightColor: c.onSurface.withValues(alpha: .05),
        pageTransitionsTheme: const PageTransitionsTheme(builders: {
          // the iPhone push with swipe-from-the-edge to go back, on both systems
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        }),
        cupertinoOverrideTheme: CupertinoThemeData(primaryColor: c.primary, brightness: b),
      );
}
