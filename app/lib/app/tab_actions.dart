import 'package:app/app/redirects.dart';
import 'package:app/core/session/session_controller.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Opens a location, or the screen that the user has to pass first.
void openLocation(BuildContext context, SessionStatus status, String location) {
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

/// Shop and settings at the top of every tab, or Sign in without an account.
class TabActions extends ConsumerWidget {
  const TabActions({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final status = ref.watch(sessionControllerProvider);
    if (!status.isSignedIn) {
      return AppButton(
        label: l10n.signIn,
        kind: AppButtonKind.text,
        onPressed: () => context.go(AppPaths.signIn),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          onPressed: () => openLocation(context, status, '/shop'),
          icon: const Icon(Icons.shopping_bag_outlined),
          tooltip: l10n.screenShop,
        ),
        IconButton(
          onPressed: () => openLocation(context, status, AppPaths.settings),
          icon: const Icon(Icons.settings_outlined),
          tooltip: l10n.screenSettings,
        ),
      ],
    );
  }
}
