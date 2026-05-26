import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';


/// A reusable send widget that lets the user pick a delivery method
/// and preview an attachment before sending.
///
/// Usage:
/// ```dart
/// showSendWidget(
///   context: context,
///   attachment: SendAttachment(title: 'Invoice #42', subtitle: '\$150.00'),
///   onSend: (method) { /* handle send */ },
/// );
/// ```
class SendAttachment {
  final String title;
  final String? subtitle;
  final IconData icon;

  const SendAttachment({
    required this.title,
    this.subtitle,
    this.icon = HugeIcons.strokeRoundedFile01,
  });
}

enum SendMethod { email }

Future<SendMethod?> showSendWidget({
  required BuildContext context,
  required SendAttachment attachment,
  VoidCallback? onSend,
}) {
  return showDialog<SendMethod>(
    context: context,
    builder: (_) => _SendDialog(
      attachment: attachment,
      onSend: onSend,
    ),
  );
}

class _SendDialog extends StatefulWidget {
  final SendAttachment attachment;
  final VoidCallback? onSend;

  const _SendDialog({
    required this.attachment,
    this.onSend,
  });

  @override
  State<_SendDialog> createState() => _SendDialogState();
}

class _SendDialogState extends State<_SendDialog> {
  SendMethod _selectedMethod = SendMethod.email;
  bool _isSending = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? CkBnk.bnk2 : CkColors.neutral0;
    final surfaceColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.05)
        : CkColors.neutral1000.withValues(alpha: 0.03);
    final borderColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.08)
        : CkColors.neutral1000.withValues(alpha: 0.06);
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final mutedColor = isDark ? CkColors.white54 : CkColors.black45;

    return Dialog(
      backgroundColor: cardColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ──
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [CkColors.primary500, CkColors.primary700],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    HugeIcons.strokeRoundedSent,
                    size: 20,
                    color: CkColors.neutral0,
                  ),
                ),
                const SizedBox(width: 14),
                Text(
                  'Send',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Icon(
                    HugeIcons.strokeRoundedCancel01,
                    size: 20,
                    color: mutedColor,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),

            // ── Method ──
            Text(
              'Method',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: mutedColor,
              ),
            ),
            const SizedBox(height: 8),
            // Email — always selected
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: surfaceColor,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: CkColors.primary500.withValues(alpha: 0.4),
                  width: 1.5,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: CkColors.primary500.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      HugeIcons.strokeRoundedMail01,
                      size: 18,
                      color: CkColors.primary500,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Email',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: textColor,
                          ),
                        ),
                        Text(
                          'Send via email',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 11,
                            color: mutedColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    HugeIcons.strokeRoundedCheckmarkCircle01,
                    size: 20,
                    color: CkColors.primary500,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // ── Attachment preview ──
            Text(
              'Attachment',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: mutedColor,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: surfaceColor,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderColor),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: isDark
                          ? CkColors.neutral0.withValues(alpha: 0.06)
                          : CkColors.neutral1000.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      widget.attachment.icon,
                      size: 20,
                      color: mutedColor,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.attachment.title,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: textColor,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (widget.attachment.subtitle != null)
                          Text(
                            widget.attachment.subtitle!,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 12,
                              color: mutedColor,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // ── Send button ──
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _isSending
                    ? null
                    : () {
                        final callback = widget.onSend;
                        setState(() => _isSending = true);
                        Navigator.pop(context, _selectedMethod);
                        if (callback != null) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            callback();
                          });
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: CkColors.primary500,
                  foregroundColor: CkColors.neutral0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                child: _isSending
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          color: CkColors.neutral0,
                          strokeWidth: 2.5,
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(HugeIcons.strokeRoundedSent, size: 18),
                          const SizedBox(width: 8),
                          Text(
                            'Send',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
