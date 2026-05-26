import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:cached_network_image/cached_network_image.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/app_dialog.dart';
import 'package:connek_frontend/features/chat/models/chat_action_model.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Interactive single-selection action card.
///
/// Displays a list of options (chips or avatar cards) and lets the user
/// pick exactly one. Shows a confirmation dialog before firing [onSelected].
class ChatActionSingleChoice extends StatefulWidget {
  final ChatActionData data;
  final String? selectedValue;
  final Map<String, String> t;
  final ValueChanged<String>? onSelected;

  const ChatActionSingleChoice({
    super.key,
    required this.data,
    this.selectedValue,
    this.t = const {},
    this.onSelected,
  });

  @override
  State<ChatActionSingleChoice> createState() =>
      _ChatActionSingleChoiceState();
}

class _ChatActionSingleChoiceState extends State<ChatActionSingleChoice> {
  String? _selectedValue;

  @override
  void initState() {
    super.initState();
    _selectedValue = widget.selectedValue;
  }

  @override
  void didUpdateWidget(covariant ChatActionSingleChoice oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedValue != widget.selectedValue) {
      _selectedValue = widget.selectedValue;
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    final hasImages = widget.data.options.any((o) => o.image != null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hasImages) _buildImageSelection(context) else _buildChipSelection(context),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // IMAGE SELECTION — horizontal scroll with avatars
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildImageSelection(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SizedBox(
      height: 96,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: widget.data.options.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final opt = widget.data.options[i];
          final selected = _selectedValue == opt.value;

          return GestureDetector(
            onTap: () => _onOptionTap(opt),
            child: AnimatedContainer(
              duration: AppDurations.fast,
              curve: AppCurves.standard,
              width: 80,
              decoration: BoxDecoration(
                color: selected
                    ? CkColors.info600.withValues(alpha: 0.1)
                    : (isDark
                        ? CkBnk.bnk2
                        : CkColors.neutral100),
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(
                  color: selected
                      ? CkColors.info600
                      : (isDark
                          ? CkColors.neutral700
                          : CkColors.neutral200),
                  width: selected ? 2 : 1,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected
                            ? CkColors.info600
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: ClipOval(
                      child: opt.image != null
                          ? CachedNetworkImage(
                              imageUrl: opt.image!,
                              fit: BoxFit.cover,
                              placeholder: (_, _) => _AvatarPlaceholder(
                                label: opt.label,
                                isDark: isDark,
                              ),
                              errorWidget: (_, _, _) => _AvatarPlaceholder(
                                label: opt.label,
                                isDark: isDark,
                              ),
                            )
                          : _AvatarPlaceholder(
                              label: opt.label,
                              isDark: isDark,
                            ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    opt.label,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 11,
                      fontWeight: selected
                          ? AppTypography.semibold
                          : AppTypography.medium,
                      color: selected
                          ? CkColors.info600
                          : (isDark
                              ? CkColors.white70
                              : CkColors.neutral600),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // CHIP SELECTION — wrapped chips without images
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildChipSelection(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: widget.data.options.map((opt) {
          final selected = _selectedValue == opt.value;
          return GestureDetector(
            onTap: () => _onOptionTap(opt),
            child: AnimatedContainer(
              duration: AppDurations.fast,
              curve: AppCurves.standard,
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: selected
                    ? CkColors.info600
                    : (isDark
                        ? CkBnk.bnk2
                        : CkColors.neutral100),
                borderRadius: BorderRadius.circular(AppRadius.full),
                border: Border.all(
                  color: selected
                      ? CkColors.info600
                      : (isDark
                          ? CkColors.neutral700
                          : CkColors.neutral200),
                ),
              ),
              child: Text(
                opt.label,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: AppTypography.textSm,
                  fontWeight: AppTypography.medium,
                  color: selected
                      ? CkColors.neutral0
                      : (isDark
                          ? CkColors.white70
                          : CkColors.neutral600),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TAP HANDLER
  // ═══════════════════════════════════════════════════════════════════════════

  void _onOptionTap(ChatActionOption opt) {
    setState(() => _selectedValue = opt.value);

    final t = widget.t;
    showAppDialog(
      context: context,
      title: opt.label,
      description:
          '${t['chat_action_selected'] ?? 'You selected:'} ${opt.label}',
      icon: HugeIcons.strokeRoundedCheckmarkCircle01,
      okText: t['confirm'] ?? 'Confirm',
      cancelText: t['cancel'] ?? 'Cancel',
      accentColor: CkColors.info600,
      okCallback: () {
        widget.onSelected?.call(opt.value);
      },
      cancelCallback: () {
        setState(() => _selectedValue = null);
      },
    );
  }
}

// ─── Helper widgets ──────────────────────────────────────────────────────────

class _AvatarPlaceholder extends StatelessWidget {
  final String label;
  final bool isDark;

  const _AvatarPlaceholder({required this.label, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: isDark ? CkColors.neutral700 : CkColors.neutral200,
      alignment: Alignment.center,
      child: Text(
        label.isNotEmpty ? label[0].toUpperCase() : '?',
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 18,
          fontWeight: AppTypography.semibold,
          color: isDark ? CkColors.white70 : CkColors.neutral600,
        ),
      ),
    );
  }
}
