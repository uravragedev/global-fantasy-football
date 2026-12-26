import 'package:app/design_system/tokens.dart';
import 'package:material_ui/material_ui.dart';

ThemeData buildAppTheme() {
  const scheme = ColorScheme.light(
    primary: AppColors.accent,
    onPrimary: AppColors.onAccent,
    secondary: AppColors.rarityRare,
    onSecondary: AppColors.base,
    surface: AppColors.surface,
    onSurface: AppColors.text,
    onSurfaceVariant: AppColors.muted,
    error: AppColors.danger,
    onError: AppColors.base,
    outline: AppColors.line,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.base,
    fontFamily: 'Barlow',
    textTheme: const TextTheme(
      displayMedium: AppText.score,
      headlineSmall: AppText.title,
      titleMedium: AppText.heading,
      bodyLarge: AppText.body,
      bodyMedium: AppText.body,
      labelLarge: AppText.label,
      labelSmall: AppText.micro,
    ),
  );
}
