import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:connek_frontend/features/booking/models/booking_model.dart';
import 'package:connek_frontend/features/booking/providers/booking_provider.dart';
import 'package:connek_frontend/features/sell/providers/business_employees_provider.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/layout.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/confirm_dialog.dart';
import 'package:connek_frontend/features/settings/providers/profile_provider.dart';
import 'package:connek_frontend/features/chat/presentation/providers/chat_provider.dart';
import 'package:connek_frontend/features/social/providers/review_provider.dart';
import 'package:connek_frontend/features/sell/presentation/views/finances/business_invoice_sheet.dart';
import 'package:connek_frontend/features/buy/providers/wallet_provider.dart';
import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/features/auth/providers/accounts_provider.dart';
import 'package:connek_frontend/features/payments/widgets/payment_dialog.dart';
import 'package:connek_frontend/core/utils/display.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';
import 'package:connek_frontend/core/logger/app_logger.dart';

class BookingDetailsPage extends ConsumerStatefulWidget {
  final String bookingId;
  final bool isClientView;
  final bool inSheet;

  const BookingDetailsPage({
    super.key,
    required this.bookingId,
    required this.isClientView,
    this.inSheet = false,
  });

  @override
  ConsumerState<BookingDetailsPage> createState() => _BookingDetailsPageState();
}

class _BookingDetailsPageState extends ConsumerState<BookingDetailsPage> {
  bool _isPaying = false;
  // Guards against rapid double-taps on the Message button. Without this
  // a tap that takes >100ms to resolve fires another POST, racing with
  // itself and producing duplicate go_router page keys
  // (HeroControllerScope assertion).
  bool _isOpeningChat = false;

  /// Translation map — available to all methods. The `build()` method watches
  /// the provider for reactivity; helper/callback methods just read current value.
  Map<String, dynamic> get t => ref.read(translationProvider).valueOrNull ?? {};

