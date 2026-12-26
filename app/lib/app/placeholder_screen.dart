import 'package:app/app/redirects.dart';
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

  static void _open(
    BuildContext context,
    SessionStatus status,
    String location,
  ) {
    final instead = redirectFor(status, Uri.parse(location));
    if (instead != null) return context.go(instead);
    final isInTab = AppPaths.tabs.any(
      (tab) => location == tab || location.startsWith('$tab/'),
    );
    // Screens outside the tabs open on top, so that back returns here.
    if (isInTab) {
      context.go(location);
    } else {
      context.push<void>(location).ignore();
    }
  }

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
        actions: [
          if (isTabRoot && !status.isSignedIn)
            AppButton(
              label: l10n.signIn,
              kind: AppButtonKind.text,
              onPressed: () => context.go(AppPaths.signIn),
            ),
          if (isTabRoot && status.isSignedIn) ...[
            IconButton(
              onPressed: () => _open(context, status, '/shop'),
              icon: const Icon(Icons.shopping_bag_outlined),
              tooltip: l10n.screenShop,
            ),
            IconButton(
              onPressed: () => _open(context, status, AppPaths.settings),
              icon: const Icon(Icons.settings_outlined),
              tooltip: l10n.screenSettings,
            ),
          ],
        ],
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
                onPressed: () => _open(context, status, location),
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
