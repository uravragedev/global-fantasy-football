import 'package:app/design_system/tokens.dart';
import 'package:material_ui/material_ui.dart';

/// A tinted box that groups content. With [onTap] it is one large button.
class SurfaceCard extends StatelessWidget {
  const SurfaceCard({required this.child, this.onTap, super.key});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: const BorderRadius.all(AppRadius.card),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: child,
        ),
      ),
    );
  }
}
