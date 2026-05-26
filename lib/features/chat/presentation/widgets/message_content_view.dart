import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:video_player/video_player.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:http/http.dart' as http;
import 'package:go_router/go_router.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import 'chat_action_bubble.dart';
import '../../../../features/auth/providers/user_mode_provider.dart';
import '../../../../features/booking/providers/booking_provider.dart';
import '../../../../features/booking/models/booking_model.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Some bot/AI integrations persist their reply as a JSON-encoded payload in
/// `messages.content` (e.g. `{"content":"Hola","content_type":"text"}`)
/// instead of writing the inner string directly. This helper iteratively
/// unwraps up to 4 layers when the outer contentType is `'text'` and the
/// content is a JSON object containing both `content` (String) and
/// `content_type` (String) keys. Stops unwrapping if the inner type is
/// non-text (so a wrapped image/audio/etc. surfaces correctly).
({String content, String contentType}) unwrapBotPayload(
  String content,
  String contentType,
) {
  String c = content;
  String ct = contentType;
  for (var i = 0; i < 4; i++) {
    if (ct != 'text') break;
    final t = c.trim();
    if (!t.startsWith('{')) break;
    try {
      final decoded = jsonDecode(t);
      if (decoded is! Map) break;
      final inner = decoded['content'];
      final innerType = decoded['content_type'];
      if (inner is! String || innerType is! String) break;
      c = inner;
      ct = innerType;
    } catch (_) {
      break;
    }
  }
  return (content: c, contentType: ct);
}

/// Renders an incoming `{content, content_type}` chat-message payload using
/// the same widget vocabulary as `chat_page.dart`'s `_buildMessageContent`.
/// Callers wire callbacks (pay invoice, upload proof, verify payment,
/// chat_action select, manage booking) when they have a real conversation
/// backing them; null callbacks hide the corresponding action UI.
class MessageContentView extends ConsumerWidget {
  final String content;
  final String contentType;
  final bool isMe;
  final bool isDark;
  final Map<String, String> translations;

  /// Called when the user taps "Pay now" or "Pay with Stripe" on an invoice
  /// card. `forceStripe` is true for the Stripe-specific flow.
  final void Function({
    required double amount,
    required String currency,
    String? invoiceId,
    String? quoteId,
    bool forceStripe,
  })? onPayInvoice;

  /// Called when the user taps "Upload proof of payment" on an invoice card.
  final void Function({String? quoteId, double? amount, String? invoiceId})?
      onUploadProof;

  /// Called from a payment_proof card when the (business) user
  /// approves/rejects.
  final void Function(bool approved)? onVerifyPayment;

  /// Called from a chat_action bubble after the user confirms an option.
  final void Function(String value)? onChatAction;

  /// Called when the user taps "Manage" on a booking card.
  final void Function(String bookingId)? onManageBooking;

  /// Booking id que debe pintarse con efecto glow pulsante (2s) cuando
  /// el chat se abrio desde una notificacion `?highlightBooking={id}`.
  /// Se compara contra el `bookingId` del mensaje; null = sin highlight.
  final String? highlightBookingId;

  const MessageContentView({
    super.key,
    required this.content,
    required this.contentType,
    required this.isMe,
    required this.isDark,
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
    final unwrapped = unwrapBotPayload(content, contentType);
    final c = unwrapped.content;
    final ct = unwrapped.contentType;

    // Defensive fallthroughs for messages whose content_type was lost or
    // never set correctly — instead of dumping raw text/JSON into a bubble,
    // detect well-known shapes (file URLs, call_log payloads) and render
    // the proper card.
    if (ct == 'text') {
      final t = c.trim();
      // (a) plain-URL pointing to a chat-files upload → document card
      final looksLikeFileUrl = t.startsWith('http') &&
          !t.contains(' ') &&
          (t.contains('/chat_files/') ||
              RegExp(r'\.(pdf|docx?|xlsx?|pptx?|txt|zip|rar|7z|csv)(\?|$)',
                      caseSensitive: false)
                  .hasMatch(t));
      if (looksLikeFileUrl) {
        return DocumentChatCard(content: t, isDark: isDark);
      }
      // (b) JSON that looks like a call_log payload → call log card
      if (t.startsWith('{') && t.contains('duration_seconds') &&
          (t.contains('is_video') || t.contains('"missed"'))) {
        return CallLogChatCard(
          content: t,
          isMe: isMe,
          isDark: isDark,
        );
      }
    }
    switch (ct) {
      case 'booking':
        final bookingId = c.trim();
        final numericId = int.tryParse(
          bookingId.replaceAll(RegExp(r'[^0-9]'), ''),
        );
        if (bookingId.isEmpty || numericId == null) break;
        final bookingAsync = ref.watch(bookingDetailsProvider(bookingId));
        // Si el chat se abrio con ?highlightBooking={id} y este mensaje
        // es exactamente esa booking, envolvemos la card con un glow
        // pulsante de 2s para que el usuario la encuentre rapido en
        // historiales largos. Comparamos por valor numerico para tolerar
        // strings con whitespace / prefijos no-numericos.
        final highlight = () {
          final raw = highlightBookingId;
          if (raw == null) return false;
          final hi = int.tryParse(raw.replaceAll(RegExp(r'[^0-9]'), ''));
          return hi != null && hi == numericId;
        }();
        Widget card(BookingChatCard inner) =>
            highlight ? _HighlightPulse(child: inner) : inner;
        return bookingAsync.when(
          data: (bk) => card(BookingChatCard(
            bookingId: bookingId,
            booking: bk,
            isDark: isDark,
            onManage: onManageBooking == null
                ? null
                : () => onManageBooking!(bookingId),
          )),
          loading: () => card(BookingChatCard(
            bookingId: bookingId,
            booking: null,
            isDark: isDark,
            isLoading: true,
          )),
          error: (e, _) => card(BookingChatCard(
            bookingId: bookingId,
            booking: null,
            isDark: isDark,
            errorText: 'No se pudo cargar la reserva',
          )),
        );

      case 'image':
        return GestureDetector(
          onTap: () {
            if (!c.startsWith('http')) return;
            Navigator.of(context).push(
              MaterialPageRoute(
                fullscreenDialog: true,
                builder: (_) => ImageFullscreenViewer(url: c),
              ),
            );
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              c,
              width: 200,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const Icon(
                HugeIcons.strokeRoundedImageNotFound01,
                size: 50,
                color: CkColors.neutral500,
              ),
            ),
          ),
        );

      case 'video':
        return MediaChatCard(url: c, type: 'video', isDark: isDark);

      case 'audio':
        return AudioChatCard(content: c, isDark: isDark);

      case 'document':
      case 'file':
        return DocumentChatCard(content: c, isDark: isDark);

      case 'invoice_request':
        final invData = () {
          try {
            return jsonDecode(c) as Map<String, dynamic>;
          } catch (_) {
            return <String, dynamic>{};
          }
        }();
        final invQuoteId = (invData['quoteId'] as num?)?.toString();
        final invAmount = (invData['amount'] as num?)?.toDouble();
        final invInvoiceId = invData['invoiceId']?.toString();
        final invCurrency = invData['currency'] as String? ?? 'USD';
        return InvoiceChatCard(
          content: c,
          isMe: isMe,
          isDark: isDark,
          onPayNow: (isMe || onPayInvoice == null)
              ? null
              : () => onPayInvoice!(
                  amount: invAmount ?? 0,
                  currency: invCurrency,
                  invoiceId: invInvoiceId,
                  quoteId: invQuoteId,
                ),
          onPayStripe: (isMe || onPayInvoice == null)
              ? null
              : () => onPayInvoice!(
                  amount: invAmount ?? 0,
                  currency: invCurrency,
                  invoiceId: invInvoiceId,
                  quoteId: invQuoteId,
                  forceStripe: true,
                ),
          onUploadProof: (isMe || onUploadProof == null)
              ? null
              : () => onUploadProof!(
                  quoteId: invQuoteId,
                  amount: invAmount,
                  invoiceId: invInvoiceId,
                ),
        );

      case 'payment_proof':
        return PaymentProofCard(
          content: c,
          isDark: isDark,
          isBusinessMode: ref.watch(userModeProvider),
          isMe: isMe,
          onVerify: onVerifyPayment,
        );

      case 'payment_confirmed':
        return PaymentConfirmedCard(content: c, isDark: isDark);

      case 'business_card':
        return BusinessChatCard(content: c, isDark: isDark);

      case 'service_card':
        return ServiceChatCard(content: c, isDark: isDark);

      case 'event_card':
        return EventChatCard(content: c, isDark: isDark);

      case 'poll':
        return PollChatCard(content: c, isDark: isDark);

      case 'call_log':
        return CallLogChatCard(
          content: c,
          isMe: isMe,
          isDark: isDark,
        );

      case 'call_invite':
        return CallInviteChatCard(
          content: c,
          isMe: isMe,
          isDark: isDark,
        );

      case 'chat_action':
        return ChatActionBubble(
          content: c,
          isMe: isMe,
          t: translations,
          onActionSelected: onChatAction,
        );
    }

    // Linkify + optional rich preview for any URL in the text. The first
    // URL we find drives the preview card; the URL itself becomes tappable.
    final urlMatch =
        RegExp(r'(https?:\/\/[^\s<>"]+)', caseSensitive: false)
            .firstMatch(c);
    final textColor =
        isMe ? CkColors.neutral0 : (isDark ? CkColors.neutral0 : CkColors.black87);
    if (urlMatch == null) {
      return _ChatMarkdown(content: c, color: textColor, isMe: isMe);
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 280),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          LinkPreviewCard(
            url: urlMatch.group(0)!,
            isMe: isMe,
            isDark: isDark,
          ),
          const SizedBox(height: 6),
          _ChatMarkdown(content: c, color: textColor, isMe: isMe),
        ],
      ),
    );
  }
}

