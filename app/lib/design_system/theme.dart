import 'package:app/design_system/tokens.dart';
import 'package:flutter/material.dart';

/// Minimal dark theme. P05 adds typography and components.
ThemeData buildAppTheme() {
  const scheme = ColorScheme.dark(
    primary: AppColors.accent,
    onPrimary: AppColors.onAccent,
    surface: AppColors.surface,
    onSurface: AppColors.text,
    error: AppColors.danger,
    onError: AppColors.onAccent,
    outline: AppColors.line,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.base,
  );
}
