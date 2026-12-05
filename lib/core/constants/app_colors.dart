import 'package:flutter/material.dart';

class AppColors {
  // ── Dynamic seed color ────────────────────────────────────────────────────
  static Color _seedColor = const Color(0xFF6C5CE7);

  /// Call this to update the entire app's accent palette at runtime.
  static void setSeedColor(Color color) {
    _seedColor = color;
  }

  // ── Brand Colors (derived from seed) ──────────────────────────────────────
  static Color get primary => _seedColor;

  static Color get primaryLight {
    final hsl = HSLColor.fromColor(_seedColor);
    return hsl
        .withLightness((hsl.lightness + 0.12).clamp(0.0, 1.0))
        .withSaturation((hsl.saturation - 0.05).clamp(0.0, 1.0))
        .toColor();
  }

  static Color get primaryDark {
    final hsl = HSLColor.fromColor(_seedColor);
    return hsl.withLightness((hsl.lightness - 0.12).clamp(0.0, 1.0)).toColor();
  }

  static Color get primarySurface {
    final hsl = HSLColor.fromColor(_seedColor);
    return hsl
        .withLightness(0.95)
        .withSaturation((hsl.saturation * 0.4).clamp(0.0, 1.0))
        .toColor();
  }

  // Semantic Colors
  static const Color income = Color(0xFF00B894);
  static const Color incomeLight = Color(0xFFE6F9F5);
  static const Color expense = Color(0xFFE17055);
  static const Color expenseLight = Color(0xFFFDF0EC);
  static const Color budget = Color(0xFF0984E3);
  static const Color budgetLight = Color(0xFFE8F4FD);
  static const Color spending = Color(0xFFFDAA3D);
  static const Color spendingLight = Color(0xFFFFF4E3);

  // ── Calm neutral palette ──────────────────────────────────────────────────
  // Backgrounds and cards are plain greys (not tinted by the theme colour),
  // so the accent only shows where it means something: the selected tab,
  // buttons and highlights.

  // Light Neutrals
  static const Color background = Color(0xFFF4F4F5);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color lightSurface2 = Color(0xFFF0F0F1);
  static const Color lightDivider = Color(0xFFE8E8EA);
  static Color get cardShadow => Colors.black.withValues(alpha: 0.04);

  // Light Text
  static const Color textPrimary = Color(0xFF151517);
  static const Color textSecondary = Color(0xFF6B6B70);
  static const Color textHint = Color(0xFFA8A8AE);
  static const Color textOnPrimary = Color(0xFFFFFFFF);

  // ── Dark Mode Neutrals ───────────────────────────────────────────────────
  static Color get darkBackground => const Color(0xFF121212);
  static Color get darkSurface => const Color(0xFF1C1C1C);
  static Color get darkSurface2 => const Color(0xFF262626);
  static Color get darkDivider => const Color(0xFF2C2C2C);

  // Dark Text
  static const Color darkTextPrimary = Color(0xFFF5F5F5);
  static const Color darkTextSecondary = Color(0xFFA3A3A3);
  static const Color darkTextHint = Color(0xFF6E6E6E);

  // Dark primary surface: a faint wash of the accent over the card colour.
  static Color get darkPrimarySurface =>
      Color.alphaBlend(_seedColor.withValues(alpha: 0.16), darkSurface);

  /// Radius used for cards across the app.
  static const double cardRadius = 22;

  // Category Colors
  static const Color catFood = Color(0xFFE17055);
  static const Color catSalary = Color(0xFF00B894);
  static const Color catTransport = Color(0xFF0984E3);
  static const Color catBills = Color(0xFFFDAA3D);
  static const Color catFreelance = Color(0xFF6C5CE7);
  static const Color catShopping = Color(0xFFE84393);
  static const Color catHealth = Color(0xFFFF6B6B);
  static const Color catEducation = Color(0xFF74B9FF);
  static const Color catEntertainment = Color(0xFFA29BFE);
  static const Color catSavings = Color(0xFF55EFC4);
  static const Color catOther = Color(0xFF636E72);

  // Hero card fill. Flat and neutral (no bright gradient): a near-black card
  // with white text, which reads well in both light and dark mode.
  static LinearGradient get primaryGradient => const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF242424), Color(0xFF1B1B1B)],
      );

  static LinearGradient get splashGradient => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [primaryLight, primaryDark],
      );

  static LinearGradient get darkPrimaryGradient => primaryGradient;
}
