import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/confirm_dialog.dart';
import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/features/leads/models/lead_model.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/features/sell/presentation/views/sales/business_proposal_details_sheet.dart';
import 'package:connek_frontend/features/buy/presentation/sheets/make_offer_sheet.dart';
import 'package:connek_frontend/features/search/models/job_request_search_item.dart';
import 'package:connek_frontend/features/booking/providers/booking_provider.dart';
import 'package:connek_frontend/features/booking/widgets/booking_details_sheet.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class LeadFinancials extends ConsumerWidget {
  final Lead lead;
  final List<Map<String, dynamic>> fullQuotes;

  const LeadFinancials({
    super.key,
    required this.lead,
    this.fullQuotes = const [],
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final t = ref.watch(translationProvider).value ?? {};

    // Use fullQuotes if available, otherwise fall back to businessProvider
    List<Map<String, dynamic>> quotes;
    if (fullQuotes.isNotEmpty) {
      quotes = List.from(fullQuotes);
    } else {
      final businessData = ref.watch(businessProvider).value;
      quotes =
          businessData?.quotes.where((q) {
            final qLeadId = q['lead_id'];
            final qLeads = q['leads'];
            final nestedLeadId = qLeads is Map ? qLeads['id'] : null;
            return qLeadId == lead.id || nestedLeadId == lead.id;
          }).toList() ??
          [];
    }

    quotes.sort((a, b) {
      final dateA =
          DateTime.tryParse(a['created_at']?.toString() ?? '') ??
          DateTime(2000);
      final dateB =
          DateTime.tryParse(b['created_at']?.toString() ?? '') ??
          DateTime(2000);
      return dateB.compareTo(dateA);
    });

    return Container(
      padding: const EdgeInsets.all(AppSpacing.px20),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: AppRadius.cardAll,
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.06)
              : CkColors.neutral1000.withValues(alpha: 0.04),
        ),
        boxShadow: AppShadows.card(isDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Section title ─────────────────────────────────────────
          Text(
            t['lead_financials_title'] ?? 'Financial Activity',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: AppTypography.textXl,
              fontWeight: AppTypography.bold,
              color: AppColors.primary(context),
            ),
          ),
          const SizedBox(height: AppSpacing.px16),

          // ── Status rows ───────────────────────────────────────────
          if (lead.bookingId != null)
            _BookingRow(
              bookingId: lead.bookingId!.toString(),
              isDark: isDark,
              t: t,
            )
          else
            _StatusRow(
              label: t['lead_financials_booking'] ?? 'Booking',
              value: lead.bookingMade
                  ? (t['lead_financials_booked'] ?? 'Booked')
                  : (t['lead_financials_pending'] ?? 'Pending'),
              isPositive: lead.bookingMade,
              isDark: isDark,
            ),
          const SizedBox(height: AppSpacing.px10),
          _StatusRow(
            label: t['lead_financials_payment'] ?? 'Payment',
            value: lead.paymentMade
                ? (t['lead_financials_paid'] ?? 'Paid')
                : (t['lead_financials_pending'] ?? 'Pending'),
            isPositive: lead.paymentMade,
            isDark: isDark,
          ),

          // ── Register payment ──────────────────────────────────────
          if (!lead.paymentMade) ...[
            const SizedBox(height: AppSpacing.px16),
            _RegisterPaymentButton(
              isDark: isDark,
              label: t['lead_financials_register_payment'] ?? 'Register Payment',
              onTap: () => _showPaymentDialog(context, ref, t),
            ),
          ],

          // ── Divider ───────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.px16),
            child: Divider(
              height: 1,
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.06)
                  : CkColors.neutral1000.withValues(alpha: 0.06),
            ),
          ),

          // ── Proposals ─────────────────────────────────────────────
          Text(
            t['lead_financials_proposals'] ?? 'Proposals',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: AppTypography.textLg,
              fontWeight: AppTypography.semibold,
              color: AppColors.primary(context),
            ),
          ),
          const SizedBox(height: AppSpacing.px12),

          if (quotes.isEmpty)
            Text(
              t['lead_financials_no_proposals'] ?? 'No proposals sent yet.',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: AppTypography.textSm,
                color: AppColors.muted(context),
              ),
            )
          else
            ...quotes.map((q) => _QuoteRow(
                  quote: q,
                  isDark: isDark,
                  t: t,
                  onTap: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (_) => BusinessProposalDetailsSheet(quote: q),
                    );
                  },
                )),

          // ── Send Quote button (when no active offer) ───────────────
          if (!_hasActiveOffer(quotes)) ...[
            const SizedBox(height: AppSpacing.px16),
            _SendQuoteButton(
              label: t['lead_action_quote'] ?? 'Send Quote',
              isDark: isDark,
              onTap: () {
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  useRootNavigator: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => MakeOfferSheet(job: _leadToJob(lead)),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  JobRequestSearchItem _leadToJob(Lead lead) {
    return JobRequestSearchItem(
      id: lead.requestId,
      title: lead.requestDescription,
      description: lead.requestDescription,
      status: lead.status,
      createdAt: lead.createdAt,
      budgetMinCents: lead.requestBudgetMin,
      budgetMaxCents: lead.requestBudgetMax,
      client: JobClient(
        id: lead.clientId,
        name: '${lead.clientFirstName} ${lead.clientLastName}'.trim(),
        profileImage: lead.clientImageUrl,
      ),
    );
  }

  bool _hasActiveOffer(List<Map<String, dynamic>> quotes) {
    if (quotes.isEmpty) return false;
    return quotes.any((q) {
      final status = (q['status'] ?? 'pending').toString().toLowerCase();
      return status != 'declined' && status != 'rejected';
    });
  }

  void _showPaymentDialog(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> t,
  ) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: t['lead_financials_register_payment_title'] ?? 'Register Payment',
      description: t['lead_financials_register_payment_desc'] ??
          'Confirm that you have received payment for this service? This will mark the lead as PAID.',
      confirmLabel: t['lead_financials_register_payment_confirm'] ?? 'Confirm Payment',
      destructive: false,
      icon: HugeIcons.strokeRoundedMoney01,
    );

    if (confirmed == true) {
      // Payment logic
    }
  }
}

