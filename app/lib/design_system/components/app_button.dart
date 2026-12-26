import 'package:app/design_system/tokens.dart';
import 'package:material_ui/material_ui.dart';

enum AppButtonKind { primary, secondary, text, danger }

class AppButton extends StatelessWidget {
  const AppButton({
    required this.label,
    required this.onPressed,
    this.kind = AppButtonKind.primary,
    this.icon,
    super.key,
  });

  final String label;

  /// Null disables the button.
  final VoidCallback? onPressed;
  final AppButtonKind kind;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (kind) {
      AppButtonKind.primary => (AppColors.accent, AppColors.onAccent),
      AppButtonKind.secondary => (AppColors.raised, AppColors.text),
      AppButtonKind.text => (Colors.transparent, AppColors.text),
      AppButtonKind.danger => (AppColors.danger, AppColors.base),
    };
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        disabledBackgroundColor: AppColors.surface,
        disabledForegroundColor: AppColors.muted,
        minimumSize: const Size.square(AppSpacing.minTouchTarget),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(AppRadius.chip),
        ),
        textStyle: AppText.label.copyWith(
          fontSize: 16,
          height: 20 / 16,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 20),
            const SizedBox(width: AppSpacing.xs),
          ],
          Flexible(child: Text(label, textAlign: TextAlign.center)),
        ],
      ),
    );
  }
}
