import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:connek_frontend/core/ui/componentes/widgets/app_dialog.dart';
import 'package:connek_frontend/core/services/wallet_service.dart';
import 'package:connek_frontend/features/settings/providers/profile_provider.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/features/auth/providers/accounts_provider.dart';
import 'package:connek_frontend/features/booking/providers/booking_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Pre-built charge payload. Every field is filled by the caller except
/// [paymentMethodId] which the user picks inside the dialog.
class ChargePayload {
  final String bookingId;
  final int businessId;
  final int amountCents;
  final int? serviceId;
  final int? oboBusinessId;
  final String description;

  // Display-only fields for the price breakdown
  final String serviceName;
  final DateTime date;
  final int durationMinutes;

  const ChargePayload({
    required this.bookingId,
    required this.businessId,
    required this.amountCents,
    this.serviceId,
    this.oboBusinessId,
    required this.description,
    required this.serviceName,
    required this.date,
    required this.durationMinutes,
  });
}

/// Shows the payment dialog, handles the charge, and shows a success dialog.
///
/// Returns `true` if the charge succeeded, `false`/`null` otherwise.
///
/// If [onCharge] is provided it is called with the selected payment method ID
/// instead of the default booking charge flow. This allows reuse for
/// subscriptions or any other payment type.
///
/// [variant] controls the visual style:
///   - `null` (default) — standard indigo theme for bookings
///   - `'subscription_greg'` — Greg blue/cyan gradient theme
Future<bool?> showPaymentDialog({
  required BuildContext context,
  required WidgetRef ref,
  required ChargePayload payload,
  required List<Map<String, dynamic>> paymentMethods,
  Future<bool> Function(int paymentMethodId)? onCharge,
  String? variant,
}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => _PaymentDialog(
      payload: payload,
      paymentMethods: paymentMethods,
      onCharge: onCharge,
      variant: variant,
    ),
  );
}

class _PaymentDialog extends ConsumerStatefulWidget {
  final ChargePayload payload;
  final List<Map<String, dynamic>> paymentMethods;
  final Future<bool> Function(int paymentMethodId)? onCharge;
  final String? variant;

  const _PaymentDialog({
    required this.payload,
    required this.paymentMethods,
    this.onCharge,
    this.variant,
  });

  @override
  ConsumerState<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends ConsumerState<_PaymentDialog> {
  int? _selectedMethodId;
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    for (final m in widget.paymentMethods) {
      if (m['default_method'] == true) {
        _selectedMethodId = (m['id'] as num).toInt();
        break;
      }
    }
  }

  Future<void> _charge() async {
    if (_selectedMethodId == null) return;
    setState(() => _isProcessing = true);

    try {
      bool success;
      String? failureReason;

      if (widget.onCharge != null) {
        // Custom charge handler (subscriptions, etc.)
        success = await widget.onCharge!(_selectedMethodId!);
        if (!success) failureReason = 'declined';
      } else {
        // Default booking charge flow
        final txId = await ref.read(bookingUpdateProvider).chargeBooking(
              bookingId: widget.payload.bookingId,
              businessId: widget.payload.businessId,
              amountCents: widget.payload.amountCents,
              paymentMethodId: _selectedMethodId,
              serviceId: widget.payload.serviceId,
              oboBusinessId: widget.payload.oboBusinessId,
              description: widget.payload.description,
            );
        success = txId != null;
        if (!success) failureReason = 'no_transaction_id';
      }

      if (!mounted) return;

      if (success) {
        Navigator.of(context).pop(true);

        Navigator.of(context, rootNavigator: true)
            .popUntil((route) => route.isFirst);

        if (context.mounted) {
          showAppDialog(
            context: context,
            title: 'Pago exitoso',
            description:
                'Tu pago de \$${(widget.payload.amountCents / 100).toStringAsFixed(2)} fue procesado correctamente.',
            icon: HugeIcons.strokeRoundedCheckmarkCircle01,
          );
        }
      } else {
        setState(() => _isProcessing = false);
        // The backend returned a falsy result without raising — most likely
        // the charge was rejected silently. Surface a real dialog so the
        // user knows what happened instead of staring at a spinner that
        // just stops.
        await _showFailureDialog(_friendlyMessageFor(failureReason));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isProcessing = false);
      await _showFailureDialog(_friendlyMessageFor(e.toString()));
    }
  }

