import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:flutter/material.dart';

class AppSearchField extends StatelessWidget {
  const AppSearchField({
    super.key,
    required this.controller,
    required this.hint,
    this.onChanged,
    this.focusNode,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const leading = Icon(Icons.search_rounded, size: 21);
    final clear = ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, child) => value.text.isEmpty
          ? const SizedBox.shrink()
          : IconButton(
              tooltip: MaterialLocalizations.of(context).clearButtonTooltip,
              onPressed: () {
                controller.clear();
                onChanged?.call('');
              },
              icon: const Icon(Icons.close_rounded, size: 18),
            ),
    );
    if (PlatformInfo.isIOS) {
      return AdaptiveTextField(
        controller: controller,
        focusNode: focusNode,
        placeholder: hint,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        autocorrect: false,
        textInputAction: TextInputAction.search,
        prefixIcon: leading,
        suffix: clear,
        padding: const EdgeInsets.symmetric(vertical: 12),
        cupertinoDecoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(12),
        ),
      );
    }
    return TextField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      autocorrect: false,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        prefixIcon: leading,
        suffixIcon: clear,
        hintText: hint,
        filled: true,
        fillColor: scheme.surfaceContainerHigh,
        border: OutlineInputBorder(
            borderSide: BorderSide.none,
            borderRadius: BorderRadius.circular(12)),
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
      ),
    );
  }
}

class AppPrimaryButton extends StatelessWidget {
  const AppPrimaryButton(
      {super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => PlatformInfo.isIOS
      ? AdaptiveButton(
          label: label,
          onPressed: onPressed,
          enabled: onPressed != null,
          color: Theme.of(context).colorScheme.primary,
        )
      : FilledButton(onPressed: onPressed, child: Text(label));
}
