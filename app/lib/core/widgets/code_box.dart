import 'package:app/design_system/design_system.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// A code to send to a friend, with a button to copy it.
class CodeBox extends StatelessWidget {
  const CodeBox({required this.code, super.key});

  final String code;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SurfaceCard(
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.sm,
        children: [
          SelectableText(code, style: AppText.title),
          AppButton(
            label: l10n.copy,
            icon: Icons.copy,
            kind: AppButtonKind.text,
            onPressed: () {
              Clipboard.setData(ClipboardData(text: code)).ignore();
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(content: Text(l10n.copied)));
            },
          ),
        ],
      ),
    );
  }
}
