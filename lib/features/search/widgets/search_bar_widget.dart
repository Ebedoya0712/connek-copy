import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/componentes/widgets/layout_provider.dart';
import '../../../core/theme/locale_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class SearchBarWidget extends ConsumerStatefulWidget {
  final Function(String) onSubmitted;
  final Function(String)? onChanged;
  final String? initialValue;
  final String? hintText;
  final bool autofocus;
  final Widget? prefix;
  final Widget? suffix;
  final VoidCallback? onMicTap;

  const SearchBarWidget({
    super.key,
    required this.onSubmitted,
    this.onChanged,
    this.initialValue,
    this.hintText,
    this.autofocus = false,
    this.prefix,
    this.suffix,
    this.onMicTap,
  });

  @override
  ConsumerState<SearchBarWidget> createState() => _SearchBarWidgetState();
}

class _SearchBarWidgetState extends ConsumerState<SearchBarWidget> {
  late TextEditingController _textController;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: widget.initialValue);
    _focusNode.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    // Hide navbar when focused, show when unfocused
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(navbarVisibilityProvider.notifier).state = !_focusNode.hasFocus;
      }
    });
  }

  @override
  void didUpdateWidget(SearchBarWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialValue != oldWidget.initialValue && 
        widget.initialValue != _textController.text) {
      _textController.text = widget.initialValue ?? '';
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral900;
    final hintColor = isDark ? CkColors.neutral400 : CkColors.neutral500;
    // Glass look: transparent fill, faint border, BackdropFilter blur so the
    // field reads as a floating piece of frosted glass over the underlying
    // screen.
    final borderColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.18)
        : CkColors.neutral1000.withValues(alpha: 0.10);
    final focusedBorderColor = CkColors.info500;

    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.04)
            : CkColors.white30,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: TextFormField(
        controller: _textController,
        focusNode: _focusNode,
        textInputAction: TextInputAction.search,
        onFieldSubmitted: widget.onSubmitted,
        onChanged: widget.onChanged,
        autofocus: widget.autofocus,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 14,
          color: textColor,
          fontWeight: FontWeight.w400,
        ),
        cursorColor: focusedBorderColor,
        decoration: InputDecoration(
          isDense: true,
          hintText: widget.hintText ??
              t['search_placeholder'] ??
              'Search for a service or business',
          hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 14,
            color: hintColor,
            fontWeight: FontWeight.w400,
          ),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          errorBorder: InputBorder.none,
          focusedErrorBorder: InputBorder.none,
          prefixIcon: Icon(
            HugeIcons.strokeRoundedSearch01,
            color: hintColor,
            size: 18,
          ),
          prefixIconConstraints: const BoxConstraints(
            minHeight: 48,
            minWidth: 44,
          ),
          prefix: widget.prefix,
          suffixIcon: widget.onMicTap != null
              ? Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: IconButton(
                    onPressed: widget.onMicTap,
                    tooltip: 'Smart Connek',
                    icon: ShaderMask(
                      shaderCallback: (bounds) => const LinearGradient(
                        colors: [CkColors.primary500, CkColors.primary700],
                      ).createShader(bounds),
                      child: const Icon(
                        HugeIcons.strokeRoundedMic01,
                        color: CkColors.neutral0,
                        size: 22,
                      ),
                    ),
                  ),
                )
              : widget.suffix,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 15,
          ),
        ),
      ),
        ),
      ),
    );
  }
}

class _CmdKBadge extends StatelessWidget {
  final bool isDark;
  const _CmdKBadge({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: isDark ? CkColors.neutral700 : CkColors.neutral100,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          '⌘K',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 11,
            color: isDark ? CkColors.neutral400 : CkColors.neutral500,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
