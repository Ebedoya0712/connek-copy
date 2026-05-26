import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';


import 'package:cached_network_image/cached_network_image.dart';
import 'package:intl/intl.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/image_viewer.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Modern Message Bubble with shadcn-inspired design
/// Supports: Text, Images, Videos, Audio, Documents, Files
class ModernMessageBubble extends StatefulWidget {
  final String content;
  final String contentType;
  final bool isMe;
  final DateTime timestamp;
  final String? senderName;
  final String? senderAvatar;
  final bool showAvatar;
  final String status; // 'sending', 'sent', 'delivered', 'read', 'error'
  final List<String>? reactions;
  final VoidCallback? onReact;
  final VoidCallback? onReply;
  final VoidCallback? onForward;
  final VoidCallback? onDelete;

  const ModernMessageBubble({
    super.key,
    required this.content,
    this.contentType = 'text',
    required this.isMe,
    required this.timestamp,
    this.senderName,
    this.senderAvatar,
    this.showAvatar = true,
    this.status = 'sent',
    this.reactions,
    this.onReact,
    this.onReply,
    this.onForward,
    this.onDelete,
  });

  @override
  State<ModernMessageBubble> createState() => _ModernMessageBubbleState();
}

class _ModernMessageBubbleState extends State<ModernMessageBubble> {
  bool _showActions = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onLongPress: () => setState(() => _showActions = !_showActions),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(
          crossAxisAlignment: widget.isMe
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: widget.isMe
                  ? MainAxisAlignment.end
                  : MainAxisAlignment.start,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // Avatar for other users
                if (!widget.isMe && widget.showAvatar) ...[
                  _buildAvatar(),
                  const SizedBox(width: 8),
                ],

                // Message content
                Flexible(
                  child: Column(
                    crossAxisAlignment: widget.isMe
                        ? CrossAxisAlignment.end
                        : CrossAxisAlignment.start,
                    children: [
                      // Sender name (for group chats)
                      if (!widget.isMe && widget.senderName != null)
                        Padding(
                          padding: const EdgeInsets.only(left: 12, bottom: 4),
                          child: Text(
                            widget.senderName!,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? CkColors.neutral400
                                  : CkColors.neutral500,
                            ),
                          ),
                        ),

                      // Message bubble
                      Container(
                        constraints: BoxConstraints(
                          maxWidth: math.min(
                            MediaQuery.of(context).size.width * 0.75,
                            AppBreakpoints.tablet,
                          ),
                        ),
                        decoration: BoxDecoration(
                          color: widget.isMe
                              ? CkColors.info500 // iMessage Blue
                              : (isDark
                                  ? CkBnk.bnk2 // iMessage Dark Gray
                                  : CkColors.neutral200), // iMessage Light Gray
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(20),
                            topRight: const Radius.circular(20),
                            bottomLeft: Radius.circular(widget.isMe ? 20 : 4),
                            bottomRight: Radius.circular(widget.isMe ? 4 : 20),
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(20),
                            topRight: const Radius.circular(20),
                            bottomLeft: Radius.circular(widget.isMe ? 20 : 4),
                            bottomRight: Radius.circular(widget.isMe ? 4 : 20),
                          ),
                          child: IntrinsicWidth(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _buildMessageContent(isDark),
                              ],
                            ),
                          ),
                        ),
                      ),
                      
                      // Message footer (Time & status)
                      _buildMessageFooter(isDark),

