import 'package:app/core/session/session_controller.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Shown while a saved sign-in is checked, and when that was not possible.
class StartScreen extends ConsumerWidget {
  const StartScreen({this.isOffline = false, super.key});

  final bool isOffline;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: Center(
        child: isOffline
            ? EmptyState(
                icon: Icons.cloud_off,
                message: l10n.cannotConnect,
                actionLabel: l10n.tryAgain,
                onAction: () => ref
                    .read(sessionControllerProvider.notifier)
                    .retry()
                    .ignore(),
              )
            : Text(l10n.loading, style: AppText.body),
      ),
    );
  }
}
