import 'package:app/design_system/tokens.dart';
import 'package:material_ui/material_ui.dart';

ThemeData buildAppTheme() {
  const scheme = ColorScheme.light(
    primary: AppColors.accent,
    secondary: AppColors.rarityRare,
    onSecondary: AppColors.base,
    surface: AppColors.surface,
    onSurface: AppColors.text,
    onSurfaceVariant: AppColors.muted,
    error: AppColors.danger,
    outline: AppColors.line,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.base,
    fontFamily: 'Barlow',
    appBarTheme: const AppBarThemeData(
      backgroundColor: AppColors.base,
      foregroundColor: AppColors.text,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: AppText.title,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      indicatorColor: AppColors.raised,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(color: _tabColor(states)),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => AppText.micro.copyWith(color: _tabColor(states)),
      ),
    ),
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

Color _tabColor(Set<WidgetState> states) =>
    states.contains(WidgetState.selected) ? AppColors.accent : AppColors.muted;