/// Renders a chat bubble body as markdown — supports **bold**, *italic*,
/// `code`, lists, and links. Greg (and other AI agents) emit markdown in
/// their replies; rendering it as plain text shows the raw asterisks,
/// which looks broken to clients. Links are made tappable via the same
/// path as `LinkifiedText` so URL behavior stays identical.
class _ChatMarkdown extends StatelessWidget {
  final String content;
  final Color color;
  final bool isMe;
  const _ChatMarkdown({
    required this.content,
    required this.color,
    required this.isMe,
  });

  @override
  Widget build(BuildContext context) {
    final base = TextStyle(fontFamily: 'GoogleSansFlex', color: color, fontSize: 15, height: 1.4);
    final linkColor = isMe ? CkColors.neutral0 : CkColors.info500;
    return MarkdownBody(
      data: content,
      // Markdown selectability is off here on purpose — the parent
      // ChatMessageRow already wraps long-press to copy and selectable
      // text inside a chat bubble fights with bubble pan/scroll.
      selectable: false,
      shrinkWrap: true,
      // No-op syntax highlighter; we only care about inline emphasis.
      styleSheet: MarkdownStyleSheet(
        p: base,
        strong: base.copyWith(fontWeight: FontWeight.w700),
        em: base.copyWith(fontStyle: FontStyle.italic),
        a: base.copyWith(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        // List item text inherits paragraph style; just trim spacing
        // so bullets sit close to their headers (otherwise the chat
        // bubble has awkward gaps between dashes and lines).
        listBullet: base,
        listIndent: 16,
        blockSpacing: 4,
        // Tighten heading sizes — chat bubbles aren't articles. Greg
        // sometimes emits "**Resumen:**" which Markdown parses as
        // strong; that case is fine. But if it ever emits real
        // headings (#, ##), we keep them small enough to fit.
        h1: base.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
        h2: base.copyWith(fontSize: 16, fontWeight: FontWeight.w700),
        h3: base.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
        // Inline code on a chat bubble: subtle background, monospace.
        code: TextStyle(fontFamily: 'GoogleSansFlex', 
          color: color,
          fontSize: 13.5,
          backgroundColor: isMe
              ? CkColors.neutral0.withValues(alpha: 0.18)
              : CkColors.neutral1000.withValues(alpha: 0.06),
        ),
      ),
      onTapLink: (text, href, title) async {
        if (href == null) return;
        try {
          await launchUrl(
            Uri.parse(href),
            mode: LaunchMode.externalApplication,
            webOnlyWindowName: '_blank',
          );
        } catch (_) {}
      },
    );
  }
}

/// Renders text content, with any HTTP(S) URL turned into a tappable span
/// styled with an underline and slightly different colour.
class LinkifiedText extends StatelessWidget {
  final String content;
  final TextStyle style;
  final bool isMe;
  const LinkifiedText({
    required this.content,
    required this.style,
    required this.isMe,
  });

  @override
  Widget build(BuildContext context) {
    final regex =
        RegExp(r'(https?:\/\/[^\s<>"]+)', caseSensitive: false);
    final matches = regex.allMatches(content).toList();
    if (matches.isEmpty) return Text(content, style: style);

    final spans = <InlineSpan>[];
    int cursor = 0;
    for (final m in matches) {
      if (m.start > cursor) {
        spans.add(TextSpan(text: content.substring(cursor, m.start)));
      }
      final url = m.group(0)!;
      spans.add(
        TextSpan(
          text: url,
          style: style.copyWith(
            decoration: TextDecoration.underline,
            color: isMe ? CkColors.neutral0 : CkColors.info500,
            fontWeight: FontWeight.w500,
          ),
          recognizer: TapGestureRecognizer()
            ..onTap = () async {
              try {
                await launchUrl(Uri.parse(url),
                    mode: LaunchMode.externalApplication,
                    webOnlyWindowName: '_blank');
              } catch (_) {}
            },
        ),
      );
      cursor = m.end;
    }
    if (cursor < content.length) {
      spans.add(TextSpan(text: content.substring(cursor)));
    }
    return Text.rich(TextSpan(style: style, children: spans));
  }
}

/// WhatsApp-style URL preview shown above a chat message that contains a
/// link. For YouTube we hit the public oEmbed endpoint (CORS-friendly) to
/// get the title + thumbnail; for any other URL we fall back to a generic
/// card with the site favicon + domain so the link still feels rich.
class LinkPreviewCard extends StatefulWidget {
  final String url;
  final bool isMe;
  final bool isDark;
  const LinkPreviewCard({
    required this.url,
    required this.isMe,
    required this.isDark,
  });

  @override
  State<LinkPreviewCard> createState() => LinkPreviewCardState();
}

class LinkPreviewCardState extends State<LinkPreviewCard> {
  String? _title;
  String? _author;
  String? _thumb;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String? _youtubeId(Uri uri) {
    final host = uri.host.toLowerCase();
    if (host.contains('youtu.be')) {
      return uri.pathSegments.isNotEmpty ? uri.pathSegments.first : null;
    }
    if (host.contains('youtube.com')) {
      if (uri.pathSegments.isNotEmpty &&
          uri.pathSegments.first == 'embed' &&
          uri.pathSegments.length > 1) {
        return uri.pathSegments[1];
      }
      return uri.queryParameters['v'];
    }
    return null;
  }