  @override
  Widget build(BuildContext context) {
    final bookingAsync = ref.watch(bookingDetailsProvider(widget.bookingId));
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inShell = context.findAncestorWidgetOfExactType<AppLayout>() != null;
    final t = ref.watch(translationProvider).value ?? {};

    final bgColor = isDark ? CkBnk.bnk1 : CkColors.neutral100;

    final booking = bookingAsync.valueOrNull;

    Widget body;
    if (booking == null && bookingAsync.isLoading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (booking == null && bookingAsync.hasError) {
      body = Center(child: Text('Error: ${bookingAsync.error}'));
    } else if (booking == null) {
      body = Center(child: Text(t['booking_not_found'] ?? 'Booking not found'));
    } else {
      // Unified design for every status — the legacy pending-view is kept
      // available via _buildBusinessPendingView but no longer reachable.
      {
        body = SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 110),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Close button + Title + Cancel Row ─────────────────────────
              // Close (X) is always visible so the user can exit the page
              // even if the bottom bar is hidden (some statuses, scroll
              // edge cases, etc.).
              Padding(
                padding: EdgeInsets.only(
                  top: widget.inSheet
                      ? 12
                      : MediaQuery.of(context).padding.top + 20,
                  bottom: 24,
                ),
                child: Row(
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        // BookingDetailsPage is mounted on the root navigator
                        // (parentNavigatorKey: rootNavigatorKey in router.dart).
                        // Using Navigator.of(context).pop() pops from the
                        // wrong navigator stack and the user lands on a
                        // white screen — go through GoRouter instead so the
                        // pop unwinds correctly. If there's nothing to pop
                        // (deep-linked from a push notification), fall back
                        // to home.
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go('/');
                        }
                      },
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: isDark ? CkBnk.bnk1
                              : CkColors.neutral100,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          HugeIcons.strokeRoundedCancel01,
                          size: 18,
                          color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        t['booking_details_title'] ?? 'Booking details',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                        ),
                      ),
                    ),
                    if (booking.status != BookingStatus.cancelled &&
                        booking.status != BookingStatus.completed)
                      GestureDetector(
                        onTap: () => _cancelBooking(context, ref, booking),
                        child: Text(
                          t['cancel'] ?? 'Cancel',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: CkColors.error400,
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // Unified service + participant card. Service image / name /
              // status pill on top, then a thin divider, then the
              // participant row (avatar + name + 'View profile' pill).
              _buildServiceParticipantCard(context, ref, booking, isDark),
              const SizedBox(height: 16),

              // ── 'Ver estado del servicio' CTA ──────────────────────────
              // Always visible as long as the booking isn't fully closed.
              // Routes to /client/booking/tracking/:id (or business equiv.)
              // which lives on the root navigator (no shell chrome).
              if (booking.status != BookingStatus.cancelled &&
                  booking.status != BookingStatus.completed) ...[
                _buildTrackingCta(context, booking, isDark),
                const SizedBox(height: 10),
              ],

              // ── 'Solicitar factura' CTA ────────────────────────────────
              // Only shown to clients on bookings that aren't cancelled —
              // sends an invoice_request message to the business chat so
              // they can issue a formal factura back.
              if (widget.isClientView &&
                  booking.status != BookingStatus.cancelled) ...[
                _buildRequestInvoiceCta(context, ref, booking, isDark),
                const SizedBox(height: 16),
              ],

              // 4-Card Grid (Date, Duration, Price, Location)
              _buildModernGrid(ref, booking, isDark),
              const SizedBox(height: 20),

              // Price Breakdown
              _buildModernPriceBreakdown(booking, isDark),
            ],
          ),
        );
      }
    }

    if (widget.inSheet) {
      return Material(
        color: bgColor,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? CkColors.white24 : CkColors.black26,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Expanded(
              child: Stack(
                children: [
                  body,
                  if (booking != null)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: _BookingBottomBar(
                        booking: booking,
                        isClientView: widget.isClientView,
                        onMessage: () => _openChatFromBottomBar(booking),
                        onReschedule: () =>
                            _showRescheduleDialog(context, ref, booking),
                        onVerifyPayment: () =>
                            _showPaymentVerificationDialog(
                          context,
                          ref,
                          booking,
                        ),
                        onConfirm: () => _confirmBooking(context, ref, booking),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: bgColor,
      appBar: null,
      body: Stack(
        children: [
          body,
          if (booking != null && !inShell)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _BookingBottomBar(
                booking: booking,
                isClientView: widget.isClientView,
                onMessage: () => _openChatFromBottomBar(booking),
                onReschedule: () =>
                    _showRescheduleDialog(context, ref, booking),
                onVerifyPayment: () =>
                    _showPaymentVerificationDialog(context, ref, booking),
                onConfirm: () => _confirmBooking(context, ref, booking),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openChatFromBottomBar(BookingModel bk) async {
    if (_isOpeningChat) {
      debugPrint('[BookingDetails] Message: already opening chat, ignoring tap');
      return;
    }
    _isOpeningChat = true;

    final supabase = Supabase.instance.client;
    final myProfile = ref.read(profileProvider).value;
    if (myProfile == null) {
      debugPrint('[BookingDetails] Message: no profile loaded yet, abort');
      _isOpeningChat = false;
      return;
    }

    // Resolve the OTHER side from the booking participant. Each
    // BookingParticipant exposes `ownerClientId` and `businessId` for
    // exactly this flow — earlier this code parsed `peer.id` as an int and
    // passed it through createConversation, which routed it through the
    // wrong slot and produced auto-self-conversations (client1==client2).
    final BookingParticipant peer = widget.isClientView ? bk.agent : bk.client;
    final int? peerClientId =
        peer.ownerClientId ?? int.tryParse(peer.id);
    final int? peerBusinessId = peer.businessId;
    if (peerClientId == null) {
      debugPrint(
        '[BookingDetails] Message: cannot resolve peer client_id '
        '(peer.id=${peer.id} ownerClientId=${peer.ownerClientId} '
        'businessId=$peerBusinessId) — abort',
      );
      _isOpeningChat = false;
      return;
    }

    // Resolve MY side. In client view I'm a plain client (no biz on my
    // side). In business view I'm acting as the business owner — pull
    // my biz id from the business provider so the conversation gets
    // tagged with the right business1.
    final int myClientId = myProfile.id;
    int? myBusinessId;
    if (!widget.isClientView) {
      final bizAsync = ref.read(businessProvider);
      myBusinessId =
          (bizAsync.value?.businessProfile?['id'] as num?)?.toInt();
    }

    int? convId;
    try {
      convId = await ref.read(chatProvider.notifier).getOrCreateConversation(
            client1: myClientId,
            client2: peerClientId,
            business1: myBusinessId,
            business2: peerBusinessId,
          );
    } catch (e) {
      debugPrint('[BookingDetails] getOrCreateConversation failed: $e');
    }
    if (convId == null || !mounted) {
      _isOpeningChat = false;
      return;
    }
    try {
      final existing = await supabase
          .from('messages')
          .select('id')
          .eq('conversation_id', convId)
          .eq('content_type', 'booking')
          .eq('content', bk.id)
          .limit(1);
      if (existing.isEmpty) {
        await ref
            .read(chatProvider.notifier)
            .sendMessage(convId, bk.id, contentType: 'booking');
      }
    } catch (_) {}
    if (!mounted) {
      _isOpeningChat = false;
      return;
    }
    // BookingDetailsPage lives on the root navigator (parentNavigatorKey:
    // rootNavigatorKey). The chat page lives inside the shell's nested
    // navigator. Pushing a shell route onto the root stack worked on first
    // mount but rendered a white screen on iOS when the shell hadn't been
    // activated yet, and also threw a HeroControllerScope assertion when
    // booking-details was still mounted (duplicate root NavigatorKey).
    // context.go(...) replaces the top-level location, so the shell
    // rebuilds its body around the chat with neither bug.
    context.go('/chats/$convId');
    // No reset of _isOpeningChat here — the page is being torn down.
  }

  // ── Wizard-style stepper (business pending) — estilo create business ─────

  // Legacy "Nueva Reserva / Pendiente" view (with Reagendar/Recordar/Confirmar
  // Booking, etc.). Replaced by the unified design; kept for reference and
  // possible reactivation.
  // ignore: unused_element
  Widget _buildBusinessPendingView(
    BuildContext context,
    WidgetRef ref,
    BookingModel bk,
    bool isDark,
  ) {
    const purple = CkColors.primary500;
    const bg = CkColors.neutral900;
    const cardBg = CkColors.neutral900;
    const border = CkColors.neutral900;

    final client = bk.client;
    final phone = client.phone ?? '';
    final hasPhone = phone.isNotEmpty;
    final amountCents = bk.quote?.amountCents ?? bk.amountCents;
    final isFree = amountCents <= 0;
    final priceLabel = isFree
        ? 'Gratis'
        : (bk.quote?.formattedPrice ?? '\$${bk.price.toStringAsFixed(2)}');
    String? clientNote;
    if (bk.customFormAnswers != null) {
      final ans = bk.customFormAnswers!;
      clientNote =
          (ans['notes'] ??
                  ans['note'] ??
                  ans['client_note'] ??
                  ans['mensaje'] ??
                  ans['message'] ??
                  ans['comments'])
              ?.toString();
    }
    // ── Single-screen layout: no wizard, no PageController, no step bar.
    // The 2-step flow proved noisy (extra taps just to see the price);
    // everything fits in one scrollable view now.

    // ── Reusable info row ───────────────────────────────────────────────────
    Widget infoRow({
      required IconData icon,
      required String label,
      required String value,
      VoidCallback? onTap,
    }) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: CkColors.neutral1000,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: border),
                ),
                child: Icon(icon, size: 17, color: CkColors.neutral400),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                        color: CkColors.neutral600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: CkColors.neutral0,
                      ),
                    ),
                  ],
                ),
              ),
              if (onTap != null)
                Icon(
                  HugeIcons.strokeRoundedArrowRight01,
                  size: 14,
                  color: CkColors.neutral700,
                ),
            ],
          ),
        ),
      );
    }

    // ── Action chip ────────────────────────────────────────────────────────
    Widget actionChip({
      required IconData icon,
      required String label,
      required Color color,
      VoidCallback? onTap,
    }) {
      final enabled = onTap != null;
      return Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Opacity(
            opacity: enabled ? 1.0 : 0.35,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 16),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: color.withValues(alpha: 0.25)),
              ),
              child: Column(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, size: 20, color: color),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    label,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: CkColors.neutral0,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return StatefulBuilder(
      builder: (context, _) {
        // ── Bottom navigation bar (single primary action + cancel) ─────────
        Widget bottomBar() {
          final safeBottom = MediaQuery.of(context).padding.bottom;
          return Container(
            padding: EdgeInsets.fromLTRB(20, 14, 20, 14 + safeBottom),
            decoration: const BoxDecoration(
              color: CkBnk.bnk1,
              border: Border(top: BorderSide(color: CkColors.neutral900)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: () => _confirmBooking(context, ref, bk),
                  child: Container(
                    height: 50,
                    decoration: BoxDecoration(
                      color: CkColors.success600,
                      borderRadius: BorderRadius.circular(50),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(
                            0xFF16A34A,
                          ).withValues(alpha: 0.35),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.check_circle_outline,
                          color: CkColors.neutral0,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Confirmar Booking',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: CkColors.neutral0,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                GestureDetector(
                  onTap: () => _cancelBooking(context, ref, bk),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Cancelar / Rechazar',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Colors.redAccent,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        // ── Single combined view: cliente + servicio + acciones ─────────────
        Widget body() => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            children: [
              // Avatar hero — real client photo when available, initial as fallback.
              Center(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: purple.withValues(alpha: 0.5),
                          width: 2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: purple.withValues(alpha: 0.3),
                            blurRadius: 24,
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: client.image.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: client.image,
                                fit: BoxFit.cover,
                                placeholder: (_, __) => Container(
                                  color: CkBnk.bnk1,
                                ),
                                errorWidget: (_, __, ___) => Container(
                                  color: CkBnk.bnk1,
                                  child: Center(
                                    child: Text(
                                      client.name.isNotEmpty
                                          ? client.name[0].toUpperCase()
                                          : '?',
                                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                        fontSize: 36,
                                        fontWeight: FontWeight.w700,
                                        color: CkColors.neutral0,
                                      ),
                                    ),
                                  ),
                                ),
                              )
                            : Container(
                                color: CkBnk.bnk1,
                                child: Center(
                                  child: Text(
                                    client.name.isNotEmpty
                                        ? client.name[0].toUpperCase()
                                        : '?',
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: 36,
                                      fontWeight: FontWeight.w700,
                                      color: CkColors.neutral0,
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ),
                    Positioned(
                      bottom: 2,
                      right: 2,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: purple,
                          shape: BoxShape.circle,
                          border: Border.all(color: bg, width: 2),
                        ),
                        child: const Icon(
                          Icons.check,
                          size: 13,
                          color: CkColors.neutral0,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                client.name.isNotEmpty ? client.name : 'Cliente',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: CkColors.neutral0,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: purple.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: purple.withValues(alpha: 0.3)),
                ),
                child: Text(
                  'Nuevo cliente',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: purple,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              if (hasPhone) ...[
                infoRow(
                  icon: HugeIcons.strokeRoundedCall,
                  label: 'TELÉFONO',
                  value: phone,
                  onTap: () => launchUrl(
                    Uri.parse('tel:$phone'),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              // Status badge card
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: border),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: CkColors.neutral1000,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: border),
                      ),
                      child: Icon(
                        HugeIcons.strokeRoundedClock01,
                        size: 17,
                        color: CkColors.neutral400,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ESTADO',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                            color: CkColors.neutral600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Pendiente de confirmación',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: CkColors.neutral0,
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        color: CkColors.warning500,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              // ── Sección Servicio ─────────────────────────────────────────
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Servicio',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.5,
                    color: CkColors.neutral600,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // Service image / hero
              Container(
                height: 120,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: border),
                  gradient: const LinearGradient(
                    colors: [CkColors.neutral900, CkColors.neutral800],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (bk.serviceImage.isNotEmpty)
                      CachedNetworkImage(
                        imageUrl: bk.serviceImage,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => const SizedBox(),
                      ),
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.transparent,
                            CkColors.neutral1000.withValues(alpha: 0.7),
                          ],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                      ),
                    ),
                    Positioned(
                      left: 16,
                      bottom: 14,
                      right: 16,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            bk.serviceName.isNotEmpty
                                ? bk.serviceName
                                : bk.title,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: CkColors.neutral0,
                            ),
                          ),
                          Text(
                            bk.id,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 11,
                              color: CkColors.white54,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              // Info cards
              infoRow(
                icon: HugeIcons.strokeRoundedCalendar01,
                label: 'FECHA',
                value: DateFormat("d 'de' MMMM, y", 'es').format(bk.date),
              ),
              const SizedBox(height: 8),
              infoRow(
                icon: HugeIcons.strokeRoundedTime01,
                label: 'HORA',
                value: bk.durationMinutes > 0
                    ? '${DateFormat('HH:mm').format(bk.date)} · ${formatDisplayDuration(bk.durationMinutes)}'
                    : DateFormat('HH:mm').format(bk.date),
              ),
              if (bk.quote?.description != null &&
                  bk.quote!.description!.isNotEmpty) ...[
                const SizedBox(height: 8),
                infoRow(
                  icon: HugeIcons.strokeRoundedNote,
                  label: 'DESCRIPCIÓN',
                  value: bk.quote!.description!,
                ),
              ],
              if (clientNote != null && clientNote.isNotEmpty) ...[
                const SizedBox(height: 8),
                infoRow(
                  icon: HugeIcons.strokeRoundedNote02,
                  label: 'NOTA DEL CLIENTE',
                  value: clientNote,
                ),
              ],
              const SizedBox(height: 12),
              // Total card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isFree
                      ? CkColors.neutral900
                      : CkColors.neutral900,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isFree
                        ? CkColors.success600.withValues(alpha: 0.3)
                        : purple.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: isFree
                            ? CkColors.success600.withValues(alpha: 0.15)
                            : purple.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        HugeIcons.strokeRoundedShoppingBag01,
                        size: 17,
                        color: isFree ? CkColors.success500 : purple,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'TOTAL',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                            color: CkColors.neutral600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Monto acordado',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 12,
                            color: CkColors.neutral500,
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Text(
                      priceLabel,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: isFree ? CkColors.success500 : CkColors.neutral0,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              // ── Acciones ────────────────────────────────────────────────────
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Contactar',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.5,
                    color: CkColors.neutral600,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  actionChip(
                    icon: HugeIcons.strokeRoundedMessage01,
                    label: 'Chat',
                    color: purple,
                    onTap: () async {
                      final profile = ref.read(profileProvider).value;
                      if (profile == null) return;
                      final bizAsync = ref.read(businessProvider);
                      final bizId =
                          (bizAsync.value?.businessProfile?['id'] as num?)
                              ?.toInt() ??
                          profile.id;
                      final clientId =
                          int.tryParse(bk.client.id) ??
                          bk.client.ownerClientId ??
                          0;
                      if (clientId == 0) return;
                      final convId = await ref
                          .read(chatProvider.notifier)
                          .createConversation(
                            clientId: clientId,
                            businessId: bizId,
                          );
                      if (convId != null && context.mounted) {
                        // Same reason as _openChatFromBottomBar — use go(),
                        // not push(), to cross from the root-navigator stack
                        // into the shell route without leaving a white screen.
                        context.go('/chats/$convId');
                      }
                    },
                  ),
                  const SizedBox(width: 10),
                  actionChip(
                    icon: HugeIcons.strokeRoundedCall,
                    label: 'Llamar',
                    color: CkColors.success500,
                    onTap: hasPhone
                        ? () => launchUrl(
                            Uri.parse('tel:$phone'),
                            mode: LaunchMode.externalApplication,
                          )
                        : null,
                  ),
                  const SizedBox(width: 10),
                  actionChip(
                    icon: HugeIcons.strokeRoundedWhatsapp,
                    label: 'WhatsApp',
                    color: CkColors.success500,
                    onTap: hasPhone
                        ? () => launchUrl(
                            Uri.parse(
                              'https://wa.me/${phone.replaceAll(RegExp(r'[^0-9]'), '')}',
                            ),
                            mode: LaunchMode.externalApplication,
                          )
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Gestionar',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.5,
                    color: CkColors.neutral600,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  actionChip(
                    icon: HugeIcons.strokeRoundedCalendar01,
                    label: 'Reagendar',
                    color: CkColors.secondary500,
                    onTap: () => _showRescheduleDialog(context, ref, bk),
                  ),
                  const SizedBox(width: 10),
                  actionChip(
                    icon: HugeIcons.strokeRoundedNotification01,
                    label: 'Recordar',
                    color: CkColors.warning500,
                    onTap: () => _sendReminder(context, ref, bk),
                  ),
                ],
              ),
            ],
          ),
        );

        return ColoredBox(
          color: bg,
          child: Column(
            children: [
              // ── Top bar ────────────────────────────────────────────────────
              SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go('/');
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: border),
                          ),
                          child: const Icon(
                            Icons.chevron_left,
                            color: CkColors.neutral0,
                            size: 20,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Nueva Reserva',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.2,
                                color: CkColors.neutral600,
                              ),
                            ),
                            Text(
                              bk.id,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: CkColors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFFF59E0B,
                          ).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: const Color(
                              0xFFF59E0B,
                            ).withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.circle,
                              size: 6,
                              color: CkColors.warning500,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'PENDIENTE',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1,
                                color: CkColors.warning500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(child: body()),
              bottomBar(),
            ],
          ),
        );
      },
    );
  }

  // Legacy header card — kept for potential reuse, replaced by _buildModernHeader.
  // ignore: unused_element
  Widget _buildHeaderCard(BuildContext context, BookingModel bk, bool isDark) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.07)
                : CkColors.neutral1000.withValues(alpha: 0.05),
          ),
        ),
        child: Column(
          children: [
            // ── Hero image with gradient overlay ──────────────────────────
            Stack(
              children: [
                CachedNetworkImage(
                  imageUrl: bk.serviceImage,
                  height: 170,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorWidget: (context, url, error) => Container(
                    height: 170,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [CkColors.primary500, CkColors.primary700],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: const Icon(
                      HugeIcons.strokeRoundedCalendar01,
                      size: 48,
                      color: CkColors.white24,
                    ),
                  ),
                ),
                // Bottom gradient scrim
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.35, 1.0],
                        colors: [
                          Colors.transparent,
                          CkColors.neutral1000.withOpacity(0.62),
                        ],
                      ),
                    ),
                  ),
                ),
                // Status pill — bottom left
                if (bk.status != BookingStatus.paid)
                  Positioned(
                    bottom: 14,
                    left: 16,
                    child: _buildStatusPill(bk.status),
                  ),
                // Booking ID — top right
                Positioned(
                  top: 12,
                  right: 14,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: CkColors.neutral1000.withOpacity(0.42),
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(color: CkColors.neutral0.withOpacity(0.18)),
                    ),
                    child: Text(
                      bk.id,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.neutral0.withOpacity(0.80),
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),

            // ── Info below image ───────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    bk.title,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: isDark ? CkColors.neutral0 : CkColors.black87,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _infoChip(
                        icon: HugeIcons.strokeRoundedCalendar01,
                        text: formatDisplayDate(
                          bk.date,
                          locale: ref.watch(localeProvider),
                        ),
                        isDark: isDark,
                      ),
                      _infoChip(
                        icon: HugeIcons.strokeRoundedTime01,
                        text: bk.durationMinutes > 0
                            ? '${DateFormat('HH:mm').format(bk.date)} · ${formatDisplayDuration(bk.durationMinutes)}'
                            : DateFormat('HH:mm').format(bk.date),
                        isDark: isDark,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        t['price'] ?? 'Price',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 12,
                          color: isDark ? CkColors.white38 : CkColors.black38,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      // ── Logical Price Display ───────────────────────────
                      if (bk.quote != null) ...[
                        if (bk.quote!.amountCents > 0)
                          Text(
                            bk.quote!.formattedPrice,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: CkColors.success600,
                              letterSpacing: -0.8,
                            ),
                          )
                        else
                          _buildPricePill(t['free'] ?? 'Free', isDark),
                      ] else ...[
                        // Force display of price from model (which has correction fallback)
                        if (bk.price > 0)
                          Text(
                            '\$${bk.price.toStringAsFixed(2)}',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: isDark ? CkColors.neutral0 : CkColors.black87,
                              letterSpacing: -0.8,
                            ),
                          )
                        else
                          _buildPricePill(t['free'] ?? 'Free', isDark),
                      ],
                      // ─────────────────────────────────────────────────────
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

  Widget _infoChip({
    required IconData icon,
    required String text,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.07)
            : CkColors.neutral1000.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.08)
              : CkColors.neutral1000.withValues(alpha: 0.05),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: CkColors.primary500),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: isDark ? CkColors.white60 : CkColors.black54,
            ),
          ),
        ],
      ),
    );
  }

  // Kept for backward compat — callers outside header still use it.
  // ignore: unused_element
  Widget _buildInfoItem(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 18, color: CkColors.primary500),
        const SizedBox(width: 8),
        Text(text, style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600)),
      ],
    );
  }

  Widget _buildStatusPill(BookingStatus status) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: status.color.withOpacity(0.18),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: status.color.withOpacity(0.35), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: status.color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            status.label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              color: status.color,
              fontWeight: FontWeight.w600,
              fontSize: 12,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPricePill(String label, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: CkColors.success600.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: CkColors.success600.withValues(alpha: 0.28),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: CkColors.success600,
          letterSpacing: -0.5,
        ),
      ),
    );
  }

  // Legacy participants card — replaced by _buildModernParticipantCard.
  // ignore: unused_element
  Widget _buildParticipantsCard(
    BuildContext context,
    WidgetRef ref,
    BookingModel bk,
    bool isDark,
  ) {
    // ── Business-as-provider card (client view) ──────────────────────────────
    if (widget.isClientView) {
      final businessId = int.tryParse(bk.agent.id) ?? 0;
      final bizAsync = ref.watch(businessPublicProfileProvider(businessId));

      return bizAsync.when(
        loading: () => _buildParticipantShell(
          isDark: isDark,
          child: const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
        error: (_, _) => _buildParticipantFallback(context, bk, isDark),
        data: (biz) {
          if (biz == null)
            return _buildParticipantFallback(context, bk, isDark);

          final name = biz['name'] as String? ?? bk.agent.name;
          final category =
              ((biz['business_cat'] as Map?)?['category'] as String?) ??
              biz['category'] as String? ??
              '';

          final profileImg = biz['profile_image'] as String?;
          final bizId = (biz['id'] as num?)?.toInt() ?? businessId;
          final imgUrl =
              (profileImg != null && profileImg.isNotEmpty && bizId != 0)
              ? 'https://bzndcfewyihbytjpitil.supabase.co/storage/v1/object/public/business/$bizId/$profileImg'
              : bk.agent.image;

          final addresses = biz['addresses'] as Map?;
          final isOnline = addresses == null;
          String addressText = '';
          if (!isOnline) {
            final parts = [
              addresses['line_1'],
              addresses['city'],
              addresses['state'],
            ].whereType<String>().where((s) => s.trim().isNotEmpty).toList();
            addressText = parts.join(', ');
          }

          final phone = biz['phone']?.toString();

          return _buildParticipantShell(
            isDark: isDark,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Top row: avatar + name/category + arrow ─────────────────
                Row(
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      padding: const EdgeInsets.all(2),
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [CkColors.primary500, CkColors.primary700],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: CircleAvatar(
                        radius: 25,
                        backgroundImage: imgUrl.isNotEmpty
                            ? CachedNetworkImageProvider(imgUrl)
                            : null,
                        backgroundColor: CkColors.primary500,
                        child: imgUrl.isEmpty
                            ? Text(
                                name.isNotEmpty ? name[0].toUpperCase() : '?',
                                style: const TextStyle(
                                  color: CkColors.neutral0,
                                  fontWeight: FontWeight.w600,
                                ),
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t['booking_service_provider'] ?? 'Service Provider',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 11,
                              color: isDark ? CkColors.white38 : CkColors.black38,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 0.3,
                            ),
                          ),
                          Text(
                            name,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: isDark ? CkColors.neutral0 : CkColors.black87,
                            ),
                          ),
                          if (category.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              category,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 12,
                                color: CkColors.primary500,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: isDark
                            ? CkColors.neutral0.withValues(alpha: 0.06)
                            : CkColors.neutral1000.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        onPressed: () =>
                            context.push('/public/business/${bk.agent.id}'),
                        icon: Icon(
                          HugeIcons.strokeRoundedArrowRight01,
                          size: 14,
                          color: isDark ? CkColors.white54 : CkColors.black45,
                        ),
                      ),
                    ),
                  ],
                ),

                // ── Divider ─────────────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Divider(
                    height: 1,
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.07)
                        : CkColors.neutral1000.withValues(alpha: 0.05),
                  ),
                ),

                // ── Address / Online row ─────────────────────────────────────
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: isOnline
                            ? CkColors.primary500.withValues(alpha: 0.10)
                            : CkColors.error500.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(
                        isOnline
                            ? HugeIcons.strokeRoundedVideo01
                            : HugeIcons.strokeRoundedLocation01,
                        size: 16,
                        color: isOnline ? CkColors.primary500 : CkColors.error500,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: isOnline
                          ? Text(
                              t['online'] ?? 'Online',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: CkColors.primary500,
                              ),
                            )
                          : Text(
                              addressText.isNotEmpty
                                  ? addressText
                                  : (t['address_not_available'] ??
                                        'Address not available'),
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 13,
                                color: isDark ? CkColors.white70 : CkColors.black87,
                              ),
                            ),
                    ),
                  ],
                ),

                // ── Phone row (if available) ─────────────────────────────────
                if (phone != null && phone.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFF22C55E,
                          ).withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: const Icon(
                          HugeIcons.strokeRoundedCall,
                          size: 16,
                          color: CkColors.success500,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        phone,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 13,
                          color: isDark ? CkColors.white70 : CkColors.black87,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          );
        },
      );
    }

    // ── Client card (business view) — unchanged ──────────────────────────────
    final target = bk.client;
    return _buildParticipantShell(
      isDark: isDark,
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            padding: const EdgeInsets.all(2),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [CkColors.primary500, CkColors.primary700],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: CircleAvatar(
              radius: 25,
              backgroundImage: target.image.isNotEmpty
                  ? CachedNetworkImageProvider(target.image)
                  : null,
              backgroundColor: CkColors.primary500,
              child: target.image.isEmpty
                  ? Text(
                      target.name.isNotEmpty
                          ? target.name[0].toUpperCase()
                          : '?',
                      style: const TextStyle(
                        color: CkColors.neutral0,
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  : null,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t['client'] ?? 'Client',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 11,
                    color: isDark ? CkColors.white38 : CkColors.black38,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.3,
                  ),
                ),
                Text(
                  target.name,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: isDark ? CkColors.neutral0 : CkColors.black87,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  target.role,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    color: CkColors.primary500,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Shared container shell for the participants card.
  Widget _buildParticipantShell({required bool isDark, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withOpacity(0.07)
              : CkColors.neutral1000.withOpacity(0.05),
        ),
      ),
      child: child,
    );
  }

  /// Fallback to original simple row when the API call fails or returns null.
  Widget _buildParticipantFallback(
    BuildContext context,
    BookingModel bk,
    bool isDark,
  ) {
    final target = bk.agent;
    return _buildParticipantShell(
      isDark: isDark,
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            padding: const EdgeInsets.all(2),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [CkColors.primary500, CkColors.primary700],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: CircleAvatar(
              radius: 25,
              backgroundImage: target.image.isNotEmpty
                  ? CachedNetworkImageProvider(target.image)
                  : null,
              backgroundColor: CkColors.primary500,
              child: target.image.isEmpty
                  ? Text(
                      target.name.isNotEmpty
                          ? target.name[0].toUpperCase()
                          : '?',
                      style: const TextStyle(
                        color: CkColors.neutral0,
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  : null,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t['booking_service_provider'] ?? 'Service Provider',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 11,
                    color: isDark ? CkColors.white38 : CkColors.black38,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.3,
                  ),
                ),
                Text(
                  target.name,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: isDark ? CkColors.neutral0 : CkColors.black87,
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: isDark
                  ? CkColors.neutral0.withOpacity(0.06)
                  : CkColors.neutral1000.withOpacity(0.04),
              borderRadius: BorderRadius.circular(10),
            ),
            child: IconButton(
              padding: EdgeInsets.zero,
              onPressed: () => context.push('/public/business/${target.id}'),
              icon: Icon(
                HugeIcons.strokeRoundedArrowRight01,
                size: 14,
                color: isDark ? CkColors.white54 : CkColors.black45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Legacy payment info card — replaced by _buildPaymentBadge in current UI.
  // ignore: unused_element
  Widget _buildPaymentInfo(
    BuildContext context,
    WidgetRef ref,
    BookingModel bk,
    bool isDark,
  ) {
    final serviceTotal = bk.price;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withOpacity(0.07)
              : CkColors.neutral1000.withOpacity(0.05),
        ),
      ),
      child: Column(
        children: [
          _paymentRow(
            label: t['service'] ?? 'Service',
            value: serviceTotal == 0
                ? (t['free'] ?? 'Free')
                : '\$${serviceTotal.toStringAsFixed(2)}',
            isDark: isDark,
          ),
          const SizedBox(height: 14),
          Divider(
            height: 1,
            color: isDark
                ? CkColors.neutral0.withOpacity(0.08)
                : CkColors.neutral1000.withOpacity(0.06),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                t['total'] ?? 'Total',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isDark ? CkColors.white60 : CkColors.black54,
                ),
              ),
              Builder(
                builder: (_) {
                  if (serviceTotal == 0) {
                    return Text(
                      t['free'] ?? 'Free',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        color: CkColors.success600,
                        letterSpacing: -0.8,
                      ),
                    );
                  }
                  return ShaderMask(
                    shaderCallback: (bounds) => const LinearGradient(
                      colors: [CkColors.primary500, CkColors.primary700],
                    ).createShader(bounds),
                    child: Text(
                      '\$${serviceTotal.toStringAsFixed(2)}',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        color: CkColors.neutral0,
                        letterSpacing: -0.8,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _paymentRow({
    required String label,
    required String value,
    required bool isDark,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 13,
            color: isDark ? CkColors.white54 : CkColors.black45,
          ),
        ),
        Text(
          value,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: isDark ? CkColors.white70 : CkColors.black87,
          ),
        ),
      ],
    );
  }

  // Emit invoice sheet — currently not surfaced in the UI but kept for the
  // business flow when reactivating the post-completion invoice action.
  // ignore: unused_element
  void _showEmitInvoiceSheet(
    BuildContext context,
    WidgetRef ref,
    BookingModel booking,
    bool isDark,
  ) {
    final numericId = int.tryParse(
      booking.id.replaceAll(RegExp(r'[^0-9]'), ''),
    );
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BusinessInvoiceSheet(
        prefilledBooking: {
          'booking_id': numericId,
          'service_name': booking.serviceName.isNotEmpty
              ? booking.serviceName
              : booking.title,
          'price_cents': (booking.price * 100).round(),
          'client_name': booking.client.name,
        },
      ),
    ).then((_) {
      ref.invalidate(bookingInvoiceProvider(booking.id));
      ref.invalidate(businessProvider);
    });
  }

  /// Compact 'Ver estado del servicio' tile shown right under the service
  /// header. Same minimal flat-card style as the Paid banner so it doesn't
  /// scream for attention — just a subtle map icon + label + chevron.
  Widget _buildTrackingCta(
    BuildContext context,
    BookingModel bk,
    bool isDark,
  ) {
    return GestureDetector(
      onTap: () {
        final route = widget.isClientView
            ? '/client/booking/tracking/${bk.id}'
            : '/business/tracking/${bk.id}';
        context.go(route);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.04)
              : CkColors.neutral1000.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.06)
                : CkColors.neutral1000.withValues(alpha: 0.06),
          ),
        ),
        child: Row(
          children: [
            Icon(
              HugeIcons.strokeRoundedMaps,
              size: 20,
              color: isDark ? CkColors.white70 : CkColors.black54,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                t['view_service_status'] ?? 'Ver estado del servicio',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: isDark ? CkColors.neutral0 : CkColors.black87,
                ),
              ),
            ),
            Icon(
              HugeIcons.strokeRoundedArrowRight01,
              size: 18,
              color: isDark ? CkColors.white54 : CkColors.black45,
            ),
          ],
        ),
      ),
    );
  }

  /// 'Solicitar factura' tile — sends an invoice_request message to the
  /// business chat. Same minimal style as the tracking CTA + paid banner.
  Widget _buildRequestInvoiceCta(
    BuildContext context,
    WidgetRef ref,
    BookingModel bk,
    bool isDark,
  ) {
    return GestureDetector(
      onTap: () => _requestInvoice(context, ref, bk),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.04)
              : CkColors.neutral1000.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.06)
                : CkColors.neutral1000.withValues(alpha: 0.06),
          ),
        ),
        child: Row(
          children: [
            Icon(
              HugeIcons.strokeRoundedInvoice01,
              size: 20,
              color: isDark ? CkColors.white70 : CkColors.black54,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                t['request_invoice'] ?? 'Solicitar factura',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: isDark ? CkColors.neutral0 : CkColors.black87,
                ),
              ),
            ),
            Icon(
              HugeIcons.strokeRoundedArrowRight01,
              size: 18,
              color: isDark ? CkColors.white54 : CkColors.black45,
            ),
          ],
        ),
      ),
    );
  }

  /// Sends an invoice_request chat message to the business. Resolves (or
  /// creates) the 1:1 conversation between this client and the business
  /// first; then attaches the booking_id so the business can issue a
  /// proper factura tied to this specific booking.
  Future<void> _requestInvoice(
    BuildContext context,
    WidgetRef ref,
    BookingModel bk,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Confirmation dialog so the client knows what happens. Quick, single
    // tap to send.
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: CkColors.info500.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  HugeIcons.strokeRoundedInvoice01,
                  color: CkColors.info500,
                  size: 22,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                t['request_invoice_title'] ?? 'Solicitar factura',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                (t['request_invoice_body'] ??
                        'Vamos a enviar una solicitud a {business} para que '
                            'emita la factura de este servicio. Recibirás la '
                            'factura en el chat cuando esté lista.')
                    .replaceAll('{business}', bk.agent.name),
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 13.5,
                  height: 1.5,
                  color: isDark ? CkColors.white70 : CkColors.black87,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text(
                      t['cancel'] ?? 'Cancelar',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontWeight: FontWeight.w600,
                        color: isDark ? CkColors.white70 : CkColors.black54,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: CkColors.info500,
                      foregroundColor: CkColors.neutral0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    child: Text(
                      t['send_request'] ?? 'Enviar solicitud',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (confirmed != true) return;

    // ── Send the chat message ─────────────────────────────────────────
    try {
      final myProfile = ref.read(profileProvider).value;
      if (myProfile == null) {
        messenger.showSnackBar(
          SnackBar(content: Text(
            t['must_login'] ?? 'Debes iniciar sesión.',
          )),
        );
        return;
      }
      final businessId =
          bk.agent.businessId ?? int.tryParse(bk.agent.id) ?? 0;
      if (businessId <= 0) {
        messenger.showSnackBar(
          SnackBar(content: Text(
            t['business_not_resolved'] ?? 'Negocio no disponible.',
          )),
        );
        return;
      }

      final convId = await ref
          .read(chatProvider.notifier)
          .createConversation(clientId: myProfile.id, businessId: businessId);
      if (convId == null) {
        messenger.showSnackBar(
          SnackBar(content: Text(
            t['chat_create_failed'] ?? 'No se pudo iniciar el chat.',
          )),
        );
        return;
      }

      final payload = jsonEncode({
        'type': 'invoice_request_from_client',
        'requested_at': DateTime.now().toIso8601String(),
        'booking_id': bk.id,
        'service_name': bk.serviceName,
        'amount_cents': bk.amountCents,
        'note': 'El cliente solicita una factura para este servicio.',
      });

      await ref.read(chatProvider.notifier).sendMessage(
            convId,
            payload,
            contentType: 'invoice_request',
          );

      messenger.showSnackBar(
        SnackBar(
          content: Text(
            t['invoice_request_sent'] ??
                'Solicitud enviada al profesional.',
          ),
          duration: const Duration(seconds: 3),
        ),
      );
    } catch (e) {
      debugPrint('request invoice error: $e');
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            (t['request_invoice_error'] ??
                    'No se pudo enviar la solicitud') +
                ': $e',
          ),
        ),
      );
    }
  }

  // Status-driven actions (Pay, Live Tracking, Confirm Complete, Reschedule,
  // Cancel) — kept available; UI removed per mockup, can be reactivated.
  // ignore: unused_element
  Widget _buildActions(BuildContext context, WidgetRef ref, BookingModel bk) {
    if (!widget.isClientView) {
      return _buildBusinessActions(context, ref, bk);
    }

    return Column(
      children: [
        if (bk.paymentStatus == 'pending' &&
            bk.status != BookingStatus.completed &&
            bk.amountCents > 0) ...[
          _gradientButton(
            label: _isPaying
                ? (t['processing'] ?? 'Processing...')
                : (t['pay_booking'] ?? 'Pay'),
            icon: _isPaying ? null : HugeIcons.strokeRoundedCreditCard,
            onTap: _isPaying ? () {} : () => _handlePayment(context, ref, bk),
            colors: _isPaying
                ? [CkColors.neutral500, CkColors.neutral600]
                : const [CkColors.primary500, CkColors.primary600],
          ),
          const SizedBox(height: 12),
        ],
        // Live tracking — visible for any booking that isn't cancelled
        // or completed yet, so the user can always check status from
        // here (per request: 'haya un botoncito para ver el estado de
        // mi servicio').
        if (bk.status != BookingStatus.cancelled &&
            bk.status != BookingStatus.completed) ...[
          _gradientButton(
            label: t['view_service_status'] ?? 'Ver estado del servicio',
            icon: HugeIcons.strokeRoundedMaps,
            onTap: () {
              final route = widget.isClientView
                  ? '/client/booking/tracking/${bk.id}'
                  : '/business/tracking/${bk.id}';
              // go() rather than push() — the tracking route now lives
              // on the root navigator (router.dart change), and we want
              // the destination to mount fresh, not stack on top.
              context.go(route);
            },
            colors: const [CkColors.success600, CkColors.success500],
          ),
          const SizedBox(height: 12),
        ],
        if (bk.status == BookingStatus.inProgress) ...[
          _gradientButton(
            label: t['confirm_booking_complete'] ?? 'Confirm Complete',
            icon: HugeIcons.strokeRoundedCheckmarkCircle01,
            onTap: () => _confirmBookingComplete(context, ref, bk),
            colors: const [CkColors.success600, CkColors.success500],
          ),
          const SizedBox(height: 12),
        ],
        _gradientButton(
          label: t['reschedule_booking'] ?? 'Reschedule Booking',
          icon: HugeIcons.strokeRoundedCalendar01,
          onTap: () => _showRescheduleDialog(context, ref, bk),
          colors: const [CkColors.primary500, CkColors.primary700],
        ),
        if (bk.date.isAfter(DateTime.now())) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: TextButton(
              onPressed: () => _cancelBooking(context, ref, bk),
              style: TextButton.styleFrom(
                foregroundColor: CkColors.error500,
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              child: Text(
                t['cancel_booking_btn'] ?? 'Cancel Booking',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _gradientButton({
    required String label,
    IconData? icon,
    required VoidCallback onTap,
    required List<Color> colors,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: colors),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: colors.first.withValues(alpha: 0.35),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: icon != null
            ? ElevatedButton.icon(
                onPressed: onTap,
                icon: Icon(icon, size: 18),
                label: Text(
                  label,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  foregroundColor: CkColors.neutral0,
                  shadowColor: Colors.transparent,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              )
            : ElevatedButton(
                onPressed: onTap,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  foregroundColor: CkColors.neutral0,
                  shadowColor: Colors.transparent,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(
                  label,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildBusinessActions(
    BuildContext context,
    WidgetRef ref,
    BookingModel bk,
  ) {
    return Column(
      children: [
        if (bk.status == BookingStatus.confirmed ||
            bk.status == BookingStatus.inProgress) ...[
          _gradientButton(
            label: t['monitor_service'] ?? 'Monitor Service',
            icon: HugeIcons.strokeRoundedHeartAdd,
            onTap: () => context.push('/business/tracking/${bk.id}'),
            colors: const [CkColors.primary500, CkColors.primary700],
          ),
          const SizedBox(height: 12),
        ],
        if (bk.status == BookingStatus.pending) ...[
          _gradientButton(
            label: t['accept_booking'] ?? 'Accept Booking',
            icon: HugeIcons.strokeRoundedCheckmarkCircle01,
            onTap: () => _confirmBooking(context, ref, bk),
            colors: const [CkColors.success600, CkColors.success500],
          ),
          const SizedBox(height: 12),
        ],
        if (bk.status == BookingStatus.confirmed) ...[
          _gradientButton(
            label: t['start_service'] ?? 'Start Service',
            icon: HugeIcons.strokeRoundedPlayCircle,
            onTap: () => _startService(context, ref, bk),
            colors: const [CkColors.success600, CkColors.success500],
          ),
          const SizedBox(height: 12),
        ],
        if (bk.status == BookingStatus.inProgress) ...[
          _gradientButton(
            label: t['complete_appointment'] ?? 'Complete Appointment',
            icon: HugeIcons.strokeRoundedTask01,
            onTap: () => _completeBooking(context, ref, bk),
            colors: const [CkColors.primary500, CkColors.primary700],
          ),
          const SizedBox(height: 12),
        ],
        SizedBox(
          width: double.infinity,
          height: 50,
          child: TextButton(
            onPressed: () => _cancelBooking(context, ref, bk),
            style: TextButton.styleFrom(
              foregroundColor: CkColors.error500,
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            child: Text(
              t['cancel_reject'] ?? 'Cancel / Reject',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
          ),
        ),
      ],
    );
  }

  void _showRescheduleDialog(
    BuildContext context,
    WidgetRef ref,
    BookingModel bk,
  ) async {
    final now = DateTime.now();
    final initialDate = bk.date.isBefore(now) ? now : bk.date;

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );

    if (pickedDate == null || !context.mounted) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(bk.date),
    );

    if (pickedTime == null || !context.mounted) return;

    // 1. Calculate new start and end times
    final startTime = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      pickedTime.hour,
      pickedTime.minute,
    );

    // Default to 1 hour or try to keep original duration
    Duration duration = const Duration(minutes: 60);
    if (bk.timeRange.contains('•')) {
      final parts = bk.timeRange.split('•');
      if (parts.length > 1) {
        final durStr = parts[1].replaceAll(RegExp(r'[^0-9]'), '').trim();
        final mins = int.tryParse(durStr);
        if (mins != null) {
          duration = Duration(minutes: mins);
        }
      }
    }
    final endTime = startTime.add(duration);

    final formattedNewDate = DateFormat('d de MMMM', 'es').format(startTime);
    final formattedNewTime = pickedTime.format(context);

    final t = ref.read(translationProvider).valueOrNull ?? {};

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t['confirm_reschedule'] ?? 'Confirm Reschedule'),
        content: Text(
          (t['new_appointment'] ?? 'New appointment: {date} at {time}')
              .replaceAll('{date}', formattedNewDate)
              .replaceAll('{time}', formattedNewTime),
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t['cancel'] ?? 'Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: CkColors.primary500,
              foregroundColor: CkColors.neutral0,
            ),
            child: Text(t['save_changes'] ?? 'Save Changes'),
          ),
        ],
      ),
    );

    if (confirm != true || !context.mounted) return;

    final role = widget.isClientView ? 'client' : 'business';
    final result = await ref
        .read(bookingUpdateProvider)
        .reschedule(
          id: bk.id,
          startTime: startTime,
          endTime: endTime,
          role: role,
        );

    if (!context.mounted) return;

    final success = result['success'] == true;
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t['booking_rescheduled'] ?? 'Appointment rescheduled successfully',
          ),
        ),
      );
    } else {
      final error =
          result['error'] ??
          (t['could_not_reschedule'] ?? 'Could not reschedule the appointment');
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Row(
            children: [
              const Icon(HugeIcons.strokeRoundedAlert01, color: CkColors.error500),
              const SizedBox(width: 8),
              Text(t['error'] ?? 'Error'),
            ],
          ),
          content: Text(error),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(t['understood'] ?? 'Understood'),
            ),
          ],
        ),
      );
    }
  }

  // ── Payment verification ────────────────────────────────────────────────
  // Reemplaza el viejo botón "Compartir" en la barra inferior. Muestra el
  // estado de pago actual y permite:
  //   - Si soy cliente y el booking está pendiente con monto > 0: ir al
  //     flujo de pago directamente.
  //   - Si soy negocio: ver el estado y, si está pendiente, marcarlo como
  //     pagado manualmente (cobro en efectivo/transferencia).
  Future<void> _showPaymentVerificationDialog(
    BuildContext context,
    WidgetRef ref,
    BookingModel bk,
  ) async {
    final t = ref.read(translationProvider).valueOrNull ?? {};
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final status = (bk.paymentStatus ?? 'pending').toLowerCase();
    final isPaid = status == 'paid' ||
        status == 'charged' ||
        bk.status == BookingStatus.paid;
    final isFree = bk.amountCents <= 0;
    final amountLabel = bk.quote?.formattedPrice ??
        (isFree ? 'Gratis' : '\$${bk.price.toStringAsFixed(2)}');

    String headline;
    String description;
    Color accent;
    IconData icon;

    if (isFree) {
      headline = t['service_free'] ?? 'Servicio gratuito';
      description = t['service_free_desc'] ??
          'Este servicio no tiene costo asociado.';
      accent = CkColors.success500;
      icon = HugeIcons.strokeRoundedCheckmarkCircle01;
    } else if (isPaid) {
      headline = t['payment_received'] ?? 'Pago recibido';
      description = (t['payment_received_desc'] ??
              'Este servicio ya fue pagado por {amount}.')
          .replaceAll('{amount}', amountLabel);
      accent = CkColors.success500;
      icon = HugeIcons.strokeRoundedCheckmarkCircle01;
    } else {
      headline = t['payment_pending'] ?? 'Pago pendiente';
      description = (t['payment_pending_desc'] ??
              'Aún no se confirma el pago de {amount}.')
          .replaceAll('{amount}', amountLabel);
      accent = CkColors.warning500;
      icon = HugeIcons.strokeRoundedClock01;
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: accent, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                headline,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              description,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 14,
                height: 1.4,
                color: isDark ? CkColors.white70 : CkColors.black87,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              decoration: BoxDecoration(
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.04)
                    : CkColors.neutral1000.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Text(
                    t['amount'] ?? 'Monto',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 13,
                      color: isDark ? CkColors.white60 : CkColors.black54,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    amountLabel,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t['close'] ?? 'Cerrar'),
          ),
          if (isPaid && !isFree)
            ElevatedButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                await _downloadInvoice(context, ref, bk);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: CkColors.neutral0,
              ),
              icon: const Icon(
                HugeIcons.strokeRoundedDownload01,
                size: 16,
              ),
              label: Text(t['download_invoice'] ?? 'Descargar factura'),
            ),
          if (!isPaid && !isFree)
            ElevatedButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                if (widget.isClientView) {
                  await _handlePayment(context, ref, bk);
                } else {
                  await _markBookingAsPaid(context, ref, bk);
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: CkColors.neutral0,
              ),
              icon: Icon(
                widget.isClientView
                    ? HugeIcons.strokeRoundedCreditCard
                    : HugeIcons.strokeRoundedCheckmarkCircle01,
                size: 16,
              ),
              label: Text(
                widget.isClientView
                    ? (t['pay_now'] ?? 'Pagar ahora')
                    : (t['mark_as_paid'] ?? 'Marcar como pagado'),
              ),
            ),
        ],
      ),
    );
  }

  /// Opens / shares the invoice PDF for a paid booking. Looks up the
  /// booking's invoice via the backend, then routes to the existing PDF
  /// viewer page which already handles download + share.
  Future<void> _downloadInvoice(
    BuildContext context,
    WidgetRef ref,
    BookingModel bk,
  ) async {
    final t = ref.read(translationProvider).valueOrNull ?? {};
    final messenger = ScaffoldMessenger.of(context);
    final bookingIdInt = int.tryParse(bk.id);
    if (bookingIdInt == null) {
      messenger.showSnackBar(
        SnackBar(content: Text(t['invoice_error'] ?? 'No se pudo abrir la factura')),
      );
      return;
    }
    final supabase = Supabase.instance.client;

    // 1. Try booking_invoices (the canonical post-payment invoice for a
    //    booking — populated by the payments flow). If found, no PDF is
    //    server-rendered for it; we generate one inline below.
    try {
      final inv = await supabase
          .from('booking_invoices')
          .select(
            'id, invoice_number, total_amount_cents, currency, paid_at, '
            'service_amount_cents, materials_amount_cents',
          )
          .eq('booking_id', bookingIdInt)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
      if (inv != null) {
        if (!context.mounted) return;
        await _showInlineReceipt(context, bk, Map<String, dynamic>.from(inv));
        return;
      }
    } catch (e) {
      debugPrint('booking_invoices lookup failed: $e');
    }

    // 2. Fallback to a quote row linked via the booking's lead chain. The
    //    table is named `quote` (singular) in this database; the previous
    //    code used `quotes` (plural) which 404'd at PostgREST.
    int? quoteId;
    try {
      // Some bookings store quote_id directly.
      final bk1 = await supabase
          .from('bookings')
          .select('quote_id, lead_id')
          .eq('id', bookingIdInt)
          .maybeSingle();
      final bookRow = (bk1 as Map?) ?? const {};
      quoteId = (bookRow['quote_id'] as num?)?.toInt();
      if (quoteId == null) {
        // Resolve via the lead.
        final leadId = (bookRow['lead_id'] as num?)?.toInt();
        if (leadId != null) {
          final qr = await supabase
              .from('quote')
              .select('id')
              .eq('lead_id', leadId)
              .order('created_at', ascending: false)
              .limit(1)
              .maybeSingle();
          quoteId = ((qr as Map?)?['id'] as num?)?.toInt();
        }
      }
    } catch (e) {
      debugPrint('quote lookup failed: $e');
    }

    if (quoteId != null && context.mounted) {
      context.push('/client/invoices/pdf/$quoteId');
      return;
    }

    // 3. Last resort: build a receipt inline from the booking itself so
    //    the user always gets something printable.
    if (!context.mounted) return;
    await _showInlineReceipt(context, bk, null);
  }

  /// Opens a printable / shareable receipt built locally from the booking
  /// data — used when no real PDF exists yet on the backend. Uses the
  /// already-bundled `printing` package (same one payroll_page uses).
  Future<void> _showInlineReceipt(
    BuildContext context,
    BookingModel bk,
    Map<String, dynamic>? invoice,
  ) async {
    try {
      // Defer the heavy import so the booking-details page doesn't pay the
      // PDF cost on first build.
      // ignore: avoid_dynamic_calls
      final amountCents = (invoice?['total_amount_cents'] as num?)?.toInt()
          ?? bk.amountCents;
      final amountStr = '\$${(amountCents / 100).toStringAsFixed(2)}';
      final title = bk.serviceName.isNotEmpty ? bk.serviceName : bk.title;
      final dateStr = DateFormat('MMM d, yyyy · h:mm a').format(bk.date);
      final invoiceNumber =
          invoice?['invoice_number']?.toString() ?? 'BKG-${bk.id}';
      final paidAt = invoice?['paid_at']?.toString();

      final doc = pw.Document();
      doc.addPage(
        pw.Page(
          margin: const pw.EdgeInsets.all(36),
          build: (ctx) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('Recibo de pago',
                  style: pw.TextStyle(
                      fontSize: 22, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 4),
              pw.Text('Connek',
                  style: pw.TextStyle(
                      fontSize: 12, color: PdfColors.grey700)),
              pw.SizedBox(height: 24),
              pw.Container(
                padding: const pw.EdgeInsets.all(16),
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey100,
                  borderRadius: pw.BorderRadius.circular(8),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _pdfRow('Servicio', title),
                    _pdfRow('Fecha', dateStr),
                    _pdfRow('Profesional', bk.agent.name),
                    _pdfRow('Cliente', bk.client.name),
                    _pdfRow('Factura #', invoiceNumber),
                    if (paidAt != null) _pdfRow('Pagado el', paidAt),
                  ],
                ),
              ),
              pw.SizedBox(height: 24),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Total',
                      style: pw.TextStyle(
                          fontSize: 18, fontWeight: pw.FontWeight.bold)),
                  pw.Text(amountStr,
                      style: pw.TextStyle(
                          fontSize: 18,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.green700)),
                ],
              ),
              pw.Spacer(),
              pw.Text(
                'Generado por Connek · ${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now())}',
                style: pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
              ),
            ],
          ),
        ),
      );
      await Printing.layoutPdf(onLayout: (_) async => doc.save());
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo abrir la factura: $e')),
      );
    }
  }

  pw.Widget _pdfRow(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label,
              style: pw.TextStyle(fontSize: 11, color: PdfColors.grey700)),
          pw.Text(value,
              style: pw.TextStyle(
                  fontSize: 11, fontWeight: pw.FontWeight.bold)),
        ],
      ),
    );
  }

  Future<void> _markBookingAsPaid(
    BuildContext context,
    WidgetRef ref,
    BookingModel bk,
  ) async {
    final t = ref.read(translationProvider).valueOrNull ?? {};
    try {
      final id = int.tryParse(bk.id);
      if (id == null) throw 'invalid booking id';
      await Supabase.instance.client
          .from('bookings')
          .update({'payment_status': 'paid'})
          .eq('id', id);

      ref.invalidate(bookingDetailsProvider(bk.id));

      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t['booking_marked_paid'] ?? 'Reserva marcada como pagada',
          ),
          backgroundColor: CkColors.success500,
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            (t['could_not_mark_paid'] ??
                    'No se pudo marcar como pagada: {error}')
                .replaceAll('{error}', e.toString()),
          ),
          backgroundColor: CkColors.error500,
        ),
      );
    }
  }

  // Rebook dialog — currently not surfaced in the UI but kept for completed
  // bookings flow.
  // ignore: unused_element
  void _showRebookDialog(
    BuildContext context,
    WidgetRef ref,
    BookingModel bk,
  ) async {
    // Similar to reschedule but calls rebook endpoint
    final now = DateTime.now();

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );

    if (pickedDate != null && context.mounted) {
      final pickedTime = await showTimePicker(
        context: context,
        initialTime: const TimeOfDay(hour: 10, minute: 0),
      );

      if (pickedTime != null && context.mounted) {
        final role = widget.isClientView ? 'client' : 'business';
        // Rebook calls provider
        final success = await ref
            .read(bookingUpdateProvider)
            .rebook(
              bk.id,
              // Date
              pickedDate,
              // Start Time
              "${pickedTime.hour}:${pickedTime.minute.toString().padLeft(2, '0')}",
              // End Time (Assuming +1 hour or similar, simplified)
              "${(pickedTime.hour + 1) % 24}:${pickedTime.minute.toString().padLeft(2, '0')}",
              role,
            );
        if (success && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                t['booking_created_success'] ?? 'Booking created successfully',
              ),
            ),
          );
        }
      }
    }
  }

  // Delete booking history — currently not surfaced in the UI.
  // ignore: unused_element
  void _deleteBooking(BuildContext context, WidgetRef ref, BookingModel bk) {
    final t = ref.read(translationProvider).valueOrNull ?? {};
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t['delete_booking_title'] ?? 'Delete Booking?'),
        content: Text(
          t['delete_booking_body'] ??
              'This will permanently delete the booking from your history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t['cancel'] ?? 'Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final role = widget.isClientView ? 'client' : 'business';
              final success = await ref
                  .read(bookingUpdateProvider)
                  .deleteBooking(bk.id, role);
              if (success && context.mounted) {
                // Pop the booking-details page itself (not the dialog —
                // that already popped above). Use GoRouter so we exit the
                // root-navigator stack correctly instead of leaving a
                // white screen behind.
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/');
                }
              }
            },
            child: Text(
              t['delete'] ?? 'Delete',
              style: const TextStyle(color: CkColors.error500),
            ),
          ),
        ],
      ),
    );
  }

  void _sendReminder(BuildContext context, WidgetRef ref, BookingModel bk) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(t['reminder_sent'] ?? 'Recordatorio enviado al cliente'),
        backgroundColor: CkColors.warning500,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _cancelBooking(
    BuildContext context,
    WidgetRef ref,
    BookingModel bk,
  ) async {
    final t = ref.read(translationProvider).valueOrNull ?? {};
    final confirmed = await showConfirmDialog(
      context: context,
      title: t['cancel_booking_title'] ?? 'Cancel Booking?',
      description:
          t['cancel_booking_body'] ??
          'An immediate refund will be initiated to your account. This action cannot be undone.',
      confirmLabel: t['confirm_cancellation'] ?? 'Confirm Cancellation',
      cancelLabel: t['go_back'] ?? 'Go Back',
      destructive: true,
      icon: HugeIcons.strokeRoundedCancel01,
    );
    if (confirmed != true) return;
    if (!context.mounted) return;

    final role = widget.isClientView ? 'client' : 'business';
    final success = await ref
        .read(bookingUpdateProvider)
        .cancelBooking(bk.id, role);
    if (!context.mounted) return;
    if (success) {
      await _sendAutoMessage(
        ref,
        bk,
        widget.isClientView
            ? (t['cancel_client_msg'] ??
                      '❌ You cancelled the booking "{service}". The refund will be processed in 3-5 business days.')
                  .replaceAll('{service}', bk.title)
            : (t['cancel_business_msg'] ??
                      '❌ The booking "{service}" has been cancelled. The client refund will be processed automatically.')
                  .replaceAll('{service}', bk.title),
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(
                HugeIcons.strokeRoundedCheckmarkCircle01,
                color: CkColors.neutral0,
                size: 18,
              ),
              const SizedBox(width: 10),
              Text(
                t['booking_cancelled_success'] ??
                    'Booking cancelled successfully',
              ),
            ],
          ),
          backgroundColor: CkColors.success600,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.all(16),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t['cancel_error'] ?? 'Could not cancel. Please try again.',
          ),
          backgroundColor: CkColors.error500,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.all(16),
        ),
      );
    }
  }

  bool _confirmingBooking = false;

  void _confirmBooking(
    BuildContext context,
    WidgetRef ref,
    BookingModel bk,
  ) async {
    AppLogger.info('[BookingDetails] Confirm tapped id=${bk.id} status=${bk.status}');
    if (_confirmingBooking) {
      AppLogger.warn('[BookingDetails] Confirm ignored — already in flight');
      return;
    }
    setState(() => _confirmingBooking = true);

    final messenger = ScaffoldMessenger.of(context);

    try {
      await ref.read(bookingUpdateProvider).confirmBooking(bk.id, 'business');
      AppLogger.info('[BookingDetails] Confirm OK id=${bk.id}');

      // Fire-and-forget auto message — doesn't block the pop or open chat.
      unawaited(
        _sendAutoMessage(
          ref,
          bk,
          '✅ Tu reserva "${bk.title}" ha sido *confirmada*. Te esperamos el ${DateFormat('d MMM', 'es').format(bk.date)} a las ${bk.timeRange}. ¡Hasta pronto!',
        ),
      );

      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: const Row(
            children: [
              Icon(Icons.check_circle_outline, color: CkColors.neutral0, size: 18),
              SizedBox(width: 10),
              Text('Booking confirmado exitosamente'),
            ],
          ),
          backgroundColor: CkColors.success600,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.all(16),
        ),
      );
      // No hacer pop, el proveedor de detalles se invalidó y mostrará la vista de confirmación.
    } catch (e, st) {
      AppLogger.error('[BookingDetails] Confirm FAILED id=${bk.id}', error: e, stackTrace: st);
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Error al confirmar: $e'),
          backgroundColor: CkColors.error500,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.all(16),
        ),
      );
    } finally {
      if (mounted) setState(() => _confirmingBooking = false);
    }
  }

  void _startService(BuildContext context, WidgetRef ref, BookingModel bk) {
    final t = ref.read(translationProvider).valueOrNull ?? {};
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t['start_service_title'] ?? 'Start Service?'),
        content: Text(
          t['start_service_body'] ??
              'This will indicate the client is being attended to.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t['cancel'] ?? 'Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await ref
                  .read(bookingUpdateProvider)
                  .startService(bk.id, 'business');
              await _sendAutoMessage(
                ref,
                bk,
                (t['start_service_msg'] ??
                        '🚀 The service "{service}" has *started*. Our team is already working for you.')
                    .replaceAll('{service}', bk.title),
              );
            },
            child: Text(
              t['start'] ?? 'Start',
              style: const TextStyle(color: CkColors.success500),
            ),
          ),
        ],
      ),
    );
  }

  void _completeBooking(BuildContext context, WidgetRef ref, BookingModel bk) {
    final t = ref.read(translationProvider).valueOrNull ?? {};
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t['complete_booking_title'] ?? 'Complete Appointment?'),
        content: Text(
          t['complete_booking_body'] ??
              'This will mark the appointment as finished.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t['cancel'] ?? 'Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await ref
                  .read(bookingUpdateProvider)
                  .completeBooking(bk.id, 'business');
              await _sendAutoMessage(
                ref,
                bk,
                (t['complete_service_msg'] ??
                        '🎉 The service "{service}" has been *completed*. Thank you for choosing us!')
                    .replaceAll('{service}', bk.title),
              );
            },
            child: Text(
              t['complete'] ?? 'Complete',
              style: const TextStyle(color: CkColors.info500),
            ),
          ),
        ],
      ),
    );
  }

  void _confirmBookingComplete(
    BuildContext context,
    WidgetRef ref,
    BookingModel bk,
  ) async {
    final t = ref.read(translationProvider).valueOrNull ?? {};
    final confirmed = await showConfirmDialog(
      context: context,
      title: t['confirm_complete_title'] ?? 'Confirm Completion?',
      description:
          t['confirm_complete_body'] ??
          'Are you sure the booking has been completed?',
      confirmLabel: t['confirm_complete'] ?? 'Yes, Complete',
      cancelLabel: t['go_back'] ?? 'Go Back',
      icon: HugeIcons.strokeRoundedCheckmarkCircle01,
    );
    if (confirmed != true) return;
    if (!context.mounted) return;

    await ref.read(bookingUpdateProvider).completeBooking(bk.id, 'client');
    await _sendAutoMessage(
      ref,
      bk,
      (t['client_complete_msg'] ??
              '✅ The client confirmed the booking "{service}" as complete.')
          .replaceAll('{service}', bk.title),
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(
              HugeIcons.strokeRoundedCheckmarkCircle01,
              color: CkColors.neutral0,
              size: 18,
            ),
            const SizedBox(width: 10),
            Text(
              t['booking_completed_success'] ?? 'Booking marked as complete',
            ),
          ],
        ),
        backgroundColor: CkColors.success600,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  // Custom form answers card — currently not surfaced in the UI.
  // ignore: unused_element
  Widget _buildCustomAnswersCard(
    BuildContext context,
    BookingModel bk,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withOpacity(0.07)
              : CkColors.neutral1000.withOpacity(0.05),
        ),
      ),
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t['service_details'] ?? 'Service Details',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isDark ? CkColors.white54 : CkColors.black45,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 14),
          if (bk.customFormAnswers != null)
            ...bk.customFormAnswers!.entries.map((entry) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${t['question'] ?? 'Question'} (ID: ${entry.key})',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 11,
                        color: isDark ? CkColors.white38 : CkColors.black38,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      entry.value.toString(),
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  // ─── Auto message after status change ──────────────────────────────────────
  Future<void> _sendAutoMessage(
    WidgetRef ref,
    BookingModel bk,
    String message,
  ) async {
    try {
      final myProfile = ref.read(profileProvider).value;
      if (myProfile == null) return;

      final peerId = int.tryParse(
        widget.isClientView ? bk.agent.id : bk.client.id,
      );
      if (peerId == null) return;

      int myId;
      if (widget.isClientView) {
        myId = myProfile.id;
      } else {
        final bizAsync = ref.read(businessProvider);
        myId =
            (bizAsync.value?.businessProfile?['id'] as num?)?.toInt() ??
            myProfile.id;
      }

      final convId = await ref
          .read(chatProvider.notifier)
          .createConversation(
            clientId: widget.isClientView ? myId : peerId,
            businessId: widget.isClientView ? peerId : myId,
          );
      if (convId != null) {
        await ref.read(chatProvider.notifier).sendMessage(convId, message);
      }
    } catch (e) {
      debugPrint('Auto status message failed: $e');
    }
  }

  // ─── Rating sheet ────────────────────────────────────────────────────────
  // Rating sheet — kept for completed-booking flow, currently not surfaced.
  // ignore: unused_element
  void _showRatingSheet(BuildContext context, WidgetRef ref, BookingModel bk) {
    int selectedRating = 5;
    final reviewCtrl = TextEditingController();
    int? selectedEmployeeId;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          final teamAsync = ref.watch(bookingTeamProvider(bk.id));
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
              decoration: BoxDecoration(
                color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          t['booking_rate_service'] ?? 'Rate Service',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isDark ? CkColors.neutral0 : CkColors.black87,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          HugeIcons.strokeRoundedCancel01,
                          color: isDark ? CkColors.white54 : CkColors.black45,
                        ),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  Text(
                    bk.title,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 13,
                      color: isDark ? CkColors.white54 : CkColors.neutral600,
                    ),
                  ),
                  const SizedBox(height: 24),
                  // Star selector
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(5, (i) {
                      final star = i + 1;
                      return GestureDetector(
                        onTap: () => setModalState(() => selectedRating = star),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          child: Icon(
                            star <= selectedRating
                                ? HugeIcons.strokeRoundedStar
                                : HugeIcons.strokeRoundedStarOff,
                            color: CkColors.warning500,
                            size: 46,
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: Text(
                      [
                        '',
                        t['very_bad'] ?? 'Very Bad',
                        t['bad'] ?? 'Bad',
                        t['average'] ?? 'Average',
                        t['good'] ?? 'Good',
                        t['excellent'] ?? 'Excellent',
                      ][selectedRating],
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: CkColors.warning500,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  teamAsync.when(
                    loading: () => const SizedBox.shrink(),
                    error: (_, _) => const SizedBox.shrink(),
                    data: (team) {
                      final employees = team
                          .map((m) => m['employee'])
                          .whereType<Map>()
                          .toList();
                      if (employees.isEmpty) return const SizedBox.shrink();

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t['who_to_rate'] ?? 'Who would you like to rate?',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: isDark ? CkColors.white70 : CkColors.neutral700,
                            ),
                          ),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<int?>(
                            initialValue: selectedEmployeeId,
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: isDark ? CkBnk.bnk1
                                  : CkColors.neutral50,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide.none,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                            ),
                            items: [
                              DropdownMenuItem<int?>(
                                value: null,
                                child: Text(
                                  t['no_preference'] ?? 'No preference',
                                ),
                              ),
                              ...employees.map((emp) {
                                final id = emp['id'];
                                final first = (emp['first_name'] ?? '')
                                    .toString();
                                final last = (emp['last_name'] ?? '')
                                    .toString();
                                final name = ('$first $last').trim();
                                return DropdownMenuItem<int?>(
                                  value: id is int ? id : int.tryParse('$id'),
                                  child: Text(
                                    name.isEmpty
                                        ? (t['employee'] ?? 'Employee')
                                        : name,
                                  ),
                                );
                              }),
                            ],
                            onChanged: (v) =>
                                setModalState(() => selectedEmployeeId = v),
                          ),
                          const SizedBox(height: 16),
                        ],
                      );
                    },
                  ),
                  TextField(
                    controller: reviewCtrl,
                    maxLines: 3,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: isDark ? CkColors.neutral0 : CkColors.black87,
                    ),
                    decoration: InputDecoration(
                      hintText:
                          t['review_hint'] ??
                          'How was your experience? (optional)',
                      hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: isDark ? CkColors.white38 : CkColors.neutral500,
                      ),
                      filled: true,
                      fillColor: isDark ? CkBnk.bnk1
                          : CkColors.neutral50,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.all(14),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () async {
                        final businessId = bk.agent.id;
                        final content = reviewCtrl.text.trim().isEmpty
                            ? [
                                '',
                                t['very_bad_exp'] ?? 'Very bad experience.',
                                t['bad_exp'] ?? 'Bad experience.',
                                t['average_exp'] ?? 'Average experience.',
                                t['good_exp'] ?? 'Good experience.',
                                t['excellent_exp'] ?? 'Excellent experience.',
                              ][selectedRating]
                            : reviewCtrl.text.trim();
                        try {
                          await ref
                              .read(reviewProvider(businessId).notifier)
                              .addReview(
                                rating: selectedRating,
                                content: content,
                                employeeId: selectedEmployeeId,
                              );

                          // Also submit booking-scoped feedback (API route: /bookings/{id}/feedback)
                          // Best-effort: ignore failures to avoid blocking review submission.
                          try {
                            await ref
                                .read(bookingServiceProvider)
                                .submitBookingFeedback(
                                  bookingId: bk.id,
                                  rating: selectedRating,
                                  content: content,
                                  employeeId: selectedEmployeeId,
                                );
                          } catch (_) {}
                          if (ctx.mounted) {
                            Navigator.pop(ctx);
                            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                              SnackBar(
                                content: Text(
                                  t['rating_thanks'] ??
                                      'Thank you for your rating!',
                                ),
                                backgroundColor: CkColors.success600,
                              ),
                            );
                          }
                        } catch (e) {
                          if (ctx.mounted) {
                            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                              SnackBar(
                                content: Text(
                                  '${t['rating_error'] ?? 'Could not submit:'} $e',
                                ),
                                backgroundColor: CkColors.error500,
                              ),
                            );
                          }
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: CkColors.warning500,
                        foregroundColor: CkColors.neutral0,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 0,
                      ),
                      child: Text(
                        t['submit_rating'] ?? 'Submit Rating',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }


  // Payment status badge — kept; UI removed per mockup.
  // ignore: unused_element
  Widget _buildPaymentBadge(
    BuildContext context,
    String? paymentStatus,
    BookingStatus bookingStatus,
    bool isDark,
  ) {
    final t = ref.read(translationProvider).valueOrNull ?? {};
    Color color;
    String label;
    IconData icon;

    // Force 'paid' display if the overall booking status is paid
    final statusToUse = (bookingStatus == BookingStatus.paid)
        ? 'paid'
        : paymentStatus;

    switch (statusToUse) {
      case 'charged':
      case 'paid':
        color = CkColors.success600;
        label = t['service_paid'] ?? 'Service Paid';
        icon = HugeIcons.strokeRoundedCheckmarkCircle01;
        break;
      case 'refunded':
        color = CkColors.neutral500;
        label = t['refunded'] ?? 'Refunded';
        icon = HugeIcons.strokeRoundedRefresh;
        break;
      default:
        color = CkColors.warning500;
        label = t['payment_pending'] ?? 'Payment Pending';
        icon = HugeIcons.strokeRoundedTime01;
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(0.28)),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color.withOpacity(0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 17),
          ),
          const SizedBox(width: 12),
          Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontWeight: FontWeight.w600,
              color: color,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  // Team assignment card — currently not surfaced in the UI but used by the
  // business flow when reactivated.
  // ignore: unused_element
  Widget _buildTeamCard(
    BuildContext context,
    WidgetRef ref,
    BookingModel booking,
    bool isDark, {
    required int businessId,
  }) {
    final teamAsync = ref.watch(bookingTeamProvider(booking.id));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: 0.05),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  t['assigned_team'] ?? 'Assigned Team',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? CkColors.neutral0 : CkColors.black87,
                  ),
                ),
              ),
              IconButton(
                tooltip: t['assign_employee'] ?? 'Assign Employee',
                onPressed: () => _showAssignEmployeeDialog(
                  context,
                  ref,
                  bookingId: booking.id,
                  businessId: businessId,
                  isDark: isDark,
                ),
                icon: const Icon(HugeIcons.strokeRoundedUserAdd01),
              ),
            ],
          ),
          const SizedBox(height: 12),
          teamAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, st) => Text(
              (t['error_loading_team'] ?? 'Error loading team: {error}')
                  .replaceAll('{error}', '$e'),
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: isDark ? CkColors.white70 : CkColors.black54,
              ),
            ),
            data: (team) {
              if (team.isEmpty) {
                return Text(
                  t['no_assigned_employees'] ?? 'No assigned employees.',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: isDark ? CkColors.white70 : CkColors.black54,
                  ),
                );
              }
              return Column(
                children: team.map((member) {
                  final name =
                      member['name']?.toString() ??
                      (t['employee'] ?? 'Employee');
                  final role = member['role']?.toString() ?? 'member';
                  final photo = member['photo_url']?.toString() ?? '';
                  final employeeId = (member['employee_id'] as num?)?.toInt();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 18,
                          backgroundImage: photo.isNotEmpty
                              ? CachedNetworkImageProvider(photo)
                              : null,
                          child: photo.isEmpty
                              ? Text(
                                  name.isNotEmpty ? name[0].toUpperCase() : '?',
                                )
                              : null,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                role,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 12,
                                  color: isDark
                                      ? CkColors.white54
                                      : CkColors.black45,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (employeeId != null)
                          IconButton(
                            tooltip: t['remove'] ?? 'Remove',
                            onPressed: () async {
                              await ref
                                  .read(bookingUpdateProvider)
                                  .removeEmployee(booking.id, employeeId);
                            },
                            icon: const Icon(
                              HugeIcons.strokeRoundedRemoveCircle,
                              color: CkColors.error500,
                            ),
                          ),
                      ],
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  void _showAssignEmployeeDialog(
    BuildContext context,
    WidgetRef ref, {
    required String bookingId,
    required int businessId,
    required bool isDark,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => _AssignEmployeeDialog(
        bookingId: bookingId,
        businessId: businessId,
        isDark: isDark,
      ),
    );
  }

  Future<void> _handlePayment(
    BuildContext context,
    WidgetRef ref,
    BookingModel bk,
  ) async {
    // ── Pre-payment risk warning ─────────────────────────────────────────
    // Connek's normal flow is: service is performed → then the client pays.
    // If the user is paying BEFORE the booking is marked completed, surface
    // a clear warning so they know they're on their own if the service
    // never happens. They have to explicitly confirm to continue.
    if (widget.isClientView && bk.status != BookingStatus.completed) {
      final confirmed = await _showPrePaymentWarning(context, bk);
      if (confirmed != true) return;
    }

    setState(() => _isPaying = true);

    try {
      // Refetch payment methods
      ref.invalidate(walletProvider);
      final walletState = await ref.read(walletProvider.future);
      if (!context.mounted) return;

      // Build pre-filled payload
      final businessId = bk.agent.businessId ?? int.tryParse(bk.agent.id) ?? 0;
      final activeBusiness = ref.read(activeBusinessProvider);
      final dateStr = DateFormat('yyyy-MM-dd').format(bk.date);

      final payload = ChargePayload(
        bookingId: bk.id,
        businessId: businessId,
        amountCents: bk.amountCents,
        serviceId: bk.serviceId,
        oboBusinessId: activeBusiness?.id,
        description: '$dateStr Payment to ${bk.agent.name}',
        serviceName: bk.serviceName,
        date: bk.date,
        durationMinutes: bk.durationMinutes,
      );

      // Dialog handles everything: method selection, add-method, charge, success
      await showPaymentDialog(
        context: context,
        ref: ref,
        payload: payload,
        paymentMethods: walletState.paymentMethods,
      );
    } catch (e) {
      debugPrint('Payment Error: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) setState(() => _isPaying = false);
    }
  }

  /// Returns true if the user explicitly accepts the risk of paying before
  /// the service has been completed. Shown only for client-side pays that
  /// happen on a non-completed booking.
  Future<bool?> _showPrePaymentWarning(
    BuildContext context,
    BookingModel bk,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final amountLabel = bk.quote?.formattedPrice ??
        '\$${bk.price.toStringAsFixed(2)}';

    return showDialog<bool>(
      context: context,
      builder: (ctx) {
        return Dialog(
          backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Warning icon ─────────────────────────────────────────
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: CkColors.warning500.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    HugeIcons.strokeRoundedAlert02,
                    color: CkColors.warning500,
                    size: 26,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  t['pay_before_service_title'] ??
                      'Vas a pagar antes del servicio',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  (t['pay_before_service_body'] ??
                          'Estás a punto de pagar {amount} antes de que '
                              'el profesional haya completado el servicio. '
                              'Connek recomienda pagar SÓLO una vez que el '
                              'servicio se haya finalizado.\n\n'
                              'Si decides pagar ahora, lo haces bajo tu '
                              'propio riesgo y Connek no se responsabiliza '
                              'por servicios que no se completen.')
                      .replaceAll('{amount}', amountLabel),
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13.5,
                    height: 1.5,
                    color: isDark ? CkColors.white70 : CkColors.black87,
                  ),
                ),
                const SizedBox(height: 22),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      style: TextButton.styleFrom(
                        foregroundColor:
                            isDark ? CkColors.white70 : CkColors.black54,
                      ),
                      child: Text(
                        t['cancel'] ?? 'Cancelar',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: CkColors.warning500,
                        foregroundColor: CkColors.neutral0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                      child: Text(
                        t['pay_at_my_risk'] ?? 'Pagar bajo mi riesgo',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ── Modern UI Components ──

  /// Combined service + participant card. Replaces the previous two
  /// separate sections so the booking detail header reads as one unit
  /// (image / title / status on top, who-you-deal-with on bottom). The
  /// 'View profile' pill lives inside this card now per user request.
  Widget _buildServiceParticipantCard(
    BuildContext context,
    WidgetRef ref,
    BookingModel bk,
    bool isDark,
  ) {
    final isClient = widget.isClientView;
    final pName = isClient ? bk.agent.name : bk.client.name;
    final pImage = isClient ? bk.agent.image : bk.client.image;
    final pSubtitle = isClient
        ? (t['service_provider'] ?? 'Service Provider')
        : (t['client'] ?? 'Client');

    // Premium card surface with a subtle gradient and a soft accent glow
    // — beats the flat charcoal that used to dominate the screen.
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final borderColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.06)
        : CkColors.neutral200;

    final paymentStatus = (bk.paymentStatus ?? '').toLowerCase();
    final isPaid = paymentStatus == 'paid' ||
        paymentStatus == 'charged' ||
        bk.status == BookingStatus.paid;
    const accent = CkColors.info500;

    return Container(
      decoration: BoxDecoration(
        gradient: isDark
            ? const LinearGradient(
                colors: [CkColors.neutral900, CkColors.neutral900],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
        color: isDark ? null : cardBg,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: isDark ? CkBnk.bnk1.withValues(alpha: 0.35)
                : CkColors.neutral1000.withValues(alpha: 0.05),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Top row: service image + title + status pill ───────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Service thumbnail — bigger (72px) with subtle gradient
                // ring + drop-shadow so it looks like a thumbnail, not a
                // grey square.
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    width: 64,
                    height: 64,
                    child: _serviceImage(bk, isDark),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        bk.serviceName.isNotEmpty
                            ? bk.serviceName
                            : bk.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                          letterSpacing: -0.3,
                          color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _buildStatusPillFancy(bk, isPaid),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Hairline divider between the two halves.
          Container(
            height: 1,
            margin: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  borderColor.withValues(alpha: 0),
                  borderColor,
                  borderColor.withValues(alpha: 0),
                ],
              ),
            ),
          ),
          // ── Bottom row: avatar + name + role + View Profile pill ──
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Row(
              children: [
                // Avatar with a subtle blue glow ring (Instagram-style)
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [
                        accent.withValues(alpha: 0.7),
                        accent.withValues(alpha: 0.2),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: CircleAvatar(
                    radius: 19,
                    backgroundImage: pImage.isNotEmpty
                        ? CachedNetworkImageProvider(pImage)
                        : null,
                    backgroundColor:
                        isDark ? CkBnk.bnk1 : CkColors.neutral200,
                    child: pImage.isEmpty
                        ? Text(
                            pName.isNotEmpty ? pName[0].toUpperCase() : '?',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? CkColors.neutral0
                                  : CkColors.black87,
                            ),
                          )
                        : null,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        pName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                        ),
                      ),
                      Text(
                        pSubtitle,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 11,
                          color:
                              isDark ? CkColors.white54 : CkColors.neutral500,
                        ),
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () {
                    if (isClient) {
                      context.push('/public/business/${bk.agent.id}');
                    } else {
                      final clientOwner = bk.client.ownerClientId ??
                          int.tryParse(bk.client.id);
                      if (clientOwner != null) {
                        context.push('/user/$clientOwner');
                      }
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          accent.withValues(alpha: 0.18),
                          accent.withValues(alpha: 0.10),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: accent.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          t['view_profile'] ?? 'View profile',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: accent,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          HugeIcons.strokeRoundedArrowRight01,
                          size: 14,
                          color: accent,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Status pill — green check capsule for "Paid", otherwise the booking
  /// status's native color.
  Widget _buildStatusPillFancy(BookingModel bk, bool isPaid) {
    if (isPaid) {
      const green = CkColors.success500;
      return Container(
        padding: const EdgeInsets.fromLTRB(8, 4, 12, 4),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              green.withValues(alpha: 0.18),
              green.withValues(alpha: 0.10),
            ],
          ),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: green.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              HugeIcons.strokeRoundedCheckmarkCircle02,
              size: 14,
              color: green,
            ),
            const SizedBox(width: 5),
            Text(
              'Paid',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: green,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
      );
    }
    final c = bk.status.color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.withValues(alpha: 0.3)),
      ),
      child: Text(
        bk.status.label,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          color: c,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
        ),
      ),
    );
  }

  /// Service image — gradient placeholder + initial when there's no real
  /// image, real CachedNetworkImage when there is. No more black square
  /// or grey calendar icon.
  Widget _serviceImage(BookingModel bk, bool isDark) {
    final url = bk.serviceImage;
    final isPlaceholder = url.contains('via.placeholder.com');
    if (url.isEmpty || isPlaceholder) {
      return _serviceImageFallback(bk, isDark);
    }
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      placeholder: (_, __) => _serviceImageFallback(bk, isDark),
      errorWidget: (_, __, ___) => _serviceImageFallback(bk, isDark),
    );
  }

  Widget _serviceImageFallback(BookingModel bk, bool isDark) {
    // Minimal fallback: solid neutral surface with the service's first
    // letter centered. Matches the rest of the booking-details card chrome
    // (no gradients, no colored accents).
    final initial = (bk.serviceName.isNotEmpty
            ? bk.serviceName
            : bk.title)
        .trim();
    final letter = initial.isNotEmpty ? initial[0].toUpperCase() : '?';
    return Container(
      color: isDark ? CkBnk.bnk1 : CkColors.neutral100,
      alignment: Alignment.center,
      child: Text(
        letter,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 28,
          fontWeight: FontWeight.w800,
          color: isDark ? CkColors.neutral0 : CkColors.black87,
          letterSpacing: -0.5,
        ),
      ),
    );
  }

  Widget _buildModernHeader(
    BuildContext context,
    BookingModel bk,
    bool isDark,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: CachedNetworkImage(
            imageUrl: bk.serviceImage,
            width: 64,
            height: 64,
            fit: BoxFit.cover,
            errorWidget: (context, url, error) => Container(
              width: 64,
              height: 64,
              color: isDark ? CkBnk.bnk1 : CkColors.neutral200,
              child: Icon(
                HugeIcons.strokeRoundedCalendar01,
                color: isDark ? CkColors.white54 : CkColors.neutral500,
              ),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                bk.serviceName.isNotEmpty ? bk.serviceName : bk.title,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: bk.status.color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            bk.status.label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              color: bk.status.color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildModernParticipantCard(
    BuildContext context,
    WidgetRef ref,
    BookingModel bk,
    bool isDark,
  ) {
    final isClient = widget.isClientView;
    final name = isClient ? bk.agent.name : bk.client.name;
    final imageUrl = isClient ? bk.agent.image : bk.client.image;
    final subtitle = isClient
        ? (t['service_provider'] ?? 'Service Provider')
        : (t['client'] ?? 'Client');

    // Flat layout — no card background, no border, no shadow. The user
    // wanted to drop the "weird boxes" everywhere except the View Profile
    // CTA, which stays as a pill button below.
    return Row(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundImage: imageUrl.isNotEmpty
                ? CachedNetworkImageProvider(imageUrl)
                : null,
            backgroundColor: isDark ? CkBnk.bnk1
                : CkColors.neutral200,
            child: imageUrl.isEmpty
                ? Text(
                    name.isNotEmpty ? name[0] : '?',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.bold),
                  )
                : null,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    color: isDark ? CkColors.white54 : CkColors.neutral500,
                  ),
                ),
              ],
            ),
          ),
          // View Profile keeps its framed pill — the only call-out the
          // user explicitly asked to preserve. Inner navigation uses
          // pushReplacement to avoid the duplicate root-NavigatorKey
          // collision (HeroControllerScope assertion) while booking-details
          // is still mounted on top of /notifications.
          GestureDetector(
            onTap: () {
              if (isClient) {
                final bizId = bk.agent.businessId ?? int.tryParse(bk.agent.id);
                debugPrint(
                  '[BookingDetails] View profile tap: isClient=true '
                  'bk.agent.id=${bk.agent.id} businessId=${bk.agent.businessId} '
                  '→ /public/business/$bizId',
                );
                if (bizId == null || bizId == 0) {
                  debugPrint('[BookingDetails] View profile: no biz id, abort');
                  return;
                }
                context.pushReplacement('/public/business/$bizId');
              } else {
                final clientOwner = bk.client.ownerClientId ??
                    int.tryParse(bk.client.id);
                debugPrint(
                  '[BookingDetails] View profile tap: isClient=false '
                  'bk.client.id=${bk.client.id} '
                  'ownerClientId=${bk.client.ownerClientId} '
                  '→ /user/$clientOwner',
                );
                if (clientOwner != null) {
                  context.pushReplacement('/user/$clientOwner');
                }
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                color: CkColors.info500.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                t['view_profile'] ?? 'View profile',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: CkColors.info500,
                ),
              ),
            ),
          ),
        ],
    );
  }

  Widget _buildModernGrid(WidgetRef ref, BookingModel bk, bool isDark) {
    // Format the date defensively — DateFormat throws if the active locale's
    // symbol data isn't initialized, which would crash this whole sheet.
    String dateValue;
    String dateExtra;
    try {
      dateValue = DateFormat('MMM d, yyyy', ref.read(localeProvider)).format(bk.date);
      dateExtra = DateFormat('h:mm a').format(bk.date);
    } catch (_) {
      dateValue = DateFormat('MMM d, yyyy').format(bk.date);
      dateExtra = DateFormat('h:mm a').format(bk.date);
    }

    // PRICE & PAYMENT no longer lives in this grid — the user already
    // sees the total in the Price Breakdown section below, so duplicating
    // it as a tile was both redundant and what they asked to drop.
    // Row of 3 info cells (date / duration / location). A GridView with
    // childAspectRatio left a giant empty band between the icon and the
    // text on wide viewports — Row + IntrinsicHeight sizes to content.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _buildGridItem(
              icon: HugeIcons.strokeRoundedCalendar01,
              label: t['date_time'] ?? 'DATE & TIME',
              value: dateValue,
              extra: dateExtra,
              isDark: isDark,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _buildGridItem(
              icon: HugeIcons.strokeRoundedTime01,
              label: t['duration'] ?? 'DURATION',
              value: bk.durationMinutes > 0
                  ? '${bk.durationMinutes} min'
                  : 'N/A',
              isDark: isDark,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _buildGridItem(
              icon: HugeIcons.strokeRoundedLocation01,
              label: t['location'] ?? 'LOCATION',
              value: bk.location?.isNotEmpty == true ? bk.location! : 'Online',
              isDark: isDark,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGridItem({
    required IconData icon,
    required String label,
    required String value,
    required bool isDark,
    String? extra,
  }) {
    // Plain transparent cells — no fill, no border, no extra padding except
    // the bare minimum to align the icon chip with text below. The user
    // wanted the four info tiles to look like flat content, not framed
    // cards (the View Profile card keeps its frame, lives in its own
    // section).
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 18,
            color: CkColors.info500,
          ),
          const SizedBox(height: 8),
          // Bottom block. Wrap in Flexible so the column never overflows
          // when the locale string is long.
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: CkColors.neutral400,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    height: 1.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (extra != null && extra.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    extra,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: isDark ? CkColors.white60 : CkColors.black54,
                      height: 1.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModernPriceBreakdown(BookingModel bk, bool isDark) {
    final subtotal = bk.price;
    final paymentStatus = (bk.paymentStatus ?? '').toLowerCase();
    final isPaid = paymentStatus == 'paid' ||
        paymentStatus == 'charged' ||
        bk.status == BookingStatus.paid;
    final amountLabel = bk.quote?.formattedPrice ??
        '\$${subtotal.toStringAsFixed(2)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Paid banner — minimal, neutral surface ──────────────────────
        // No green tint, no glow. Just a discreet card: check icon, label,
        // amount, and an unobtrusive download icon. Tapping anywhere
        // opens the receipt PDF.
        if (isPaid) ...[
          GestureDetector(
            onTap: () => _downloadInvoice(context, ref, bk),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              decoration: BoxDecoration(
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.04)
                    : CkColors.neutral1000.withValues(alpha: 0.03),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark
                      ? CkColors.neutral0.withValues(alpha: 0.06)
                      : CkColors.neutral1000.withValues(alpha: 0.06),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    HugeIcons.strokeRoundedCheckmarkCircle02,
                    size: 20,
                    color: isDark ? CkColors.white70 : CkColors.black54,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Pagado · $amountLabel',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: isDark ? CkColors.neutral0 : CkColors.black87,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    HugeIcons.strokeRoundedDownload01,
                    size: 18,
                    color: isDark ? CkColors.white54 : CkColors.black45,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
        Text(
          isPaid
              ? (t['total_paid'] ?? 'Total pagado')
              : (t['price_breakdown'] ?? 'Price Breakdown'),
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: isDark ? CkBnk.bnk1 : CkColors.neutral50,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.05)
                  : CkColors.neutral100,
            ),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    t['service_fee'] ?? 'Service Fee',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 14,
                      color: isDark ? CkColors.white54 : CkColors.neutral500,
                    ),
                  ),
                  Text(
                    '\$${subtotal.toStringAsFixed(2)}',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 14,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    t['taxes_fee'] ?? 'Taxes & Fee',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 14,
                      color: isDark ? CkColors.white54 : CkColors.neutral500,
                    ),
                  ),
                  Text(
                    '\$0.00',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 14,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Divider(
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.05)
                    : CkColors.neutral200,
                height: 1,
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    t['total'] ?? 'Total',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    ),
                  ),
                  Text(
                    '\$${subtotal.toStringAsFixed(2)}',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AssignEmployeeDialog extends ConsumerStatefulWidget {
  final String bookingId;
  final int businessId;
  final bool isDark;

  const _AssignEmployeeDialog({
    required this.bookingId,
    required this.businessId,
    required this.isDark,
  });

  @override
  ConsumerState<_AssignEmployeeDialog> createState() =>
      _AssignEmployeeDialogState();
}

class _AssignEmployeeDialogState extends ConsumerState<_AssignEmployeeDialog> {
  int? _selectedEmployeeId;
  bool _submitting = false;

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translationProvider).valueOrNull ?? {};
    final employeesAsync = ref.watch(
      businessEmployeesProvider(widget.businessId),
    );

    return AlertDialog(
      title: Text(
        t['assign_employee'] ?? 'Assign Employee',
        style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.bold),
      ),
      content: employeesAsync.when(
        loading: () => const SizedBox(
          height: 80,
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (e, st) => Text('Error: $e'),
        data: (employees) {
          if (employees.isEmpty) {
            return Text(
              t['no_employees_available'] ?? 'No employees available.',
              style: TextStyle(fontFamily: 'GoogleSansFlex', ),
            );
          }
          return SizedBox(
            width: double.maxFinite,
            child: DropdownButtonFormField<int>(
              initialValue: _selectedEmployeeId,
              decoration: InputDecoration(
                labelText: t['employee'] ?? 'Employee',
                border: const OutlineInputBorder(),
              ),
              items: employees.map((emp) {
                final id = (emp['id'] as num?)?.toInt();
                final name =
                    emp['name']?.toString() ?? (t['employee'] ?? 'Employee');
                return DropdownMenuItem<int>(value: id, child: Text(name));
              }).toList(),
              onChanged: (v) => setState(() => _selectedEmployeeId = v),
            ),
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t['cancel'] ?? 'Cancel'),
        ),
        TextButton(
          onPressed: _submitting || _selectedEmployeeId == null
              ? null
              : () async {
                  setState(() => _submitting = true);
                  final ok = await ref
                      .read(bookingUpdateProvider)
                      .assignEmployee(widget.bookingId, _selectedEmployeeId!);
                  if (!context.mounted) return;
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        ok
                            ? (t['employee_assigned'] ?? 'Employee assigned')
                            : (t['employee_assign_failed'] ??
                                  'Could not assign employee'),
                      ),
                    ),
                  );
                },
          child: _submitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  t['assign'] ?? 'Assign',
                  style: const TextStyle(color: CkColors.info500),
                ),
        ),
      ],
    );
  }
}