  /// Maps a raw Stripe / backend error blob into a plain-Spanish reason
  /// the user can act on. Catches the cases that actually happen in
  /// production: insufficient funds, expired card, generic decline,
  /// network / 4xx, fraud blocks.
  String _friendlyMessageFor(String? raw) {
    final msg = (raw ?? '').toLowerCase();
    if (msg.contains('insufficient_funds') ||
        msg.contains('insufficient funds') ||
        msg.contains('not enough') ||
        msg.contains('fondos')) {
      return 'Fondos insuficientes en la tarjeta seleccionada. Prueba con otro método de pago.';
    }
    if (msg.contains('expired_card') || msg.contains('expired')) {
      return 'La tarjeta ha expirado. Agrega una nueva o usa otra.';
    }
    if (msg.contains('incorrect_cvc') || msg.contains('cvc')) {
      return 'El código CVC de la tarjeta es incorrecto.';
    }
    if (msg.contains('card_declined') ||
        msg.contains('declined') ||
        msg.contains('do_not_honor')) {
      return 'La tarjeta fue rechazada por el banco. Prueba con otro método.';
    }
    if (msg.contains('processing_error')) {
      return 'Error de procesamiento. Intenta de nuevo en un momento.';
    }
    if (msg.contains('authentication_required') ||
        msg.contains('3d secure') ||
        msg.contains('3ds')) {
      return 'Tu banco requiere autenticación adicional. Intenta nuevamente.';
    }
    if (msg.contains('socketexception') ||
        msg.contains('timeout') ||
        msg.contains('network')) {
      return 'Sin conexión. Verifica tu internet e intenta de nuevo.';
    }
    if (msg.contains('no_transaction_id')) {
      return 'El pago no pudo completarse. Verifica tu método de pago e intenta de nuevo.';
    }
    if (msg.isEmpty || msg == 'declined') {
      return 'No pudimos procesar el pago. Intenta con otra tarjeta.';
    }
    // Fallback: still show something tangible, not the raw stack trace.
    return 'No pudimos procesar el pago. Verifica tu tarjeta o intenta más tarde.';
  }

  Future<void> _showFailureDialog(String description) async {
    if (!mounted) return;
    await showAppDialog(
      context: context,
      title: 'Pago no completado',
      description: description,
      icon: HugeIcons.strokeRoundedAlert01,
      destructive: true,
    );
  }

