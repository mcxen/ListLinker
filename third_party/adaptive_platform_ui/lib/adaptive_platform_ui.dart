import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class PlatformInfo {
  static bool? debugIsIOSOverride;
  static int? debugIOSVersionOverride;

  static bool get isIOS =>
      debugIsIOSOverride ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS);

  static int get iOSVersion {
    if (!isIOS) return 0;
    final override = debugIOSVersionOverride;
    if (override != null) return override;
    final match = RegExp(
      r'Version (\d+)',
    ).firstMatch(Platform.operatingSystemVersion);
    return match == null ? 0 : int.parse(match.group(1)!);
  }
}

class AdaptiveTextField extends StatelessWidget {
  const AdaptiveTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.placeholder,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.style,
    this.textAlign = TextAlign.start,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.obscureText = false,
    this.autocorrect = true,
    this.autofocus = false,
    this.enabled = true,
    this.readOnly = false,
    this.prefix,
    this.suffix,
    this.prefixIcon,
    this.suffixIcon,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.inputFormatters,
    this.padding,
    this.decoration,
    this.cupertinoDecoration,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? placeholder;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final TextStyle? style;
  final TextAlign textAlign;
  final int? maxLines;
  final int? minLines;
  final int? maxLength;
  final bool obscureText;
  final bool autocorrect;
  final bool autofocus;
  final bool enabled;
  final bool readOnly;
  final Widget? prefix;
  final Widget? suffix;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;
  final List<TextInputFormatter>? inputFormatters;
  final EdgeInsetsGeometry? padding;
  final InputDecoration? decoration;
  final BoxDecoration? cupertinoDecoration;

  @override
  Widget build(BuildContext context) {
    if (!PlatformInfo.isIOS) {
      return TextField(
        controller: controller,
        focusNode: focusNode,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        textCapitalization: textCapitalization,
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
        minLines: minLines,
        maxLength: maxLength,
        obscureText: obscureText,
        autocorrect: autocorrect,
        autofocus: autofocus,
        enabled: enabled,
        readOnly: readOnly,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        onTap: onTap,
        inputFormatters: inputFormatters,
        decoration:
            decoration ??
            InputDecoration(
              hintText: placeholder,
              prefixIcon: prefixIcon,
              suffixIcon: suffixIcon,
              prefix: prefix,
              suffix: suffix,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              contentPadding:
                  padding ??
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
            ),
      );
    }
    return CupertinoTextField(
      controller: controller,
      focusNode: focusNode,
      placeholder: placeholder,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      textCapitalization: textCapitalization,
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      minLines: minLines,
      maxLength: maxLength,
      obscureText: obscureText,
      autocorrect: autocorrect,
      autofocus: autofocus,
      enabled: enabled,
      readOnly: readOnly,
      prefix:
          prefix ??
          (prefixIcon == null
              ? null
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: prefixIcon,
                )),
      suffix:
          suffix ??
          (suffixIcon == null
              ? null
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: suffixIcon,
                )),
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      onTap: onTap,
      inputFormatters: inputFormatters,
      padding:
          (padding ?? const EdgeInsets.symmetric(horizontal: 12, vertical: 8))
              as EdgeInsets,
      decoration:
          cupertinoDecoration ??
          BoxDecoration(
            color: CupertinoColors.tertiarySystemBackground,
            borderRadius: BorderRadius.circular(8),
          ),
    );
  }
}

enum AdaptiveButtonStyle { filled, tinted, bordered, plain }

enum AdaptiveButtonSize { small, medium, large }

class AdaptiveButton extends StatelessWidget {
  const AdaptiveButton({
    super.key,
    required this.onPressed,
    required this.label,
    this.color,
    this.textColor,
    this.style = AdaptiveButtonStyle.filled,
    this.size = AdaptiveButtonSize.medium,
    this.padding,
    this.borderRadius,
    this.minSize,
    this.enabled = true,
    this.useSmoothRectangleBorder = true,
    this.useNative = true,
  }) : child = null,
       icon = null,
       iconColor = null;

  const AdaptiveButton.child({
    super.key,
    required this.onPressed,
    required this.child,
    this.color,
    this.style = AdaptiveButtonStyle.filled,
    this.size = AdaptiveButtonSize.medium,
    this.padding,
    this.borderRadius,
    this.minSize,
    this.enabled = true,
    this.useSmoothRectangleBorder = true,
    this.useNative = true,
  }) : label = null,
       textColor = null,
       icon = null,
       iconColor = null;

  const AdaptiveButton.icon({
    super.key,
    required this.onPressed,
    required this.icon,
    this.color,
    this.iconColor,
    this.style = AdaptiveButtonStyle.filled,
    this.size = AdaptiveButtonSize.medium,
    this.padding,
    this.borderRadius,
    this.minSize,
    this.enabled = true,
    this.useSmoothRectangleBorder = true,
    this.useNative = true,
  }) : label = null,
       textColor = null,
       child = null;

  final VoidCallback? onPressed;
  final String? label;
  final Color? color;
  final Color? textColor;
  final AdaptiveButtonStyle style;
  final AdaptiveButtonSize size;
  final EdgeInsetsGeometry? padding;
  final BorderRadius? borderRadius;
  final Size? minSize;
  final bool enabled;
  final bool useSmoothRectangleBorder;
  final bool useNative;
  final Widget? child;
  final IconData? icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final content = child ?? (icon == null ? Text(label ?? '') : Icon(icon));
    final callback = enabled ? onPressed : null;
    if (PlatformInfo.isIOS) {
      return CupertinoButton(
        onPressed: callback,
        color: color,
        padding:
            padding ?? const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        borderRadius: borderRadius ?? BorderRadius.circular(10),
        child: content,
      );
    }
    return FilledButton(
      onPressed: callback,
      style: FilledButton.styleFrom(
        backgroundColor: color,
        foregroundColor: textColor,
        padding: padding,
        minimumSize: minSize,
        shape: borderRadius == null
            ? null
            : RoundedRectangleBorder(borderRadius: borderRadius!),
      ),
      child: content,
    );
  }
}