                      // Reactions
                      if (widget.reactions != null &&
                          widget.reactions!.isNotEmpty)
                        _buildReactions(),
                    ],
                  ),
                ),

                // Avatar for current user (optional)
                if (widget.isMe && widget.showAvatar) ...[
                  const SizedBox(width: 8),
                  _buildAvatar(),
                ],
              ],
            ),

            // Action buttons
            if (_showActions) _buildActionButtons(isDark),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatar() {
    final initials = widget.senderName != null && widget.senderName!.isNotEmpty
        ? widget.senderName![0].toUpperCase()
        : '?';

    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: widget.isMe
              ? [CkColors.info500, CkColors.info600]
              : [CkColors.secondary500, CkColors.secondary600],
        ),
      ),
      child: widget.senderAvatar != null
          ? ClipOval(
              child: CachedNetworkImage(
                imageUrl: widget.senderAvatar!,
                fit: BoxFit.cover,
                placeholder: (context, url) => Center(
                  child: Text(
                    initials,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.neutral0,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                errorWidget: (context, url, error) => Center(
                  child: Text(
                    initials,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.neutral0,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            )
          : Center(
              child: Text(
                initials,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: CkColors.neutral0,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
    );
  }

  Widget _buildMessageContent(bool isDark) {
    switch (widget.contentType) {
      case 'image':
        return _buildImageContent();
      case 'video':
        return _buildVideoContent();
      case 'audio':
        return _buildAudioContent(isDark);
      case 'document':
      case 'file':
        return _buildFileContent(isDark);
      default:
        return _buildTextContent(isDark);
    }
  }

  Widget _buildTextContent(bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: MarkdownBody(
        data: widget.content,
        styleSheet: MarkdownStyleSheet(
          p: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 16,
            height: 1.3,
            color: widget.isMe
                ? CkColors.neutral0
                : (isDark ? CkColors.neutral0 : CkColors.neutral1000),
          ),
          code: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 14,
            backgroundColor: widget.isMe
                ? CkColors.neutral0.withValues(alpha: 0.1)
                : (isDark ? CkColors.neutral700 : CkColors.neutral300),
          ),
        ),
      ),
    );
  }

  Widget _buildImageContent() {
    return Builder(
      builder: (context) => GestureDetector(
        onTap: () => AppImageViewer.show(context, widget.content),
        child: CachedNetworkImage(
          imageUrl: widget.content,
          fit: BoxFit.cover,
          placeholder: (context, url) => Container(
            height: 200,
            color: CkBnk.bnk2,
            child: const Center(child: CircularProgressIndicator()),
          ),
          errorWidget: (context, url, error) => Container(
            height: 200,
            color: CkBnk.bnk2,
            child:
                const Icon(HugeIcons.strokeRoundedImageNotFound01, size: 48, color: CkColors.white54),
          ),
        ),
      ),
    );
  }

  Widget _buildVideoContent() {
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          height: 200,
          color: CkColors.neutral1000,
          child: const Center(
            child: Icon(
              HugeIcons.strokeRoundedPlayCircle,
              size: 64,
              color: CkColors.neutral0,
            ),
          ),
        ),
        Positioned(
          bottom: 8,
          right: 8,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: CkColors.black54,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              'Video',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: CkColors.neutral0,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAudioContent(bool isDark) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: widget.isMe
                  ? CkColors.neutral0.withValues(alpha: 0.2)
                  : (isDark
                        ? CkBnk.bnk2
                        : CkColors.neutral200),
              shape: BoxShape.circle,
            ),
            child: Icon(
              HugeIcons.strokeRoundedPlay,
              color: widget.isMe
                  ? CkColors.neutral0
                  : (isDark
                        ? CkColors.neutral50
                        : CkColors.neutral900),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Audio waveform placeholder
                Container(
                  height: 24,
                  decoration: BoxDecoration(
                    color: widget.isMe
                        ? CkColors.neutral0.withValues(alpha: 0.2)
                        : (isDark
                              ? CkBnk.bnk2
                              : CkColors.neutral200),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: LinearProgressIndicator(
                      value: 0.3,
                      backgroundColor: Colors.transparent,
                      valueColor: AlwaysStoppedAnimation(
                        widget.isMe ? CkColors.neutral0 : CkColors.info500,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '0:45',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    color: widget.isMe
                        ? CkColors.white70
                        : (isDark
                              ? CkColors.neutral400
                              : CkColors.neutral500),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFileContent(bool isDark) {
    final fileName = widget.content.split('/').last;
    final extension = fileName.split('.').last.toUpperCase();

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: widget.isMe
                  ? CkColors.neutral0.withValues(alpha: 0.2)
                  : (isDark
                        ? CkBnk.bnk2
                        : CkColors.neutral200),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: Text(
                extension,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: widget.isMe ? CkColors.neutral0 : CkColors.info500,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fileName,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: widget.isMe
                        ? CkColors.neutral0
                        : (isDark
                              ? CkColors.neutral50
                              : CkColors.neutral900),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  'Documento',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    color: widget.isMe
                        ? CkColors.white70
                        : (isDark
                              ? CkColors.neutral400
                              : CkColors.neutral500),
                  ),
                ),
              ],
            ),
          ),
          Icon(
            HugeIcons.strokeRoundedDownload01,
            color: widget.isMe
                ? CkColors.neutral0
                : (isDark ? CkColors.neutral50 : CkColors.neutral900),
            size: 20,
          ),
        ],
      ),
    );
  }

  Widget _buildMessageFooter(bool isDark) {
    final timeStr = DateFormat('HH:mm').format(widget.timestamp);

    return Padding(
      padding: const EdgeInsets.only(top: 4, right: 4, left: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Text(
            timeStr,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 10,
              fontWeight: FontWeight.w500,
              color: isDark ? CkColors.white54 : CkColors.black45,
            ),
          ),
          if (widget.isMe) ...[
            const SizedBox(width: 4),
            _buildStatusIcon(isDark),
          ],
        ],
      ),
    );
  }

  Widget _buildStatusIcon(bool isDark) {
    switch (widget.status) {
      case 'sending':
        return Icon(
          Icons.access_time,
          size: 13,
          color: isDark ? CkColors.white54 : CkColors.black45,
        );
      case 'sent':
        return Icon(
          Icons.done,
          size: 15,
          color: isDark ? CkColors.white54 : CkColors.black45,
        );
      case 'delivered':
        return Icon(
          Icons.done_all,
          size: 15,
          color: isDark ? CkColors.white54 : CkColors.black45,
        );
      case 'read':
        return const Icon(
          Icons.done_all,
          size: 15,
          color: CkColors.info500, // Blue read color
        );
      case 'error':
        return const Icon(
          Icons.error_outline,
          size: 15,
          color: CkColors.error500,
        );
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildReactions() {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: CkBnk.bnk1,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: CkColors.neutral800),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: widget.reactions!
              .map(
                (reaction) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Text(reaction, style: const TextStyle(fontSize: 14)),
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  Widget _buildActionButtons(bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildActionButton(
            icon: HugeIcons.strokeRoundedAdd01,
            label: 'Reaccionar',
            onTap: widget.onReact,
            isDark: isDark,
          ),
          const SizedBox(width: 8),
          _buildActionButton(
            icon: HugeIcons.strokeRoundedArrowLeft01,
            label: 'Responder',
            onTap: widget.onReply,
            isDark: isDark,
          ),
          const SizedBox(width: 8),
          _buildActionButton(
            icon: HugeIcons.strokeRoundedArrowRight01,
            label: 'Reenviar',
            onTap: widget.onForward,
            isDark: isDark,
          ),
          if (widget.isMe) ...[
            const SizedBox(width: 8),
            _buildActionButton(
              icon: HugeIcons.strokeRoundedDelete01,
              label: 'Eliminar',
              onTap: widget.onDelete,
              isDark: isDark,
              color: CkColors.error500,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    VoidCallback? onTap,
    required bool isDark,
    Color? color,
  }) {
    final buttonColor =
        color ?? (isDark ? CkColors.neutral500 : CkColors.neutral600);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isDark ? CkBnk.bnk1 : CkColors.neutral100,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isDark ? CkBnk.bnk2 : CkColors.neutral200,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: buttonColor),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: buttonColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
