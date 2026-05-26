import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';


import 'package:connek_frontend/core/theme/ck_tokens.dart';

class IncomingCallOverlay extends StatelessWidget {
  final Map<String, dynamic> caller; // {name, image}
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  const IncomingCallOverlay({
    super.key,
    required this.caller,
    required this.onAccept,
    required this.onDecline,
  });

  @override
  Widget build(BuildContext context) {
    final name = caller['name'] ?? 'Usuario';
    final image = caller['image'];
    final isVideo = caller['isVideo'] ?? true;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      elevation: 20,
      shadowColor: CkColors.black45,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: BoxDecoration(
          color: isDark ? CkBnk.bnk1.withValues(alpha: 0.95) : CkColors.neutral0.withValues(alpha: 0.95),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: isDark ? CkColors.white12 : CkColors.neutral1000.withValues(alpha: 0.08)),
        ),
        child: Row(
          children: [
            // Avatar with pulse indicator
            Stack(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: isDark ? CkBnk.bnk2 : CkColors.neutral200,
                  backgroundImage: (image != null && image.toString().startsWith('http')) 
                      ? NetworkImage(image) : null,
                  child: (image == null || !image.toString().startsWith('http'))
                      ? Icon(HugeIcons.strokeRoundedUser, color: isDark ? CkColors.white54 : CkColors.black45, size: 28)
                      : null,
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    width: 14, height: 14,
                    decoration: BoxDecoration(
                      color: CkColors.success400,
                      shape: BoxShape.circle,
                      border: Border.all(color: isDark ? CkBnk.bnk1 : CkColors.neutral0, width: 2),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                   Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: isDark ? CkColors.neutral0 : CkColors.black87,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(
                        isVideo ? HugeIcons.strokeRoundedVideo01 : HugeIcons.strokeRoundedCall,
                        size: 13,
                        color: CkColors.info500,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        isVideo ? 'Videollamada entrante...' : 'Llamada entrante...',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: isDark ? CkColors.white54 : CkColors.black54,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            // Actions
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Decline
                _ActionButton(
                  icon: HugeIcons.strokeRoundedCallEnd01,
                  color: CkColors.error500,
                  onTap: onDecline,
                ),
                const SizedBox(width: 12),
                // Accept
                _ActionButton(
                  icon: isVideo ? HugeIcons.strokeRoundedVideo01 : HugeIcons.strokeRoundedCall,
                  color: CkColors.success500,
                  onTap: onAccept,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _ActionButton({required this.icon, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.3),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Icon(icon, color: CkColors.neutral0, size: 22),
      ),
    );
  }
}