  Future<void> _load() async {
    try {
      final uri = Uri.tryParse(widget.url);
      if (uri == null) {
        if (mounted) setState(() => _ready = true);
        return;
      }
      final ytId = _youtubeId(uri);
      if (ytId != null) {
        // Optimistically set the thumbnail (always available without API).
        _thumb = 'https://img.youtube.com/vi/$ytId/hqdefault.jpg';
        // oEmbed gives us the title + author. CORS is allowed for this
        // endpoint, so this works on web too.
        try {
          final oe = await http.get(Uri.parse(
              'https://www.youtube.com/oembed?url=https://www.youtube.com/watch?v=$ytId&format=json'));
          if (oe.statusCode == 200) {
            final data = jsonDecode(oe.body) as Map<String, dynamic>;
            _title = data['title']?.toString();
            _author = data['author_name']?.toString();
          }
        } catch (e) {
          debugPrint('[LinkPreview] oEmbed failed: $e');
        }
      }
      if (mounted) setState(() => _ready = true);
    } catch (e) {
      debugPrint('[LinkPreview] load failed: $e');
      if (mounted) setState(() => _ready = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final isMe = widget.isMe;
    final uri = Uri.tryParse(widget.url);
    final host = uri?.host ?? widget.url;
    final bg = isMe
        ? CkColors.white12
        : (isDark ? CkColors.neutral0.withValues(alpha: 0.06) : CkColors.neutral1000.withValues(alpha: 0.04));
    final textColor =
        isMe ? CkColors.neutral0 : (isDark ? CkColors.neutral0 : CkColors.black87);
    final hasThumb = _thumb != null;

    return GestureDetector(
      onTap: () async {
        try {
          await launchUrl(Uri.parse(widget.url),
              mode: LaunchMode.externalApplication,
              webOnlyWindowName: '_blank');
        } catch (_) {}
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Container(
          decoration: BoxDecoration(
            color: bg,
            border: Border(
              left: BorderSide(
                color: isMe ? CkColors.white70 : CkColors.info500,
                width: 3,
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
                if (hasThumb)
                  AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CachedNetworkImage(
                          imageUrl: _thumb!,
                          fit: BoxFit.cover,
                          placeholder: (_, __) =>
                              Container(color: CkColors.black26),
                          errorWidget: (_, __, ___) =>
                              Container(color: CkColors.black26),
                        ),
                        const Center(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Color(0xCC000000),
                              shape: BoxShape.circle,
                            ),
                            child: Padding(
                              padding: EdgeInsets.all(8),
                              child: Icon(Icons.play_arrow_rounded,
                                  color: CkColors.neutral0, size: 26),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                  child: Row(
                    children: [
                      if (!hasThumb) ...[
                        Image.network(
                          'https://www.google.com/s2/favicons?domain=$host&sz=64',
                          width: 28,
                          height: 28,
                          errorBuilder: (_, __, ___) => Icon(
                            Icons.link,
                            size: 24,
                            color: isMe ? CkColors.white70 : CkColors.neutral500,
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_title != null && _title!.isNotEmpty)
                              Text(
                                _title!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: textColor,
                                ),
                              ),
                            if (_author != null && _author!.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  _author!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 11,
                                    color: textColor.withValues(alpha: 0.7),
                                  ),
                                ),
                              ),
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                host,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 11,
                                  color: textColor.withValues(alpha: 0.6),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
  }
}

/// Wrapper que pinta un anillo brillante pulsante alrededor de su `child`
/// durante 2 segundos y luego desaparece. Lo usa la `BookingChatCard`
/// cuando el chat se abrio desde una notificacion push de booking — el
/// usuario llega al chat y un pulso visual lo guia al mensaje del
/// booking en cuestion. Despues del fade out, el child queda intacto
/// como cualquier otro mensaje.
class _HighlightPulse extends StatefulWidget {
  final Widget child;
  const _HighlightPulse({required this.child});

  @override
  State<_HighlightPulse> createState() => _HighlightPulseState();
}

class _HighlightPulseState extends State<_HighlightPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _glow;

  @override
  void initState() {
    super.initState();
    // 2 ciclos de pulso (~1s cada uno) y despues clamp a 0. Total 2s.
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );
    // Pulso simetrico: 0 → 1 → 0 → 1 → 0 con curva ease.
    _glow = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 1),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 1),
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 1),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 1),
    ]).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
    // Pequeno delay para que el frame de mount termine + scroll.
    Future.delayed(const Duration(milliseconds: 150), () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _glow,
      builder: (context, child) {
        final v = _glow.value.clamp(0.0, 1.0);
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            boxShadow: v <= 0.001
                ? null
                : [
                    BoxShadow(
                      // Verde booking (matchea el accent de BookingChatCard).
                      color: CkColors.success500.withValues(alpha: 0.6 * v),
                      blurRadius: 20 * v,
                      spreadRadius: 4 * v,
                    ),
                  ],
          ),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

class BookingChatCard extends ConsumerWidget {
  final String bookingId;
  final BookingModel? booking;
  final bool isDark;
  final bool isLoading;
  final String? errorText;
  final VoidCallback? onManage;

  const BookingChatCard({
    required this.bookingId,
    required this.booking,
    required this.isDark,
    this.isLoading = false,
    this.errorText,
    this.onManage,
  });

  int? get _numericId =>
      int.tryParse(bookingId.replaceAll(RegExp(r'[^0-9]'), ''));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final numeric = _numericId;
    final isBusinessMode = ref.read(userModeProvider);
    final bg = isDark ? CkBnk.bnk2 : CkColors.neutral0;
    final border = isDark ? CkColors.white10 : CkColors.neutral300;
    final textColor = isDark ? CkColors.neutral0 : CkColors.black87;
    final subColor = isDark ? CkColors.white70 : CkColors.black54;
    final title = booking?.title ?? 'Reserva';
    final status = booking?.status.label;
    final dateStr = booking != null
        ? '${booking!.date.day.toString().padLeft(2, '0')}/${booking!.date.month.toString().padLeft(2, '0')}/${booking!.date.year}'
        : null;

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: numeric == null
          ? null
          : () => isBusinessMode
              ? context.push('/business/bookings/$numeric')
              : context.go('/client/booking?id=$numeric'),
      child: Container(
        width: 260,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: CkColors.success500.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    HugeIcons.strokeRoundedCalendar01,
                    color: CkColors.success500,
                    size: 16,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Booking',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: CkColors.success500,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: textColor,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (isLoading) ...[
              const SizedBox(height: 10),
              LinearProgressIndicator(
                minHeight: 3,
                backgroundColor: isDark ? CkColors.white10 : CkColors.black12,
              ),
            ] else if (errorText != null) ...[
              const SizedBox(height: 8),
              Text(
                errorText!,
                style: TextStyle(fontFamily: 'GoogleSansFlex', color: subColor, fontSize: 12),
              ),
            ] else ...[
              const SizedBox(height: 6),
              if (status != null)
                Text(
                  status,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', color: subColor, fontSize: 12),
                ),
              if (dateStr != null)
                Text(
                  dateStr,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', color: subColor, fontSize: 12),
                ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (onManage != null)
                    TextButton(
                      onPressed: onManage,
                      child: const Text(
                        'Gestionar',
                        style: TextStyle(
                          color: CkColors.success500,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  TextButton(
                    onPressed: numeric == null
                        ? null
                        : () => context.push(
                            isBusinessMode
                                ? '/business/tracking/$numeric'
                                : '/client/booking/tracking/$numeric',
                          ),
                    child: const Text(
                      'Ver tracking',
                      style: TextStyle(color: CkColors.primary500, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class MediaChatCard extends StatefulWidget {
  final String url;
  final String type;
  final bool isDark;
  const MediaChatCard({
    required this.url,
    required this.type,
    required this.isDark,
  });

  @override
  State<MediaChatCard> createState() => MediaChatCardState();
}

class MediaChatCardState extends State<MediaChatCard> {
  VideoPlayerController? _ctrl;
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final c = VideoPlayerController.networkUrl(Uri.parse(widget.url));
      await c.initialize();
      if (!mounted) {
        c.dispose();
        return;
      }
      setState(() {
        _ctrl = c;
        _ready = true;
      });
    } catch (e) {
      debugPrint('[MediaChatCard] init failed: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _openFullscreen() async {
    final ctrl = _ctrl;
    if (ctrl == null || !_ready) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => VideoFullscreenPlayer(url: widget.url),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const aspect = 16 / 10; // matches WhatsApp's preview proportions
    const width = 240.0;
    const height = width / aspect;
    final isDark = widget.isDark;

    if (_failed) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: isDark ? CkBnk.bnk2 : CkColors.neutral200,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Center(
          child: Icon(
            HugeIcons.strokeRoundedAlert01,
            color: isDark ? CkColors.white54 : CkColors.black45,
          ),
        ),
      );
    }
    if (!_ready || _ctrl == null) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: isDark ? CkBnk.bnk2 : CkColors.neutral200,
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    final ctrl = _ctrl!;
    return GestureDetector(
      onTap: _openFullscreen,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          width: width,
          height: height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // First frame as the preview — VideoPlayer at position 0 paints
              // it for free. We don't auto-play to keep the chat scroll
              // smooth and to avoid mass network usage.
              FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: ctrl.value.size.width,
                  height: ctrl.value.size.height,
                  child: VideoPlayer(ctrl),
                ),
              ),
              // Subtle bottom gradient so the duration text stays legible.
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0x99000000)],
                  ),
                ),
              ),
              const Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color(0xCC000000),
                    shape: BoxShape.circle,
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(10),
                    child: Icon(Icons.play_arrow_rounded,
                        color: CkColors.neutral0, size: 32),
                  ),
                ),
              ),
              Positioned(
                left: 10,
                bottom: 8,
                child: Row(
                  children: [
                    const Icon(Icons.videocam,
                        color: CkColors.neutral0, size: 14),
                    const SizedBox(width: 4),
                    Text(
                      _formatDuration(ctrl.value.duration),
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.neutral0,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class VideoFullscreenPlayer extends StatefulWidget {
  final String url;
  const VideoFullscreenPlayer({required this.url});

  @override
  State<VideoFullscreenPlayer> createState() =>
      VideoFullscreenPlayerState();
}

class VideoFullscreenPlayerState extends State<VideoFullscreenPlayer> {
  late final VideoPlayerController _ctrl;
  bool _ready = false;
  bool _showControls = true;

  @override
  void initState() {
    super.initState();
    _ctrl = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    _ctrl.initialize().then((_) {
      if (!mounted) return;
      setState(() => _ready = true);
      _ctrl.play();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CkColors.neutral1000,
      appBar: AppBar(
        backgroundColor: CkColors.neutral1000,
        iconTheme: const IconThemeData(color: CkColors.neutral0),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: GestureDetector(
        onTap: () => setState(() => _showControls = !_showControls),
        child: Center(
          child: !_ready
              ? const CircularProgressIndicator(color: CkColors.neutral0)
              : Stack(
                  alignment: Alignment.center,
                  children: [
                    AspectRatio(
                      aspectRatio: _ctrl.value.aspectRatio,
                      child: VideoPlayer(_ctrl),
                    ),
                    if (_showControls)
                      Container(
                        color: const Color(0x44000000),
                        alignment: Alignment.center,
                        child: IconButton(
                          iconSize: 64,
                          icon: Icon(
                            _ctrl.value.isPlaying
                                ? Icons.pause_circle_filled
                                : Icons.play_circle_filled,
                            color: CkColors.neutral0,
                          ),
                          onPressed: () => setState(() {
                            if (_ctrl.value.isPlaying) {
                              _ctrl.pause();
                            } else {
                              _ctrl.play();
                            }
                          }),
                        ),
                      ),
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: 24,
                      child: ValueListenableBuilder<VideoPlayerValue>(
                        valueListenable: _ctrl,
                        builder: (_, v, __) {
                          return Column(
                            children: [
                              VideoProgressIndicator(
                                _ctrl,
                                allowScrubbing: true,
                                colors: const VideoProgressColors(
                                  playedColor: CkColors.info500,
                                  bufferedColor: CkColors.white24,
                                  backgroundColor: CkColors.white12,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    _format(v.position),
                                    style: const TextStyle(
                                        color: CkColors.neutral0, fontSize: 12),
                                  ),
                                  Text(
                                    _format(v.duration),
                                    style: const TextStyle(
                                        color: CkColors.neutral0, fontSize: 12),
                                  ),
                                ],
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  String _format(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}

class AudioChatCard extends StatefulWidget {
  final String content;
  final bool isDark;
  const AudioChatCard({required this.content, required this.isDark});

  @override
  State<AudioChatCard> createState() => AudioChatCardState();
}

class AudioChatCardState extends State<AudioChatCard> {
  late final AudioPlayer _player;
  bool _isPlaying = false;
  bool _sourceLoaded = false;
  Duration _position = Duration.zero;
  Duration _total = Duration.zero;
  String? _audioUrl;
  int _durationMs = 0;

  /// Playback speed cycles: 1×  →  1.5×  →  2×  →  1×
  static const List<double> _speeds = [1.0, 1.5, 2.0];
  int _speedIndex = 0;
  double get _speed => _speeds[_speedIndex];

  @override
  void initState() {
    super.initState();
    _player = AudioPlayer();
    _parseContent();
    _player.onPlayerStateChanged.listen((state) {
      if (mounted) setState(() => _isPlaying = state == PlayerState.playing);
    });
    _player.onPositionChanged.listen((pos) {
      if (mounted) setState(() => _position = pos);
    });
    _player.onDurationChanged.listen((dur) {
      if (mounted) setState(() => _total = dur);
    });
    _player.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() {
          _isPlaying = false;
          _position = Duration.zero;
          _sourceLoaded = false;
        });
      }
    });
  }

  void _parseContent() {
    try {
      final decoded = jsonDecode(widget.content) as Map<String, dynamic>;
      _audioUrl = decoded['url'] as String?;
      _durationMs = (decoded['duration_ms'] as num?)?.toInt() ?? 0;
    } catch (_) {
      _audioUrl = widget.content;
    }
    if (_durationMs > 0) {
      _total = Duration(milliseconds: _durationMs);
    }
  }

  Future<void> _togglePlay() async {
    if (_audioUrl == null) return;
    if (_isPlaying) {
      await _player.pause();
    } else if (_sourceLoaded) {
      // Resume from paused position — keeps current seek position.
      await _player.resume();
      // Apply speed after resume (web needs it after audio is active).
      await _player.setPlaybackRate(_speed);
    } else {
      // First play or after completion — load the source fresh.
      await _player.play(UrlSource(_audioUrl!));
      _sourceLoaded = true;
      // Apply speed AFTER play starts (web ignores it before).
      await _player.setPlaybackRate(_speed);
    }
  }

  void _cycleSpeed() {
    setState(() {
      _speedIndex = (_speedIndex + 1) % _speeds.length;
    });
    _player.setPlaybackRate(_speed);
  }

  void _seekTo(double value) {
    if (_total.inMilliseconds <= 0) return;
    final newPos = Duration(milliseconds: (value * _total.inMilliseconds).round());
    _player.seek(newPos);
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(1, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const accent = CkColors.info500;
    final muted = widget.isDark ? CkColors.white38 : CkColors.black38;
    final textMuted = widget.isDark ? CkColors.white54 : CkColors.black45;

    final progress = _total.inMilliseconds > 0
        ? (_position.inMilliseconds / _total.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    final elapsed = _fmt(_position);
    final totalStr = _total > Duration.zero
        ? _fmt(_total)
        : (_durationMs > 0 ? _fmt(Duration(milliseconds: _durationMs)) : '0:00');

    final speedLabel = _speed == 1.0
        ? '1×'
        : _speed == 1.5
            ? '1.5×'
            : '2×';

    return Container(
      width: 260,
      padding: const EdgeInsets.fromLTRB(8, 8, 10, 6),
      decoration: BoxDecoration(
        color: widget.isDark ? CkBnk.bnk2 : CkColors.neutral0,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: widget.isDark ? CkColors.white10 : CkColors.neutral200,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Row 1: Play + Slider + Speed ──
          Row(
            children: [
              // Play / Pause button
              GestureDetector(
                onTap: _togglePlay,
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [CkColors.info500, CkColors.primary500],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _isPlaying
                        ? HugeIcons.strokeRoundedPause
                        : HugeIcons.strokeRoundedPlay,
                    color: CkColors.neutral0,
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              // Seekable slider
              Expanded(
                child: SliderTheme(
                  data: SliderThemeData(
                    trackHeight: 3,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 6,
                      pressedElevation: 4,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 14,
                    ),
                    activeTrackColor: accent,
                    inactiveTrackColor: muted.withValues(alpha: 0.3),
                    thumbColor: accent,
                    overlayColor: accent.withValues(alpha: 0.15),
                  ),
                  child: Slider(
                    value: progress,
                    onChanged: _seekTo,
                  ),
                ),
              ),
              const SizedBox(width: 2),
              // Speed toggle
              GestureDetector(
                onTap: _cycleSpeed,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _speed != 1.0
                        ? accent.withValues(alpha: 0.15)
                        : (widget.isDark
                            ? CkColors.neutral0.withValues(alpha: 0.08)
                            : CkColors.neutral1000.withValues(alpha: 0.05)),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    speedLabel,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _speed != 1.0 ? accent : textMuted,
                    ),
                  ),
                ),
              ),
            ],
          ),
          // ── Row 2: Duration info ──
          Padding(
            padding: const EdgeInsets.only(left: 44, right: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Show elapsed only when playing or has progress
                if (_isPlaying || _position > Duration.zero)
                  Text(
                    elapsed,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                      color: accent,
                    ),
                  )
                else
                  const SizedBox.shrink(),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      HugeIcons.strokeRoundedMic01,
                      size: 11,
                      color: _isPlaying ? accent : muted,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      totalStr,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: textMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class DocumentChatCard extends StatelessWidget {
  final String content;
  final bool isDark;
  const DocumentChatCard({required this.content, required this.isDark});

  @override
  Widget build(BuildContext context) {
    Map<String, dynamic> data = {};
    String? rawUrl;
    if (content.trimLeft().startsWith('{')) {
      try {
        data = jsonDecode(content) as Map<String, dynamic>;
      } catch (_) {}
    } else if (content.startsWith('http')) {
      // Plain URL — recover the filename from the path so old messages
      // (sent as raw URL strings) still render with a proper card.
      rawUrl = content.trim();
    }

    String name = (data['name'] as String?) ?? '';
    final urlFromData = (data['url'] as String?) ?? rawUrl ?? content;
    if (name.isEmpty && urlFromData.isNotEmpty) {
      try {
        final segments = Uri.parse(urlFromData).pathSegments;
        if (segments.isNotEmpty) name = Uri.decodeComponent(segments.last);
      } catch (_) {}
    }

    // Strip the timestamp prefix our uploader prepends (`1737...123_real.pdf`
    // → `real.pdf`) so the user sees the real file name they chose.
    final tsPrefix = RegExp(r'^\d{10,}_');
    if (tsPrefix.hasMatch(name)) {
      name = name.replaceFirst(tsPrefix, '');
    }
    // If the name is still a generic placeholder (`file_<digits>` with no
    // extension), drop it — show the friendlier "Documento" label instead.
    if (RegExp(r'^file_\d+$').hasMatch(name)) name = '';
    if (name.isEmpty) name = 'Documento';

    final sizeBytes = (data['size'] as num?)?.toInt();
    String sizeStr = '';
    if (sizeBytes != null) {
      if (sizeBytes < 1024) {
        sizeStr = '${sizeBytes}B';
      } else if (sizeBytes < 1024 * 1024) {
        sizeStr = '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
      } else {
        sizeStr = '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
      }
    }
    // Try the explicit type field first, then the filename, then the URL
    // (catches URLs like `.../file.pdf?token=...`).
    String ext = (data['type'] as String?) ?? '';
    if (ext.isEmpty && name.contains('.')) {
      ext = name.split('.').last;
    }
    if (ext.isEmpty && urlFromData.isNotEmpty) {
      final m = RegExp(r'\.([a-zA-Z0-9]{2,5})(\?|$)').firstMatch(urlFromData);
      if (m != null) ext = m.group(1)!;
    }
    if (ext.isEmpty) ext = 'FILE';
    ext = ext.toUpperCase();
    if (ext.length > 4) ext = ext.substring(0, 4);
    // Build the human-readable type label shown above the size.
    final typeLabel = () {
      switch (ext.toLowerCase()) {
        case 'pdf': return 'PDF';
        case 'doc':
        case 'docx': return 'Word';
        case 'xls':
        case 'xlsx':
        case 'csv': return 'Excel';
        case 'ppt':
        case 'pptx': return 'PowerPoint';
        case 'zip':
        case 'rar':
        case '7z': return 'Archivo comprimido';
        case 'txt': return 'Texto';
        default: return ext == 'FILE' ? 'Archivo' : ext;
      }
    }();

    // Color the icon by file family for quick recognition.
    Color iconColor;
    final lext = ext.toLowerCase();
    if (lext == 'pdf') {
      iconColor = CkColors.error500;
    } else if (['doc', 'docx', 'txt'].contains(lext)) {
      iconColor = CkColors.info500;
    } else if (['xls', 'xlsx', 'csv'].contains(lext)) {
      iconColor = CkColors.success500;
    } else if (['ppt', 'pptx'].contains(lext)) {
      iconColor = CkColors.warning500;
    } else if (['zip', 'rar', '7z'].contains(lext)) {
      iconColor = CkColors.secondary500;
    } else {
      iconColor = CkColors.warning500;
    }
    final bg = isDark ? CkBnk.bnk2 : CkColors.neutral0;
    return Container(
      width: 240,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? CkColors.white10 : CkColors.neutral300,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  HugeIcons.strokeRoundedFile01,
                  color: iconColor,
                  size: 20,
                ),
                Text(
                  ext,
                  style: TextStyle(
                    color: iconColor,
                    fontSize: 8,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: isDark ? CkColors.neutral0 : CkColors.black87,
                  ),
                ),
                Text(
                  sizeStr.isEmpty ? typeLabel : '$typeLabel · $sizeStr',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 11,
                    color: isDark ? CkColors.white54 : CkColors.black45,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(
              HugeIcons.strokeRoundedDownload01,
              color: isDark ? CkColors.white70 : CkColors.black54,
              size: 20,
            ),
            onPressed: () async {
              if (urlFromData.isEmpty || !urlFromData.startsWith('http')) {
                return;
              }
              // Build a "nice" download filename — the user-facing one if
              // we have it, otherwise `Documento.<ext>`. Append it as the
              // ?download=... query param so Supabase Storage returns
              // Content-Disposition: attachment; filename=<this> and the
              // browser saves the file with a sensible name + extension.
              String downloadName = name == 'Documento'
                  ? 'Documento.${ext.toLowerCase()}'
                  : name;
              if (!downloadName.contains('.') && ext.toLowerCase() != 'file') {
                downloadName = '$downloadName.${ext.toLowerCase()}';
              }
              final uri = Uri.parse(urlFromData);
              final downloadUrl = uri.replace(
                queryParameters: {
                  ...uri.queryParameters,
                  'download': downloadName,
                },
              );
              try {
                await launchUrl(
                  downloadUrl,
                  mode: LaunchMode.externalApplication,
                  webOnlyWindowName: '_blank',
                );
              } catch (e) {
                debugPrint('[DocCard] download failed: $e');
              }
            },
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }
}

class InvoiceChatCard extends StatelessWidget {
  final String content;
  final bool isMe;
  final bool isDark;
  final VoidCallback? onPayNow;
  final VoidCallback? onPayStripe;
  final VoidCallback? onUploadProof;

  const InvoiceChatCard({
    required this.content,
    required this.isMe,
    required this.isDark,
    this.onPayNow,
    this.onPayStripe,
    this.onUploadProof,
  });

  @override
  Widget build(BuildContext context) {
    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(content) as Map<String, dynamic>;
    } catch (_) {}
    final amount = (data['amount'] as num?)?.toDouble() ?? 0.0;
    final currency = (data['currency'] as String? ?? 'USD').toUpperCase();
    final description = data['description'] as String? ?? '';
    final status = data['status'] as String? ?? 'pending';
    final isPaid = status == 'paid';

    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final accentColor = CkColors.primary500;

    return Container(
      width: 280,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.08)
              : CkColors.neutral1000.withValues(alpha: 0.05),
        ),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: isDark ? 0.3 : 0.08),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header with Majestic Gradient
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isPaid
                    ? [CkColors.success500, CkColors.success600]
                    : [CkColors.primary500, CkColors.primary700],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(23),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: CkColors.neutral0.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isPaid
                        ? HugeIcons.strokeRoundedCheckmarkCircle01
                        : HugeIcons.strokeRoundedReceiptDollar,
                    color: CkColors.neutral0,
                    size: 16,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  isPaid ? 'PAGO COMPLETADO' : 'SOLICITUD DE PAGO',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: CkColors.neutral0,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                  ),
                ),
                const Spacer(),
                if (!isPaid)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: CkColors.neutral0.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'PENDIENTE',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.neutral0,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  '\$${amount.toStringAsFixed(2)}',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: isDark ? CkColors.neutral0 : CkColors.neutral800,
                    fontSize: 36,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                  ),
                ),
                Text(
                  currency,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: accentColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2,
                  ),
                ),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? CkColors.neutral0.withValues(alpha: 0.03)
                          : CkColors.neutral50,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      description,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: isDark ? CkColors.white70 : CkColors.black54,
                        fontSize: 13,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],

                if (!isPaid && !isMe) ...[
                  const SizedBox(height: 24),
                  // Primary Stripe Button
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: CkColors.primary600.withValues(alpha: 0.3),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ElevatedButton(
                        onPressed: onPayStripe,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: CkBnk.bnk1,
                          foregroundColor: CkColors.neutral0,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              HugeIcons.strokeRoundedCreditCard,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'PAGAR',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Secondary Transfer Button
                  SizedBox(
                    width: double.infinity,
                    child: TextButton.icon(
                      onPressed: onUploadProof,
                      icon: const Icon(
                        HugeIcons.strokeRoundedUpload01,
                        size: 16,
                      ),
                      label: Text(
                        'Transferencia Bancaria',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: isDark
                            ? CkColors.white60
                            : CkColors.black45,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                ],

                if (isPaid) ...[
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: CkColors.success500.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: CkColors.success500.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          HugeIcons.strokeRoundedCheckmarkCircle01,
                          color: CkColors.success500,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Transacción Completada',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            color: CkColors.success500,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Payment proof card ────────────────────────────────────────────────────────

class PaymentProofCard extends StatelessWidget {
  final String content;
  final bool isDark;
  final bool isBusinessMode;
  final bool isMe;
  final void Function(bool approved)? onVerify;
  const PaymentProofCard({
    required this.content,
    required this.isDark,
    this.isBusinessMode = false,
    this.isMe = false,
    this.onVerify,
  });

  @override
  Widget build(BuildContext context) {
    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(content) as Map<String, dynamic>;
    } catch (_) {}
    final url = data['url'] as String? ?? '';
    final fileType = data['fileType'] as String? ?? 'image';
    final quoteId = data['quoteId'] as String?;
    final invoiceId = data['invoiceId'] as String?;
    final amount = (data['amount'] as num?)?.toDouble();
    final bg = isDark ? CkBnk.bnk2 : CkColors.neutral0;
    final isImage = fileType == 'image' && url.isNotEmpty;
    final showVerifyButtons =
        isBusinessMode && !isMe && (invoiceId != null || quoteId != null);

    return Container(
      width: 260,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? CkColors.white10 : CkColors.neutral300,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: CkColors.success500.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  HugeIcons.strokeRoundedCheckmarkBadge01,
                  color: CkColors.success500,
                  size: 16,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Comprobante de pago',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: CkColors.success500,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: CkColors.warning500.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'En revisión',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: CkColors.warning500,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (isImage)
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.network(
                url,
                height: 140,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  height: 80,
                  decoration: BoxDecoration(
                    color: isDark ? CkColors.white10 : CkColors.neutral100,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    HugeIcons.strokeRoundedImageNotFound01,
                    color: CkColors.neutral500,
                  ),
                ),
              ),
            )
          else
            Container(
              height: 64,
              decoration: BoxDecoration(
                color: CkColors.warning500.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    HugeIcons.strokeRoundedFile01,
                    color: CkColors.warning500,
                    size: 28,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'PDF adjunto',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.warning500,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          if (amount != null) ...[
            const SizedBox(height: 8),
            Text(
              '\$${amount.toStringAsFixed(2)}',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: isDark ? CkColors.neutral0 : CkColors.black87,
              ),
            ),
          ],
          if (quoteId != null)
            Text(
              'Cotización #$quoteId',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: isDark ? CkColors.white38 : CkColors.black38,
                fontSize: 11,
              ),
            ),
          if (invoiceId != null)
            Text(
              'Factura #$invoiceId',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: isDark ? CkColors.white38 : CkColors.black38,
                fontSize: 11,
              ),
            ),
          if (showVerifyButtons) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => onVerify?.call(true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: CkColors.success500,
                      foregroundColor: CkColors.neutral0,
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      'Aprobar',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => onVerify?.call(false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: CkColors.error500,
                      side: const BorderSide(color: CkColors.error500),
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      'Rechazar',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ── Payment confirmed card ────────────────────────────────────────────────────

class PaymentConfirmedCard extends StatelessWidget {
  final String content;
  final bool isDark;
  const PaymentConfirmedCard({required this.content, required this.isDark});

  @override
  Widget build(BuildContext context) {
    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(content) as Map<String, dynamic>;
    } catch (_) {}
    final amount = (data['amount'] as num?)?.toDouble();
    final currency = data['currency'] as String? ?? 'USD';
    final invoiceId = data['invoiceId']?.toString();
    final bg = isDark ? CkBnk.bnk2 : CkColors.success50;
    final textColor = isDark ? CkColors.neutral0 : CkColors.black87;
    final subColor = isDark ? CkColors.white60 : CkColors.black54;

    return Container(
      width: 260,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: CkColors.success500.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: CkColors.success500.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  HugeIcons.strokeRoundedCheckmarkCircle01,
                  color: CkColors.success500,
                  size: 16,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Pago realizado',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: CkColors.success500,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: CkColors.success500.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Wallet',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: CkColors.success500,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (amount != null)
            Text(
              '\$${amount.toStringAsFixed(2)} ${currency.toUpperCase()}',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: textColor,
              ),
            ),
          const SizedBox(height: 4),
          Text(
            'Pagado desde tu wallet',
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: subColor),
          ),
          if (invoiceId != null) ...[
            const SizedBox(height: 2),
            Text(
              'Factura #$invoiceId',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 11,
                color: isDark ? CkColors.white30 : CkColors.black38,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Business card ─────────────────────────────────────────────────────────────

class BusinessChatCard extends StatelessWidget {
  final String content;
  final bool isDark;
  const BusinessChatCard({required this.content, required this.isDark});

  @override
  Widget build(BuildContext context) {
    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(content) as Map<String, dynamic>;
    } catch (_) {}
    final id = data['id'];
    final name = data['name'] as String? ?? 'Negocio';
    final description = data['description'] as String? ?? '';
    final image = data['image'] as String? ?? '';
    final bg = isDark ? CkBnk.bnk2 : CkColors.neutral0;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: id != null ? () => context.push('/public/business/$id') : null,
      child: Container(
        width: 260,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? CkColors.white10 : CkColors.neutral300,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: CkColors.primary500.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    HugeIcons.strokeRoundedStore01,
                    color: CkColors.primary500,
                    size: 16,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Negocio',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: CkColors.primary500,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                if (image.isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: CachedNetworkImage(
                      imageUrl: image,
                      width: 48,
                      height: 48,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => Container(
                        width: 48,
                        height: 48,
                        color: CkColors.primary500.withValues(alpha: 0.2),
                        child: const Icon(
                          HugeIcons.strokeRoundedStore01,
                          color: CkColors.primary500,
                        ),
                      ),
                    ),
                  )
                else
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: CkColors.primary500.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      HugeIcons.strokeRoundedStore01,
                      color: CkColors.primary500,
                      size: 24,
                    ),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: isDark ? CkColors.neutral0 : CkColors.black87,
                        ),
                      ),
                      if (description.isNotEmpty)
                        Text(
                          description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 11,
                            color: isDark ? CkColors.white54 : CkColors.black45,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                'Ver perfil →',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: CkColors.primary500,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Service card ──────────────────────────────────────────────────────────────

class ServiceChatCard extends StatelessWidget {
  final String content;
  final bool isDark;
  const ServiceChatCard({required this.content, required this.isDark});

  @override
  Widget build(BuildContext context) {
    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(content) as Map<String, dynamic>;
    } catch (_) {}
    final name = data['name'] as String? ?? 'Servicio';
    final description = data['description'] as String? ?? '';
    final price = data['price'] as String? ?? '0';
    final image = data['image'] as String? ?? '';
    final businessId = data['business_id'];
    final businessName = data['business_name'] as String? ?? '';
    final bg = isDark ? CkBnk.bnk2 : CkColors.neutral0;
    return Container(
      width: 260,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? CkColors.white10 : CkColors.neutral300,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: CkColors.success500.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  HugeIcons.strokeRoundedPenTool01,
                  color: CkColors.success500,
                  size: 16,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Servicio',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: CkColors.success500,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (businessName.isNotEmpty) ...[
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    '· $businessName',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: isDark ? CkColors.white38 : CkColors.black38,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (image.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: CachedNetworkImage(
                    imageUrl: image,
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                    errorWidget: (_, _, _) => Container(
                      width: 48,
                      height: 48,
                      color: CkColors.success500.withValues(alpha: 0.2),
                      child: const Icon(
                        HugeIcons.strokeRoundedPenTool01,
                        color: CkColors.success500,
                      ),
                    ),
                  ),
                )
              else
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: CkColors.success500.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    HugeIcons.strokeRoundedPenTool01,
                    color: CkColors.success500,
                    size: 24,
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: isDark ? CkColors.neutral0 : CkColors.black87,
                      ),
                    ),
                    if (description.isNotEmpty)
                      Text(
                        description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 11,
                          color: isDark ? CkColors.white54 : CkColors.black45,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '\$$price',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: CkColors.success500,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              ElevatedButton(
                onPressed: businessId != null
                    ? () => context.push('/public/business/$businessId')
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: CkColors.success500,
                  foregroundColor: CkColors.neutral0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'Reservar',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Event card ────────────────────────────────────────────────────────────────

class EventChatCard extends StatelessWidget {
  final String content;
  final bool isDark;
  const EventChatCard({required this.content, required this.isDark});

  @override
  Widget build(BuildContext context) {
    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(content) as Map<String, dynamic>;
    } catch (_) {}
    final title = data['title'] as String? ?? 'Evento';
    final description = data['description'] as String? ?? '';
    final startDateStr = data['start_date'] as String?;
    final startDate = startDateStr != null
        ? DateTime.tryParse(startDateStr)
        : null;
    final location = data['location'] as String? ?? '';
    final priceCents = data['price_cents'];
    final priceStr = priceCents != null
        ? '\$${((priceCents as num) / 100).toStringAsFixed(2)}'
        : 'Gratis';
    final image = data['image'] as String? ?? '';
    final businessId = data['business_id'];
    final bg = isDark ? CkBnk.bnk2 : CkColors.neutral0;

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: businessId != null
          ? () => context.push('/public/business/$businessId')
          : null,
      child: Container(
        width: 260,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? CkColors.white10 : CkColors.neutral300,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
              child: image.isNotEmpty
                  ? CachedNetworkImage(
                      imageUrl: image,
                      height: 90,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => _banner(),
                    )
                  : _banner(),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFF06B6D4,
                          ).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Icon(
                          HugeIcons.strokeRoundedCalendar01,
                          color: CkColors.info500,
                          size: 13,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Evento',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: CkColors.info500,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    title,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: isDark ? CkColors.neutral0 : CkColors.black87,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: isDark ? CkColors.white54 : CkColors.black45,
                        fontSize: 11,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  if (startDate != null)
                    Row(
                      children: [
                        const Icon(
                          HugeIcons.strokeRoundedCalendar01,
                          size: 11,
                          color: CkColors.info500,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${startDate.day}/${startDate.month}/${startDate.year}',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            color: isDark ? CkColors.white60 : CkColors.black54,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  if (location.isNotEmpty)
                    Row(
                      children: [
                        const Icon(
                          HugeIcons.strokeRoundedLocation01,
                          size: 11,
                          color: CkColors.info500,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            location,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              color: isDark ? CkColors.white60 : CkColors.black54,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        priceStr,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: CkColors.info500,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Ver evento →',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: CkColors.primary500,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _banner() => Container(
    height: 90,
    width: double.infinity,
    decoration: const BoxDecoration(
      color: CkColors.info500,
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    child: const Icon(
      HugeIcons.strokeRoundedCalendar01,
      color: CkColors.neutral0,
      size: 36,
    ),
  );
}

// ── Poll card ─────────────────────────────────────────────────────────────────

class PollChatCard extends StatefulWidget {
  final String content;
  final bool isDark;
  const PollChatCard({required this.content, required this.isDark});
  @override
  State<PollChatCard> createState() => PollChatCardState();
}

class PollChatCardState extends State<PollChatCard> {
  String? _myVote;

  @override
  Widget build(BuildContext context) {
    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(widget.content) as Map<String, dynamic>;
    } catch (_) {}
    final question = data['question'] as String? ?? 'Encuesta';
    final options = List<String>.from(data['options'] as List? ?? []);
    final votes = Map<String, int>.from(
      (data['votes'] as Map?)?.map(
            (k, v) => MapEntry(k.toString(), (v as num).toInt()),
          ) ??
          {},
    );
    final total =
        (data['total'] as num?)?.toInt() ??
        votes.values.fold<int>(0, (a, b) => a + b);
    final bg = widget.isDark ? CkBnk.bnk2 : CkColors.neutral0;

    return Container(
      width: 260,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: widget.isDark ? CkColors.white10 : CkColors.neutral300,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: CkColors.warning500.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  HugeIcons.strokeRoundedBarChart,
                  color: CkColors.warning500,
                  size: 16,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Encuesta',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: CkColors.warning500,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            question,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              color: widget.isDark ? CkColors.neutral0 : CkColors.black87,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          ...options.map((opt) {
            final count = votes[opt] ?? 0;
            final pct = total > 0 ? count / total : 0.0;
            final isVoted = _myVote == opt;
            return GestureDetector(
              onTap: () => setState(() => _myVote = opt),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            opt,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              color: isVoted
                                  ? CkColors.warning500
                                  : (widget.isDark
                                        ? CkColors.white70
                                        : CkColors.black87),
                              fontWeight: isVoted
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        Text(
                          '${(pct * 100).toStringAsFixed(0)}%',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            color: widget.isDark
                                ? CkColors.white54
                                : CkColors.black45,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Stack(
                      children: [
                        Container(
                          height: 6,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: widget.isDark
                                ? CkColors.white10
                                : CkColors.black12,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                        FractionallySizedBox(
                          widthFactor: pct.clamp(0.0, 1.0),
                          child: Container(
                            height: 6,
                            decoration: BoxDecoration(
                              color: isVoted
                                  ? CkColors.warning500
                                  : const Color(
                                      0xFFF97316,
                                    ).withValues(alpha: 0.4),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 4),
          Text(
            '$total voto${total != 1 ? 's' : ''}',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              color: widget.isDark ? CkColors.white38 : CkColors.black38,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

class CallLogChatCard extends StatelessWidget {
  final String content;
  final bool isMe;
  final bool isDark;

  const CallLogChatCard({
    required this.content,
    required this.isMe,
    required this.isDark,
  });

  Map<String, dynamic> _parse() {
    try {
      return jsonDecode(content) as Map<String, dynamic>;
    } catch (_) {
      return const {};
    }
  }

  String _formatDuration(int seconds) {
    if (seconds <= 0) return '';
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    final h = seconds ~/ 3600;
    if (h > 0) return '$h:$m:$s';
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final data = _parse();
    final isVideo = data['is_video'] == true;
    final missed = data['missed'] == true;
    final durationSec = (data['duration_seconds'] as num?)?.toInt() ?? 0;
    final outgoing = isMe;
    final endedAt = DateTime.tryParse(data['ended_at']?.toString() ?? '');

    IconData icon;
    Color iconColor;
    String label;
    if (missed) {
      icon = isVideo
          ? HugeIcons.strokeRoundedVideoOff
          : HugeIcons.strokeRoundedCallEnd01;
      iconColor = CkColors.error500;
      label = isVideo ? 'Videollamada perdida' : 'Llamada perdida';
    } else if (outgoing) {
      icon = isVideo
          ? HugeIcons.strokeRoundedVideo01
          : HugeIcons.strokeRoundedArrowUpRight01;
      iconColor = CkColors.info500;
      label = isVideo ? 'Videollamada saliente' : 'Llamada saliente';
    } else {
      icon = isVideo
          ? HugeIcons.strokeRoundedVideo01
          : HugeIcons.strokeRoundedArrowDownLeft01;
      iconColor = CkColors.success500;
      label = isVideo ? 'Videollamada entrante' : 'Llamada entrante';
    }

    final duration = _formatDuration(durationSec);
    final timeStr = endedAt == null
        ? ''
        : '${endedAt.toLocal().hour.toString().padLeft(2, '0')}:${endedAt.toLocal().minute.toString().padLeft(2, '0')}';
    final baseSubtitle = missed
        ? 'Toca para devolver la llamada'
        : (duration.isEmpty ? 'Sin respuesta' : duration);
    final subtitle = timeStr.isEmpty
        ? baseSubtitle
        : '$baseSubtitle · $timeStr';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.04)
            : CkColors.neutral1000.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(12),
      ),
      // The Column inside the Row used to be unconstrained, so when
      // the subtitle ('Toca para devolver la llamada · 01:45') was
      // wider than the parent bubble Flutter logged
      // "RIGHT OVERFLOWED BY 11 PIXELS" with the yellow/black tape.
      // Flexible + softWrap on the subtitle clamps it to the
      // available width and wraps gracefully.
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 18, color: iconColor),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? CkColors.neutral0 : CkColors.black87,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 11,
                    color: CkColors.neutral500,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class CallInviteChatCard extends StatelessWidget {
  final String content;
  final bool isMe;
  final bool isDark;

  const CallInviteChatCard({
    required this.content,
    required this.isMe,
    required this.isDark,
  });

  Map<String, dynamic> _parse() {
    try {
      return jsonDecode(content) as Map<String, dynamic>;
    } catch (_) {
      return const {};
    }
  }

  void _join(BuildContext context, Map<String, dynamic> data) {
    final callId = (data['call_id'] as String?)?.trim();
    if (callId == null || callId.isEmpty) return;
    final isVideo = data['is_video'] == true;
    final inviterName = (data['inviter_name'] as String?) ?? '';
    final inviterImage = data['inviter_image'] as String?;
    final inviterId = (data['inviter_id'] as num?)?.toInt();

    final qs = <String, String>{
      'isCaller': 'false',
      'isVideo': isVideo.toString(),
      if (inviterId != null) 'receiverId': inviterId.toString(),
    };
    final qp = Uri(queryParameters: qs).query;

    context.push(
      '/call/$callId?$qp',
      extra: {
        'name': inviterName,
        'image': inviterImage,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _parse();
    final isVideo = data['is_video'] == true;
    final inviterName = (data['inviter_name'] as String?) ?? 'Alguien';

    const accent = CkColors.info500;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.04)
            : CkColors.neutral1000.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isVideo
                      ? HugeIcons.strokeRoundedVideo01
                      : HugeIcons.strokeRoundedCall,
                  size: 18,
                  color: accent,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isMe
                          ? 'Invitación enviada'
                          : '$inviterName te invita',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isDark ? CkColors.neutral0 : CkColors.black87,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isVideo ? 'Videollamada' : 'Llamada',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 11,
                        color: CkColors.neutral500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!isMe) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _join(context, data),
                icon: Icon(
                  isVideo
                      ? HugeIcons.strokeRoundedVideo01
                      : HugeIcons.strokeRoundedCall,
                  size: 16,
                ),
                label: Text(
                  'Unirse a la llamada',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: CkColors.neutral0,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class ImageFullscreenViewer extends StatelessWidget {
  final String url;
  const ImageFullscreenViewer({required this.url});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CkColors.neutral1000,
      appBar: AppBar(
        backgroundColor: CkColors.neutral1000,
        iconTheme: const IconThemeData(color: CkColors.neutral0),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.download),
            onPressed: () async {
              try {
                final uri = Uri.parse(url);
                final segments = uri.pathSegments;
                final fname =
                    segments.isNotEmpty ? segments.last : 'imagen.jpg';
                final downloadUri = uri.replace(
                  queryParameters: {
                    ...uri.queryParameters,
                    'download': fname,
                  },
                );
                await launchUrl(downloadUri,
                    mode: LaunchMode.externalApplication,
                    webOnlyWindowName: '_blank');
              } catch (_) {}
            },
          ),
        ],
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 1,
          maxScale: 4,
          child: CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.contain,
            placeholder: (_, __) =>
                const CircularProgressIndicator(color: CkColors.neutral0),
            errorWidget: (_, __, ___) => const Icon(
              Icons.broken_image,
              color: CkColors.neutral0,
              size: 48,
            ),
          ),
        ),
      ),
    );
  }
}

