import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'chat_bubble_shape.dart';
import 'message_content_view.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Renders a single chat message row (avatar + bubble + sender label +
/// AI-badge + status time). Takes primitive inputs so non-`ChatMessage`
/// pages (e.g. greg-test) can reuse the same UI.
class ChatMessageRow extends ConsumerWidget {
  final String content;
  final String contentType;
  final bool isMe;
  final bool isDark;
  final DateTime createdAt;

  /// 'sending' | 'sent' | 'delivered' | 'read' | 'error'
  final String status;
  final bool senderClient;
  final bool senderBot;

  /// Optional partner avatar URL + name (shown when !isMe).
  final String? contactImage;
  final String? contactName;

  /// Optional theme overrides — falls back to defaults when null.
  final Color? myBubbleColor;
  final Color? partnerBubbleColor;

  /// Translations passed through to `MessageContentView`.
  final Map<String, String> translations;

  /// All `MessageContentView` callbacks (re-exported with same signatures).
  final void Function({
    required double amount,
    required String currency,
    String? invoiceId,
    String? quoteId,
    bool forceStripe,
  })? onPayInvoice;
  final void Function({String? quoteId, double? amount, String? invoiceId})?
      onUploadProof;
  final void Function(bool approved)? onVerifyPayment;
  final void Function(String value)? onChatAction;
  final void Function(String bookingId)? onManageBooking;

  /// Booking id (string) que la `MessageContentView` debe pintar con
  /// glow pulsante. Se pasa down hasta `BookingChatCard`.
  final String? highlightBookingId;

