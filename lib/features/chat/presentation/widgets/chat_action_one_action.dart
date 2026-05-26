import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/app_dialog.dart';
import 'package:connek_frontend/features/chat/models/chat_action_model.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Interactive one-action card with one or more buttons.
///
/// Each button can trigger its own callback. Destructive buttons
/// render in red. After an action is taken the card dims and shows
/// which button was pressed.
class ChatActionOneAction extends StatefulWidget {
  final ChatActionData data;
  final String? completedValue;
  final Map<String, String> t;
  final ValueChanged<String>? onActionSelected;

  const ChatActionOneAction({
    super.key,
    required this.data,
    this.completedValue,
    this.t = const {},
    this.onActionSelected,
  });

  @override
  State<ChatActionOneAction> createState() => _ChatActionOneActionState();
}

class _ChatActionOneActionState extends State<ChatActionOneAction> {
  String? _completedValue;

  @override
  void initState() {
    super.initState();
    _completedValue = widget.completedValue;
  }

  @override
  void didUpdateWidget(covariant ChatActionOneAction oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.completedValue != widget.completedValue) {
      _completedValue = widget.completedValue;
    }
  }

  @override
  Widget build(BuildContext context) {
    // The model exposes a single `button` (the JSON shape is one button per
    // one-action message). Wrap it as a list so the rest of the layout keeps
    // working if we ever extend it to multi-button.
    final buttons = widget.data.button != null
        ? [widget.data.button!]
        : <ChatActionButton>[];

    if (buttons.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < buttons.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _buildButton(context, buttons[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildButton(BuildContext context, ChatActionButton btn) {
    final isDone = _completedValue != null;
    final isThisCompleted = _completedValue == btn.value;
    // The data model doesn't ship a dedicated `destructive` flag; we derive
    // it from the `style` field instead so the JSON contract stays simple.
    final isDestructive = btn.style == 'danger';

    final btnColor = isDestructive
        ? CkColors.error500
        : switch (btn.style) {
            'success' => CkColors.success500,
            'danger' => CkColors.error500,
            _ => CkColors.info600,
          };

    final btnIcon = isDestructive
        ? HugeIcons.strokeRoundedCancel01
        : switch (btn.style) {
            'success' => HugeIcons.strokeRoundedCheckmarkCircle01,
            'danger' => HugeIcons.strokeRoundedCancel01,
            _ => HugeIcons.strokeRoundedCheckmarkCircle01,
          };

    return GestureDetector(
      onTap: isDone ? null : () => _onActionTap(btn),
      child: AnimatedOpacity(
        duration: AppDurations.fast,
        opacity: isDone && !isThisCompleted ? 0.4 : 1.0,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          curve: AppCurves.standard,
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            gradient: isThisCompleted
                ? null
                : LinearGradient(
                    colors: [btnColor, btnColor.withValues(alpha: 0.85)],
                  ),
            color: isThisCompleted
                ? btnColor.withValues(alpha: 0.15)
                : null,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            boxShadow: isDone
                ? null
                : [
                    BoxShadow(
                      color: btnColor.withValues(alpha: 0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isThisCompleted
                    ? HugeIcons.strokeRoundedCheckmarkCircle01
                    : btnIcon,
                color: isThisCompleted ? btnColor : CkColors.neutral0,
                size: 18,
              ),
              const SizedBox(width: 8),
              Text(
                btn.label,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: AppTypography.textMd,
                  fontWeight: AppTypography.semibold,
                  color: isThisCompleted ? btnColor : CkColors.neutral0,
                  letterSpacing: AppTypography.trackingWide,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _onActionTap(ChatActionButton btn) {
    final isDestructive = btn.style == 'danger';
    final t = widget.t;
    final btnColor = isDestructive
        ? CkColors.error500
        : switch (btn.style) {
            'success' => CkColors.success500,
            _ => CkColors.info600,
          };

    showAppDialog(
      context: context,
      title: btn.label,
      description:
          widget.data.description ??
          t['chat_action_continue'] ??
          'Do you want to continue?',
      icon: isDestructive
          ? HugeIcons.strokeRoundedAlert01
          : HugeIcons.strokeRoundedCheckmarkCircle01,
      okText: t['confirm'] ?? 'Confirm',
      cancelText: t['cancel'] ?? 'Cancel',
      destructive: isDestructive,
      accentColor: btnColor,
      okCallback: () {
        setState(() => _completedValue = btn.value);
        widget.onActionSelected?.call(btn.value);
      },
    );
  }
}
