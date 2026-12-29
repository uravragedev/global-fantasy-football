import 'package:app/app/tab_actions.dart';
import 'package:app/core/session/session_controller.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Stands in for a screen until its own prompt builds it.
class PlaceholderScreen extends ConsumerWidget {
  const PlaceholderScreen({
    required this.title,
    this.detail,
    this.links = const {},
    this.actionLabel,
    this.onAction,
    this.isTabRoot = false,
    this.backTo,
    super.key,
  });

  final String title;

  /// A value from the address, such as an invite code.
  final String? detail;

  /// Button label to location.
  final Map<String, String> links;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Tab roots show the shop and settings instead of a back button.
  final bool isTabRoot;

  /// Where back leads when nothing is underneath, for example after opening
  /// the app from a link.
  final String? backTo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final status = ref.watch(sessionControllerProvider);
    final canPop = Navigator.of(context).canPop();
    final screen = Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: isTabRoot || (!canPop && backTo == null)
            ? null
            : BackButton(onPressed: () => Navigator.maybePop(context)),
        title: Text(title),
        actions: [if (isTabRoot) const TabActions()],
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          Text(l10n.placeholderMessage, style: AppText.body),
          if (detail != null) Text(detail!, style: AppText.heading),
          const SizedBox(height: AppSpacing.lg),
          if (actionLabel != null) ...[
            AppButton(label: actionLabel!, onPressed: onAction),
            const SizedBox(height: AppSpacing.sm),
          ],
          for (final MapEntry(key: label, value: location) in links.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: AppButton(
                label: label,
                kind: AppButtonKind.secondary,
                onPressed: () => openLocation(context, status, location),
              ),
            ),
        ],
      ),
    );
    if (backTo == null) return screen;
    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go(backTo!);
      },
      child: screen,
    );
  }
}
