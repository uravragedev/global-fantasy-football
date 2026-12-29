import 'package:app/design_system/tokens.dart';
import 'package:material_ui/material_ui.dart';

enum NoticeKind { info, error }

/// A message inside a screen. Screen readers announce it when it appears.
class Notice extends StatelessWidget {
  const Notice({required this.message, this.kind = NoticeKind.info, super.key});

  final String message;
  final NoticeKind kind;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (kind) {
      NoticeKind.info => (Icons.info_outline, AppColors.accent),
      NoticeKind.error => (Icons.error_outline, AppColors.danger),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(color: color),
          borderRadius: const BorderRadius.all(AppRadius.chip),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: AppSpacing.xs),
            Expanded(child: Text(message, style: AppText.label)),
          ],
        ),
      ),
    );
  }
}
