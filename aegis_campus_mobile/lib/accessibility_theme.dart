import 'package:flutter/material.dart';

/// Temas visuales de Aegis Campus (Estándar Institucional y Alto Contraste WCAG 2.1 AAA).
class AegisThemes {
  static const Color uvmRed = Color(0xFFC8102E);
  static const Color standardBg = Color(0xFFF0F4F9);
  static const Color standardText = Color(0xFF1F1F1F);
  static const Color standardMuted = Color(0xFF64748B);
  static const Color standardOutline = Color(0xFFE2E8F0);

  // Paleta WCAG 2.1 AAA (Ratio >= 7:1)
  static const Color hcBackground = Color(0xFF000000);
  static const Color hcSurface = Color(0xFF0A0A0A);
  static const Color hcText = Color(0xFFFFFFFF);
  static const Color hcSecondaryText = Color(0xFFE2E8F0);
  static const Color hcAccent = Color(0xFFFFCC00);
  static const Color hcFocus = Color(0xFF00FFFF);
  static const Color hcError = Color(0xFFFF6B6B);
  static const Color hcSuccess = Color(0xFF4ADE80);

  static ThemeData get standard {
    const colorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: uvmRed,
      onPrimary: Colors.white,
      primaryContainer: Color(0xFFFDE8EC),
      onPrimaryContainer: Color(0xFF7A061A),
      secondary: Color(0xFF1A73E8),
      onSecondary: Colors.white,
      secondaryContainer: Color(0xFFE8F0FE),
      onSecondaryContainer: Color(0xFF174EA6),
      surface: Colors.white,
      onSurface: standardText,
      onSurfaceVariant: standardMuted,
      outline: standardOutline,
      outlineVariant: Color(0xFFCBD5E1),
      error: Color(0xFFC5221F),
      onError: Colors.white,
      surfaceContainerHighest: standardBg,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: standardBg,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
      ),
    );
  }

  static ThemeData get highContrast {
    const colorScheme = ColorScheme(
      brightness: Brightness.dark,
      primary: hcAccent,
      onPrimary: Colors.black,
      primaryContainer: Color(0xFF2B2400),
      onPrimaryContainer: hcAccent,
      secondary: hcFocus,
      onSecondary: Colors.black,
      secondaryContainer: Color(0xFF002B2B),
      onSecondaryContainer: hcFocus,
      surface: hcSurface,
      onSurface: hcText,
      onSurfaceVariant: hcSecondaryText,
      outline: hcText,
      outlineVariant: hcSecondaryText,
      error: hcError,
      onError: Colors.black,
      surfaceContainerHighest: Color(0xFF141414),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: hcBackground,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: hcAccent,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          tapTargetSize: MaterialTapTargetSize.padded,
          foregroundColor: hcAccent,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          tapTargetSize: MaterialTapTargetSize.padded,
          foregroundColor: hcText,
          side: const BorderSide(color: hcText, width: 2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          tapTargetSize: MaterialTapTargetSize.padded,
          backgroundColor: hcAccent,
          foregroundColor: Colors.black,
        ),
      ),
    );
  }

  /// Decoración de campos adaptada automáticamente al tema estándar o Alto Contraste AAA.
  static InputDecoration inputDecoration(
    BuildContext context, {
    required bool isHighContrast,
    String? hintText,
  }) {
    final cs = Theme.of(context).colorScheme;
    final double baseBorderWidth = isHighContrast ? 2.0 : 1.0;
    final double focusBorderWidth = isHighContrast ? 3.0 : 1.5;
    final Color focusColor = isHighContrast ? hcFocus : cs.primary;

    return InputDecoration(
      filled: true,
      fillColor: isHighContrast ? hcSurface : cs.surface,
      hintText: hintText,
      hintStyle: TextStyle(
        fontSize: 13,
        color: isHighContrast ? hcSecondaryText : const Color(0xFF64748B),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: cs.outline, width: baseBorderWidth),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: cs.outline, width: baseBorderWidth),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: focusColor, width: focusBorderWidth),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: cs.error, width: baseBorderWidth),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: cs.error, width: focusBorderWidth),
      ),
      errorStyle: TextStyle(
        color: cs.error,
        fontWeight: isHighContrast ? FontWeight.w700 : FontWeight.w500,
      ),
    );
  }
}