  const ChatMessageRow({
    super.key,
    required this.content,
    required this.contentType,
    required this.isMe,
    required this.isDark,
    required this.createdAt,
    required this.status,
    required this.senderClient,
    required this.senderBot,
    this.contactImage,
    this.contactName,
    this.myBubbleColor,
    this.partnerBubbleColor,
    this.translations = const {},
    this.onPayInvoice,
    this.onUploadProof,
    this.onVerifyPayment,
    this.onChatAction,
    this.onManageBooking,
    this.highlightBookingId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    String initials = '?';
    if (!isMe && contactName != null && contactName!.isNotEmpty)
      initials = contactName![0].toUpperCase();

    ImageProvider? avatarImage;
    if (!isMe && contactImage != null && contactImage!.isNotEmpty) {
      if (contactImage!.startsWith('http')) {
        avatarImage = CachedNetworkImageProvider(contactImage!);
      } else if (contactImage!.startsWith('assets/')) {
        avatarImage = AssetImage(contactImage!);
      }
    }
    final avatar = CircleAvatar(
      radius: 14,
      backgroundColor: isDark ? CkBnk.bnk2 : CkColors.neutral300,
      backgroundImage: avatarImage,
      child: (!isMe && avatarImage == null)
          ? Text(
              initials,
              style: TextStyle(
                color: isDark ? CkColors.neutral0 : CkColors.black54,
                fontSize: 10,
              ),
            )
          : null,
    );

    final localTime = createdAt.toLocal();
    final timeStr =
        "${localTime.hour.toString().padLeft(2, '0')}:${localTime.minute.toString().padLeft(2, '0')}";

    // Sender label for bot / Greg messages
    final showSenderLabel = !isMe && senderClient == false && contactName != null;

    // Rich content types get a tighter bubble with no extra padding around the card.
    // `chat_action` and `booking` are intentionally OUT of this set even though
    // they're cards — they're already in `isBorderlessCard` below, and being in
    // `isRichContent` triggers the ClipPath(ChatBubbleShape) wrap that gives
    // them the chat-bubble tail/shape we don't want for self-contained cards.
    final isRichContent = const {
      'invoice_request', 'business_card', 'service_card', 'poll',
      'document', 'event_card', 'payment_proof',
      'payment_confirmed',
    }.contains(contentType);

    // Cards that draw their own chrome — render them naked so they don't sit
    // inside the default chat bubble background. Media (image/video/audio)
    // and file cards already have their own rounded container, so wrapping
    // them in the chat bubble adds a visually noisy double border. The
    // booking card carries its own coloured border + Gestionar/Ver tracking
    // buttons and looks much cleaner without the surrounding chat bubble.
    bool isBorderlessCard = const {
      'call_log', 'call_invite', 'chat_action',
      'image', 'video', 'audio',
      'document', 'file', 'booking',
    }.contains(contentType);
    // Legacy: same check for `text` messages whose content is actually a
    // file URL or a call_log JSON payload (see _buildMessageContent for
    // the matching detection rules — keep them in sync). Also drop the
    // bubble for text messages that contain a URL — the link-preview card
    // brings its own visual chrome and the bubble doubles up on it.
    if (!isBorderlessCard && contentType == 'text') {
      final t = content.trim();
      final looksLikeFileUrl = t.startsWith('http') &&
          !t.contains(' ') &&
          (t.contains('/chat_files/') ||
              RegExp(r'\.(pdf|docx?|xlsx?|pptx?|txt|zip|rar|7z|csv)(\?|$)',
                      caseSensitive: false)
                  .hasMatch(t));
      final looksLikeCallLog = t.startsWith('{') &&
          t.contains('duration_seconds') &&
          (t.contains('is_video') || t.contains('"missed"'));
      final hasUrl =
          RegExp(r'https?:\/\/', caseSensitive: false).hasMatch(t);
      if (looksLikeFileUrl || looksLikeCallLog || hasUrl) {
        isBorderlessCard = true;
      }
    }

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6, top: 2),
        constraints: BoxConstraints(
          maxWidth: math.min(MediaQuery.of(context).size.width * 0.78, 420),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!isMe) ...[avatar, const SizedBox(width: 8)],
            Flexible(
              child: Column(
                crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: isBorderlessCard
                        ? EdgeInsets.zero
                        : (isRichContent
                            ? const EdgeInsets.fromLTRB(4, 4, 4, 6)
                            : const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              )),
                    decoration: isBorderlessCard
                        ? const BoxDecoration()
                        : ShapeDecoration(
                            color: isMe
                                ? (myBubbleColor ?? CkColors.info500)
                                : (partnerBubbleColor ??
                                    (isDark
                                        ? CkBnk.bnk2
                                        : CkColors.neutral200)),
                            // Single-path bubble + tail — the rounded rect
                            // and the tail are drawn as one continuous shape
                            // so there's no visible seam between them.
                            shape: ChatBubbleShape(isMe: isMe),
                          ),
                child: IntrinsicWidth(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (showSenderLabel)
                      Padding(
                        padding: EdgeInsets.only(
                          left: isRichContent ? 8 : 0,
                          bottom: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Flexible + ellipsis — long business names
                            // (like "Miguel Montilla - Especialista
                            // Hipotecario TD") were overflowing by 22 px
                            // when combined with the sender-bot badge.
                            Flexible(
                              child: Text(
                                contactName!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: CkColors.primary500,
                                ),
                              ),
                            ),
                            if (senderBot) ...[
                              const SizedBox(width: 6),
                              _AiBadge(isDark: isDark),
                            ],
                          ],
                        ),
                      )
                    else if (senderBot && !isMe)
                      Padding(
                        padding: EdgeInsets.only(
                          left: isRichContent ? 8 : 0,
                          bottom: 4,
                        ),
                        child: _AiBadge(isDark: isDark),
                      ),
                    if (isRichContent)
                      ClipPath(
                        clipper: ShapeBorderClipper(
                          shape: ChatBubbleShape(isMe: isMe),
                        ),
                        child: MessageContentView(
                          content: content,
                          contentType: contentType,
                          isMe: isMe,
                          isDark: isDark,
                          translations: translations,
                          onPayInvoice: onPayInvoice,
                          onUploadProof: onUploadProof,
                          onVerifyPayment: onVerifyPayment,
                          onChatAction: onChatAction,
                          onManageBooking: onManageBooking,
                          highlightBookingId: highlightBookingId,
                        ),
                      )
                    else
                      MessageContentView(
                        content: content,
                        contentType: contentType,
                        isMe: isMe,
                        isDark: isDark,
                        translations: translations,
                        onPayInvoice: onPayInvoice,
                        onUploadProof: onUploadProof,
                        onVerifyPayment: onVerifyPayment,
                        onChatAction: onChatAction,
                        onManageBooking: onManageBooking,
                        highlightBookingId: highlightBookingId,
                      ),
                  ],
                ),
                ), // closes IntrinsicWidth
                  ),
                  if (!isBorderlessCard)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, right: 4, left: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            timeStr,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                              color: isDark ? CkColors.white54 : CkColors.black45,
                            ),
                          ),
                          if (isMe) ...[
                            const SizedBox(width: 4),
                            Icon(
                              status == 'read' || status == 'delivered'
                                  ? Icons.done_all
                                  : (status == 'sending'
                                        ? Icons.access_time_rounded
                                        : Icons.done),
                              size: 14,
                              color: status == 'read'
                                  ? CkColors.info500
                                  : (isDark ? CkColors.white54 : CkColors.black45),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tiny pale-grey "AI" pill rendered next to the sender label on bot
/// messages. Pale enough to be a hint, not a brand stamp.
class _AiBadge extends StatelessWidget {
  final bool isDark;
  const _AiBadge({required this.isDark});

  @override
  Widget build(BuildContext context) {
    final fg = isDark ? CkColors.white54 : CkColors.black45;
    return Text(
      'AI',
      style: TextStyle(fontFamily: 'GoogleSansFlex', 
        fontSize: 9,
        fontWeight: FontWeight.w500,
        color: fg,
        letterSpacing: 0.3,
      ),
    );
  }
}
