import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';


import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// WhatsApp-style attachment panel shown above the input bar.
/// Displays a grid of quick-action tiles.
class ChatAttachmentPanel extends StatelessWidget {
  final bool isDark;
  final VoidCallback onCamera;
  final VoidCallback onGallery;
  final VoidCallback onVideo;
  final VoidCallback onDocument;
  final VoidCallback onInvoice;
  final VoidCallback onBusinessCard;
  final VoidCallback onServiceCard;
  final VoidCallback onPoll;
  final VoidCallback onEvent;

  const ChatAttachmentPanel({
    super.key,
    required this.isDark,
    required this.onCamera,
    required this.onGallery,
    required this.onVideo,
    required this.onDocument,
    required this.onInvoice,
    required this.onBusinessCard,
    required this.onServiceCard,
    required this.onPoll,
    required this.onEvent,
  });

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral50;
    final divider = isDark ? CkColors.white10 : CkColors.black12;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: bg,
        border: Border(top: BorderSide(color: divider)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
      child: GridView.count(
        shrinkWrap: true,
        crossAxisCount: 4,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 20,
        crossAxisSpacing: 4,
        childAspectRatio: 0.85,
        children: [
          _AttachItem(
            icon: HugeIcons.strokeRoundedCamera01,
            label: 'Cámara',
            color: CkColors.info500,
            onTap: onCamera,
          ),
          _AttachItem(
            icon: HugeIcons.strokeRoundedImage01,
            label: 'Galería',
            color: CkColors.secondary500,
            onTap: onGallery,
          ),
          _AttachItem(
            icon: HugeIcons.strokeRoundedVideoReplay,
            label: 'Video',
            color: CkColors.secondary500,
            onTap: onVideo,
          ),
          _AttachItem(
            icon: HugeIcons.strokeRoundedFile01,
            label: 'Documento',
            color: CkColors.warning500,
            onTap: onDocument,
          ),
          _AttachItem(
            icon: HugeIcons.strokeRoundedReceiptDollar,
            label: 'Factura',
            color: CkColors.error500,
            onTap: onInvoice,
          ),
          _AttachItem(
            icon: HugeIcons.strokeRoundedStore01,
            label: 'Negocio',
            color: CkColors.primary500,
            onTap: onBusinessCard,
          ),
          _AttachItem(
            icon: HugeIcons.strokeRoundedPenTool01,
            label: 'Servicio',
            color: CkColors.success500,
            onTap: onServiceCard,
          ),
          _AttachItem(
            icon: HugeIcons.strokeRoundedBarChart,
            label: 'Encuesta',
            color: CkColors.warning500,
            onTap: onPoll,
          ),
          _AttachItem(
            icon: HugeIcons.strokeRoundedCalendar01,
            label: 'Evento',
            color: CkColors.info500,
            onTap: onEvent,
          ),
        ],
      ),
    );
  }
}

class _AttachItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _AttachItem({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.18 : 0.12),
              shape: BoxShape.circle,
              border: Border.all(
                color: color.withValues(alpha: isDark ? 0.35 : 0.25),
                width: 1.5,
              ),
            ),
            child: Icon(icon, color: color, size: 26),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: isDark ? CkColors.white70 : CkColors.black87,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
          ),
        ],
      ),
    );
  }
}
