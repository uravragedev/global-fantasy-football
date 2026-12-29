import 'package:app/core/app_failure.dart';
import 'package:app/design_system/design_system.dart';
import 'package:app/l10n/failure_text.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Loading, failure and content of one request. A reload keeps the content.
class AsyncView<T extends Object> extends StatelessWidget {
  const AsyncView({
    required this.value,
    required this.onRetry,
    required this.builder,
    super.key,
  });

  final AsyncValue<T> value;
  final VoidCallback onRetry;
  final Widget Function(T value) builder;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return switch (value) {
      AsyncValue(:final value?) => builder(value),
      AsyncError(:final error) => EmptyState(
        icon: Icons.cloud_off,
        message: l10n.failureText(
          error is AppFailure ? error.code : FailureCodes.unknown,
        ),
        actionLabel: l10n.tryAgain,
        onAction: onRetry,
      ),
      _ => const SkeletonBlock(shape: SkeletonShape.row),
    };
  }
}