// ── Sub-widgets ──────────────────────────────────────────────────────────────

class _StatusRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isPositive;
  final bool isDark;

  const _StatusRow({
    required this.label,
    required this.value,
    required this.isPositive,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final color = isPositive ? CkColors.success500 : CkColors.warning500;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: AppTypography.textBase,
            color: AppColors.muted(context),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.px10,
            vertical: AppSpacing.px4,
          ),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: AppRadius.fullAll,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isPositive
                    ? HugeIcons.strokeRoundedCheckmarkCircle01
                    : HugeIcons.strokeRoundedHourglass,
                size: 12,
                color: color,
              ),
              const SizedBox(width: AppSpacing.px4),
              Text(
                value,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: AppTypography.textXs,
                  fontWeight: AppTypography.bold,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RegisterPaymentButton extends StatefulWidget {
  final bool isDark;
  final String label;
  final VoidCallback onTap;
  const _RegisterPaymentButton({
    required this.isDark,
    required this.label,
    required this.onTap,
  });
  @override
  State<_RegisterPaymentButton> createState() => _RegisterPaymentButtonState();
}

class _RegisterPaymentButtonState extends State<_RegisterPaymentButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: AppDurations.fast,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.px12),
          decoration: BoxDecoration(
            color: CkColors.success500.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(
              color: CkColors.success500.withValues(alpha: 0.2),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                HugeIcons.strokeRoundedMoney01,
                size: 18,
                color: CkColors.success500,
              ),
              const SizedBox(width: AppSpacing.px6),
              Text(
                widget.label,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: AppTypography.textSm,
                  fontWeight: AppTypography.semibold,
                  color: CkColors.success500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SendQuoteButton extends StatefulWidget {
  final String label;
  final bool isDark;
  final VoidCallback onTap;
  const _SendQuoteButton({
    required this.label,
    required this.isDark,
    required this.onTap,
  });
  @override
  State<_SendQuoteButton> createState() => _SendQuoteButtonState();
}

class _SendQuoteButtonState extends State<_SendQuoteButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: AppDurations.fast,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.px14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [CkColors.primary500, CkColors.primary600],
            ),
            borderRadius: BorderRadius.circular(AppRadius.lg),
            boxShadow: [
              BoxShadow(
                color: CkColors.primary500.withValues(alpha: 0.3),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Center(
            child: Text(
              widget.label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: AppTypography.textMd,
                fontWeight: AppTypography.semibold,
                color: CkColors.neutral0,
                letterSpacing: AppTypography.trackingWide,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BookingRow extends ConsumerWidget {
  final String bookingId;
  final bool isDark;
  final Map<String, dynamic> t;

  const _BookingRow({
    required this.bookingId,
    required this.isDark,
    required this.t,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookingAsync = ref.watch(bookingDetailsProvider(bookingId));

    return bookingAsync.when(
      loading: () => _StatusRow(
        label: t['lead_financials_booking'] ?? 'Booking',
        value: '...',
        isPositive: false,
        isDark: isDark,
      ),
      error: (_, __) => _StatusRow(
        label: t['lead_financials_booking'] ?? 'Booking',
        value: t['lead_financials_booked'] ?? 'Booked',
        isPositive: true,
        isDark: isDark,
      ),
      data: (booking) {
        if (booking == null) {
          return _StatusRow(
            label: t['lead_financials_booking'] ?? 'Booking',
            value: t['lead_financials_pending'] ?? 'Pending',
            isPositive: false,
            isDark: isDark,
          );
        }

        final statusColor = booking.status.color;
        final statusLabel = booking.status.label;

        return GestureDetector(
          onTap: () => BookingDetailsSheet.show(context, bookingId, isBusinessView: true),
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.px12),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                color: statusColor.withValues(alpha: 0.15),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  HugeIcons.strokeRoundedCalendar03,
                  size: 16,
                  color: statusColor,
                ),
                const SizedBox(width: AppSpacing.px8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        booking.title.isNotEmpty
                            ? booking.title
                            : (t['lead_financials_booking'] ?? 'Booking'),
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: AppTypography.textSm,
                          fontWeight: AppTypography.semibold,
                          color: AppColors.primary(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$statusLabel · ${booking.timeRange}',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: AppTypography.textXs,
                          color: AppColors.muted(context),
                        ),
                      ),
                    ],
                  ),
                ),
                if (booking.price > 0)
                  Text(
                    '\$${booking.price.toStringAsFixed(2)}',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: AppTypography.textSm,
                      fontWeight: AppTypography.bold,
                      color: statusColor,
                    ),
                  ),
                const SizedBox(width: AppSpacing.px4),
                Icon(
                  HugeIcons.strokeRoundedArrowRight01,
                  size: 14,
                  color: AppColors.muted(context),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _QuoteRow extends StatelessWidget {
  final Map<String, dynamic> quote;
  final bool isDark;
  final Map<String, dynamic> t;
  final VoidCallback onTap;

  const _QuoteRow({
    required this.quote,
    required this.isDark,
    required this.t,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final status = (quote['status'] ?? 'pending').toString();
    final isAccepted = status == 'accepted' || status == 'paid';
    final isDeclined = status == 'declined' || status == 'rejected';

    Color statusColor;
    String statusLabel;
    if (isAccepted) {
      statusColor = CkColors.success500;
      statusLabel = t['proposal_status_accepted'] ?? 'ACCEPTED';
    } else if (isDeclined) {
      statusColor = CkColors.error500;
      statusLabel = t['proposal_status_declined'] ?? 'DECLINED';
    } else {
      statusColor = CkColors.warning500;
      statusLabel = t['proposal_status_pending'] ?? 'PENDING';
    }

    final amountCents =
        (quote['amount_cents'] ?? quote['amountCents'] ?? 0) as num;
    final amount = amountCents / 100.0;

    final description = quote['description'] as String? ?? '';

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: AppSpacing.px8),
        padding: const EdgeInsets.all(AppSpacing.px12),
        decoration: BoxDecoration(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.03)
              : CkColors.neutral1000.withValues(alpha: 0.02),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.06)
                : CkColors.neutral1000.withValues(alpha: 0.04),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top row: title + status
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${t['proposal_label'] ?? 'Proposal'} #${quote['id']}',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: AppTypography.textSm,
                    fontWeight: AppTypography.semibold,
                    color: AppColors.primary(context),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.px8,
                    vertical: AppSpacing.px4,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(AppRadius.xs),
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: AppTypography.textXxs,
                      fontWeight: AppTypography.bold,
                      color: statusColor,
                      letterSpacing: AppTypography.trackingWide,
                    ),
                  ),
                ),
              ],
            ),

            // Description (if available)
            if (description.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.px6),
              Text(
                description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: AppTypography.textXs,
                  color: AppColors.muted(context),
                  height: 1.3,
                ),
              ),
            ],

            // Bottom row: amount + tap hint
            const SizedBox(height: AppSpacing.px8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '\$${amount.toStringAsFixed(2)}',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: AppTypography.textMd,
                    fontWeight: AppTypography.bold,
                    color: CkColors.primary500,
                  ),
                ),
                Row(
                  children: [
                    Text(
                      t['proposal_view_details'] ?? 'View details',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: AppTypography.textXs,
                        color: AppColors.muted(context),
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      HugeIcons.strokeRoundedArrowRight01,
                      size: 14,
                      color: AppColors.muted(context),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
