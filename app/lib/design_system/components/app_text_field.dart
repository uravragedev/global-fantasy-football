import 'package:app/design_system/tokens.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class AppTextField extends StatelessWidget {
  const AppTextField({
    required this.label,
    required this.controller,
    this.helper,
    this.keyboardType,
    this.autofillHints,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    super.key,
  });

  /// Always visible, so it stays readable while typing.
  final String label;
  final TextEditingController controller;
  final String? helper;
  final TextInputType? keyboardType;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: const BorderRadius.all(AppRadius.chip),
      borderSide: BorderSide(color: color, width: width),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(child: Text(label, style: AppText.label)),
        const SizedBox(height: AppSpacing.xxs),
        Semantics(
          label: label,
          child: TextField(
            controller: controller,
            style: AppText.body,
            keyboardType: keyboardType,
            autofillHints: autofillHints,
            inputFormatters: inputFormatters,
            autocorrect: false,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            decoration: InputDecoration(
              filled: true,
              fillColor: AppColors.surface,
              enabledBorder: border(AppColors.line, 1),
              focusedBorder: border(AppColors.accent, 2),
              helperText: helper,
              helperStyle: AppText.label.copyWith(color: AppColors.muted),
              helperMaxLines: 6,
            ),
          ),
        ),
      ],
    );
  }
}