  Future<void> _addPaymentMethod() async {
    setState(() => _isProcessing = true);

    try {
      final profile = ref.read(profileProvider).value;
      if (profile == null) throw Exception('User not authenticated');

      final clientId = profile.id;
      final service = ref.read(walletServiceProvider);
      final activeBusiness = ref.read(activeBusinessProvider);

      String customerId;

      if (activeBusiness != null) {
        // Business account — use customer_id from business profile
        final bizProfile =
            ref.read(businessProvider).value?.businessProfile;
        final bizCustomerId = bizProfile?['customer_id']?.toString();
        if (bizCustomerId == null || bizCustomerId.isEmpty) {
          throw Exception('Business customer_id not available');
        }
        customerId = bizCustomerId;
      } else {
        // Client account — use stripe_id
        var stripeId = profile.stripeId;
        if (stripeId == null || stripeId.isEmpty) {
          final name = '${profile.firstName} ${profile.lastName}'.trim();
          stripeId = await service.createStripeCustomer(
            name: name.isNotEmpty ? name : 'Client $clientId',
            email: profile.email,
          );
          await service.updateClientStripeId(
            clientId: clientId,
            stripeCustomerId: stripeId,
          );
          await ref.read(profileProvider.notifier).refresh();
        }
        customerId = stripeId;
      }

      final url = await service.getPaymentSetupUrl(
        clientId: clientId,
        stripeCustomerId: customerId,
        businessId: activeBusiness?.id,
      );

      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }

      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  // Greg subscription variant colors
  static const _gregDeep = CkColors.info700;
  static const _gregBlue = CkColors.info500;
  static const _gregCyan = CkColors.info500;
  static const _gregBg = CkColors.neutral900;
  static const _gregGradient = LinearGradient(
    colors: [_gregDeep, _gregBlue, _gregCyan],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  bool get _isGreg => widget.variant == 'subscription_greg';

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final p = widget.payload;
    final amount = p.amountCents / 100;
    final hasSelection = _selectedMethodId != null;
    final hasMethods = widget.paymentMethods.isNotEmpty;

    // Theme-dependent colors
    final accentColor = _isGreg ? _gregCyan : CkColors.primary500;
    final dialogBg = _isGreg
        ? _gregBg
        : (isDark ? CkBnk.bnk2 : CkColors.neutral0);
    final cardBg = _isGreg
        ? CkColors.neutral0.withOpacity(0.06)
        : (isDark ? CkBnk.bnk1 : CkColors.neutral100);
    final breakdownBg = _isGreg
        ? CkColors.neutral0.withOpacity(0.06)
        : (isDark ? CkColors.neutral0.withOpacity(0.05) : CkColors.neutral100);
    final textPrimary = _isGreg
        ? CkColors.neutral0
        : (isDark ? CkColors.neutral0 : CkColors.black87);
    final textSecondary = _isGreg
        ? CkColors.white54
        : (isDark ? CkColors.white54 : CkColors.black45);
    final textMuted = _isGreg
        ? CkColors.white70
        : (isDark ? CkColors.white70 : CkColors.black54);
    final borderDefault = _isGreg
        ? CkColors.neutral0.withOpacity(0.08)
        : (isDark ? CkColors.neutral0.withOpacity(0.07) : CkColors.neutral1000.withOpacity(0.05));

    // Button label
    final buttonLabel = _isGreg
        ? 'Confirm \$${amount.toStringAsFixed(0)}/mo'
        : 'Pay \$${amount.toStringAsFixed(2)}';

    return Dialog(
      backgroundColor: dialogBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _isGreg ? 'Subscribe' : 'Payment',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: textPrimary,
                  ),
                ),
                IconButton(
                  onPressed: _isProcessing
                      ? null
                      : () => Navigator.pop(context),
                  icon: Icon(HugeIcons.strokeRoundedCancel01,
                      color: _isGreg ? CkColors.white54 : null),
                  iconSize: 20,
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Price breakdown
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: breakdownBg,
                borderRadius: BorderRadius.circular(14),
                border: _isGreg
                    ? Border.all(color: CkColors.neutral0.withOpacity(0.08))
                    : null,
              ),
              child: Column(
                children: [
                  _breakdownRow('Plan', p.serviceName, textSecondary, textPrimary),
                  if (!_isGreg) ...[
                    const SizedBox(height: 8),
                    _breakdownRow(
                      'Date',
                      DateFormat('MMM d, yyyy').format(p.date),
                      textSecondary,
                      textPrimary,
                    ),
                    const SizedBox(height: 8),
                    _breakdownRow(
                      'Duration',
                      '${p.durationMinutes} min',
                      textSecondary,
                      textPrimary,
                    ),
                  ],
                  Divider(
                    height: 24,
                    color: _isGreg ? CkColors.neutral0.withOpacity(0.1) : null,
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _isGreg ? 'Monthly' : 'Total',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: textPrimary,
                        ),
                      ),
                      Text(
                        _isGreg
                            ? '\$${amount.toStringAsFixed(0)}/mo'
                            : '\$${amount.toStringAsFixed(2)}',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: accentColor,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Payment method section
            Text(
              hasMethods ? 'Select payment method' : 'No payment methods',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: textMuted,
              ),
            ),
            const SizedBox(height: 12),

            if (hasMethods) ...[
              // Single dropdown-style tile. Tapping it shows the picker so
              // the dialog never overflows when the user has more than 4-5
              // saved cards (which used to spill 80+px past the bottom edge
              // and crash with an "Bottom overflowed by 82 pixels" warning).
              _buildMethodDropdown(
                cardBg: cardBg,
                accentColor: accentColor,
                borderDefault: borderDefault,
                textPrimary: textPrimary,
                textMuted: textMuted,
                isDark: isDark,
              ),
              const SizedBox(height: 20),

              // Pay / Confirm button
              SizedBox(
                width: double.infinity,
                height: 52,
                child: AnimatedOpacity(
                  opacity: hasSelection ? 1.0 : 0.4,
                  duration: const Duration(milliseconds: 200),
                  child: _isGreg
                      ? DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: hasSelection && !_isProcessing
                                ? _gregGradient
                                : null,
                            color: hasSelection && !_isProcessing
                                ? null
                                : CkColors.neutral800,
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: hasSelection
                                ? [
                                    BoxShadow(
                                      color: _gregCyan.withOpacity(0.3),
                                      blurRadius: 16,
                                      offset: const Offset(0, 4),
                                    ),
                                  ]
                                : null,
                          ),
                          child: MaterialButton(
                            onPressed: hasSelection && !_isProcessing
                                ? _charge
                                : null,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: _isProcessing
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      color: CkColors.neutral0,
                                      strokeWidth: 2.5,
                                    ),
                                  )
                                : Text(
                                    buttonLabel,
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                      color: CkColors.neutral0,
                                    ),
                                  ),
                          ),
                        )
                      : ElevatedButton(
                          onPressed:
                              hasSelection && !_isProcessing ? _charge : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: CkColors.primary500,
                            foregroundColor: CkColors.neutral0,
                            disabledBackgroundColor: isDark
                                ? CkBnk.bnk2
                                : CkColors.neutral300,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            elevation: 0,
                          ),
                          child: _isProcessing
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    color: CkColors.neutral0,
                                    strokeWidth: 2.5,
                                  ),
                                )
                              : Text(
                                  buttonLabel,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                        ),
                ),
              ),
            ] else ...[
              // Empty state — add payment method
              Center(
                child: Column(
                  children: [
                    Icon(
                      HugeIcons.strokeRoundedCreditCard,
                      size: 48,
                      color: _isGreg ? CkColors.white24 : (isDark ? CkColors.white24 : CkColors.neutral400),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Add a payment method to continue',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 13,
                        color: _isGreg ? CkColors.white38 : (isDark ? CkColors.white38 : CkColors.black38),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton.icon(
                        onPressed: _isProcessing ? null : _addPaymentMethod,
                        icon: _isProcessing
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  color: CkColors.neutral0,
                                  strokeWidth: 2.5,
                                ),
                              )
                            : const Icon(HugeIcons.strokeRoundedAdd01),
                        label: Text(
                          'Add payment method',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _isGreg ? _gregBlue : CkColors.primary500,
                          foregroundColor: CkColors.neutral0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 0,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Compact, single-row dropdown showing the currently-selected method.
  /// Tapping it opens a bottom sheet with the full list — keeps the dialog
  /// at a fixed height regardless of how many cards the user has saved.
  Widget _buildMethodDropdown({
    required Color cardBg,
    required Color accentColor,
    required Color borderDefault,
    required Color textPrimary,
    required Color textMuted,
    required bool isDark,
  }) {
    Map<String, dynamic>? selected;
    if (_selectedMethodId != null) {
      for (final m in widget.paymentMethods) {
        if ((m['id'] as num).toInt() == _selectedMethodId) {
          selected = m;
          break;
        }
      }
    }

    final brand = (selected?['brand'] ?? 'CARD').toString().toUpperCase();
    final last4 = (selected?['last4'] ?? '••••').toString();
    final label = selected != null
        ? '$brand •••• $last4'
        : 'Choose a card';

    return GestureDetector(
      onTap: _isProcessing ? null : () => _openMethodPicker(
            cardBg: cardBg,
            accentColor: accentColor,
            borderDefault: borderDefault,
            textPrimary: textPrimary,
            textMuted: textMuted,
            isDark: isDark,
          ),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected != null ? accentColor : borderDefault,
            width: selected != null ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              HugeIcons.strokeRoundedCreditCard,
              color: selected != null ? accentColor : CkColors.neutral500,
              size: 22,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: textPrimary,
                ),
              ),
            ),
            Icon(
              HugeIcons.strokeRoundedArrowDown01,
              color: textMuted,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openMethodPicker({
    required Color cardBg,
    required Color accentColor,
    required Color borderDefault,
    required Color textPrimary,
    required Color textMuted,
    required bool isDark,
  }) async {
    final sheetBg = _isGreg
        ? _gregBg
        : (isDark ? CkBnk.bnk2 : CkColors.neutral0);

    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: sheetBg,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            // Cap the sheet at 60% of the viewport so the list scrolls
            // when the user has many cards instead of pushing content
            // off-screen.
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(sheetCtx).size.height * 0.6,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Drag handle
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: textMuted.withOpacity(0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Text(
                    'Select payment method',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: widget.paymentMethods.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        final m = widget.paymentMethods[i];
                        final id = (m['id'] as num).toInt();
                        final brand =
                            (m['brand'] ?? 'CARD').toString().toUpperCase();
                        final last4 = (m['last4'] ?? '••••').toString();
                        final isSelected = _selectedMethodId == id;

                        return GestureDetector(
                          onTap: () => Navigator.pop(sheetCtx, id),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSelected
                                    ? accentColor
                                    : borderDefault,
                                width: isSelected ? 2 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  HugeIcons.strokeRoundedCreditCard,
                                  color: isSelected
                                      ? accentColor
                                      : CkColors.neutral500,
                                  size: 22,
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Text(
                                    '$brand •••• $last4',
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: textPrimary,
                                    ),
                                  ),
                                ),
                                if (isSelected)
                                  Icon(
                                    HugeIcons.strokeRoundedCheckmarkCircle01,
                                    color: accentColor,
                                    size: 22,
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (picked != null && mounted) {
      setState(() => _selectedMethodId = picked);
    }
  }

  Widget _breakdownRow(String label, String value, Color labelColor, Color valueColor) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: labelColor),
        ),
        Text(
          value,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: valueColor,
          ),
        ),
      ],
    );
  }
}