// ── Step indicator dot ────────────────────────────────────────────────────────

// ── Standalone map widget with Nominatim geocoding ────────────────────────────

class _BookingMapWidget extends StatefulWidget {
  final String address;
  final bool isDark;

  const _BookingMapWidget({required this.address, required this.isDark});

  @override
  State<_BookingMapWidget> createState() => _BookingMapWidgetState();
}

class _BookingMapWidgetState extends State<_BookingMapWidget> {
  LatLng? _coords;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _geocode();
  }

  Future<void> _geocode() async {
    try {
      final query = Uri.encodeComponent(widget.address);
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/search?q=$query&format=json&limit=1',
      );
      final response = await http.get(
        uri,
        headers: {'User-Agent': 'ConnekApp/1.0'},
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as List<dynamic>;
        if (data.isNotEmpty) {
          final lat = double.tryParse(data[0]['lat'].toString());
          final lng = double.tryParse(data[0]['lon'].toString());
          if (lat != null && lng != null && mounted) {
            setState(() {
              _coords = LatLng(lat, lng);
              _loading = false;
            });
            return;
          }
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final bg = widget.isDark
        ? CkBnk.bnk1
        : CkColors.neutral200;

    if (_loading) {
      return Container(
        height: 160,
        color: bg,
        child: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_coords == null) {
      return Container(
        height: 110,
        color: bg,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                HugeIcons.strokeRoundedMaps,
                size: 28,
                color: widget.isDark ? CkColors.white24 : CkColors.black26,
              ),
              const SizedBox(height: 6),
              Text(
                'Map view not available',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 12,
                  color: widget.isDark ? CkColors.white38 : CkColors.black38,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: () {
        final query = Uri.encodeComponent(widget.address);
        launchUrl(
          Uri.parse('https://www.google.com/maps/search/?api=1&query=$query'),
          mode: LaunchMode.externalApplication,
        );
      },
      child: Stack(
        children: [
          SizedBox(
            height: 180,
            child: FlutterMap(
              options: MapOptions(
                initialCenter: _coords!,
                initialZoom: 15.0,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.none,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.mycompany.connek',
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _coords!,
                      child: const Icon(
                        HugeIcons.strokeRoundedLocation01,
                        color: CkColors.error500,
                        size: 36,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Positioned(
            bottom: 8,
            right: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: CkColors.neutral1000.withOpacity(0.68),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    HugeIcons.strokeRoundedArrowUpRight01,
                    size: 12,
                    color: CkColors.neutral0,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Open in Maps',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: CkColors.neutral0,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}


// ── Bottom action bar (back, verify payment, reschedule, message) ────────────

class _BookingBottomBar extends StatelessWidget {
  final BookingModel booking;
  final bool isClientView;
  final VoidCallback onMessage;
  final VoidCallback onReschedule;
  final VoidCallback onVerifyPayment;
  final VoidCallback onConfirm;

  const _BookingBottomBar({
    required this.booking,
    required this.isClientView,
    required this.onMessage,
    required this.onReschedule,
    required this.onVerifyPayment,
    required this.onConfirm,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final iconBg = isDark ? CkBnk.bnk1 : CkColors.neutral100;
    final iconClr = isDark ? CkColors.neutral0 : CkColors.neutral1000;

    // Pending bookings on the business side show a primary "Confirm" CTA in
    // place of the Message button — accepting the request is the action the
    // user came here to take, and the previous layout had no UI for it.
    final showConfirm =
        !isClientView && booking.status == BookingStatus.pending;

    Widget circleBtn({required IconData icon, required VoidCallback onTap}) {
      return Material(
        color: iconBg,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Icon(icon, size: 20, color: iconClr),
          ),
        ),
      );
    }

    Widget primaryCta({
      required IconData icon,
      required String label,
      required Color background,
      required Color foreground,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: Material(
          color: background,
          borderRadius: BorderRadius.circular(28),
          child: InkWell(
            borderRadius: BorderRadius.circular(28),
            onTap: onTap,
            child: SizedBox(
              height: 48,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 18, color: foreground),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: foreground,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          color: bg,
          border: Border(
            top: BorderSide(
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.06)
                  : CkColors.neutral1000.withValues(alpha: 0.06),
            ),
          ),
        ),
        child: Row(
          children: [
            circleBtn(
              icon: HugeIcons.strokeRoundedArrowLeft01,
              onTap: () => Navigator.of(context).maybePop(),
            ),
            const SizedBox(width: 10),
            // Verificar pago — reemplaza el antiguo "Compartir". Muestra un
            // dialog con el estado actual y, si el booking sigue pendiente y
            // tiene importe, ofrece la acción para confirmar el cobro
            // (cliente paga / negocio marca como recibido).
            circleBtn(
              icon: HugeIcons.strokeRoundedDollarCircle,
              onTap: onVerifyPayment,
            ),
            const SizedBox(width: 10),
            // Cambiar fecha/hora — reemplaza "Agregar a calendario". Abre el
            // diálogo de reagendar.
            circleBtn(
              icon: HugeIcons.strokeRoundedCalendar01,
              onTap: onReschedule,
            ),
            const SizedBox(width: 10),
            // Pending + business → keep Message as a circle button and
            // surface Confirm as the primary CTA. Otherwise Message keeps
            // its expanded slot as before.
            if (showConfirm) ...[
              circleBtn(
                icon: HugeIcons.strokeRoundedMessage01,
                onTap: onMessage,
              ),
              const SizedBox(width: 10),
              primaryCta(
                icon: HugeIcons.strokeRoundedCheckmarkCircle01,
                label: 'Confirmar',
                background: CkColors.success600,
                foreground: CkColors.neutral0,
                onTap: onConfirm,
              ),
            ] else
              primaryCta(
                icon: HugeIcons.strokeRoundedMessage01,
                label: 'Message',
                background: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                foreground: isDark ? CkBnk.bnk1 : CkColors.neutral0,
                onTap: onMessage,
              ),
          ],
        ),
      ),
    );
  }
}
