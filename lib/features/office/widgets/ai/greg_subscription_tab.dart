import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/locale_provider.dart';
import 'greg_page.dart';
import 'greg_components.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class GregSubscriptionTab extends ConsumerStatefulWidget {
  final bool isSubscriptionActive;
  final bool cancelAtPeriodEnd;
  final String? nextBillingDate;
  final String? subscriptionPlan;
  final double subscriptionPrice;
  final String subscriptionCurrency;
  final String? subscriptionCancelsOn;
  final bool isSubscriptionLoading;
  final VoidCallback onConfirmCancel;
  final ValueChanged<String> onActivateSubscription;
  final VoidCallback? onResumeSubscription;

  const GregSubscriptionTab({
    super.key,
    required this.isSubscriptionActive,
    required this.cancelAtPeriodEnd,
    required this.nextBillingDate,
    this.subscriptionCancelsOn,
    required this.subscriptionPlan,
    required this.subscriptionPrice,
    required this.subscriptionCurrency,
    required this.isSubscriptionLoading,
    required this.onConfirmCancel,
    required this.onActivateSubscription,
    this.onResumeSubscription,
  });

  @override
  ConsumerState<GregSubscriptionTab> createState() => _GregSubscriptionTabState();
}

class _GregSubscriptionTabState extends ConsumerState<GregSubscriptionTab> {
  String _formatDate(String? raw) {
    if (raw == null) return 'N/A';
    try {
      return DateFormat('dd MMM yyyy', 'es').format(DateTime.parse(raw));
    } catch (_) {
      return raw;
    }
  }

  String _formatPrice() {
    final price =
        widget.subscriptionPrice == 0 ? 100.0 : widget.subscriptionPrice;
    return '${price.toStringAsFixed(2)} ${widget.subscriptionCurrency}';
  }

  String _planLabel(Map<String, String> t) {
    if (widget.subscriptionPlan == null || widget.subscriptionPlan!.isEmpty) {
      return 'Greg ${t['greg_sub_monthly_plan'] ?? 'Monthly Plan'}';
    }
    return widget.subscriptionPlan!;
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translationProvider).value ?? {};

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
      children: [
        if (widget.isSubscriptionActive)
          _ActiveSubscriptionCard(
            t: t,
            planLabel: _planLabel(t),
            priceLabel: _formatPrice(),
            nextBillingDate: widget.nextBillingDate != null
                ? _formatDate(widget.nextBillingDate)
                : null,
            subscriptionCancelsOn: widget.subscriptionCancelsOn != null
                ? _formatDate(widget.subscriptionCancelsOn)
                : null,
            isLoading: widget.isSubscriptionLoading,
            onCancel: widget.onConfirmCancel,
            onResume: widget.onResumeSubscription,
          )
        else
          _PricingSection(
            t: t,
            isLoading: widget.isSubscriptionLoading,
            onActivate: widget.onActivateSubscription,
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Active subscription state
// ─────────────────────────────────────────────────────────────────────────────

class _ActiveSubscriptionCard extends StatelessWidget {
  final Map<String, String> t;
  final String planLabel;
  final String priceLabel;
  final String? nextBillingDate;
  final String? subscriptionCancelsOn;
  final bool isLoading;
  final VoidCallback onCancel;
  final VoidCallback? onResume;

  const _ActiveSubscriptionCard({
    required this.t,
    required this.planLabel,
    required this.priceLabel,
    this.nextBillingDate,
    this.subscriptionCancelsOn,
    required this.isLoading,
    required this.onCancel,
    this.onResume,
  });

  @override
  Widget build(BuildContext context) {
    return GregCard(
      title: t['greg_sub_active_title'] ?? 'Active Subscription',
      icon: HugeIcons.strokeRoundedCreditCard,
      iconColor: kGregCyan,
      children: [
        GregDarkInfoRow(
            label: t['greg_sub_plan'] ?? 'Plan', value: planLabel),
        const SizedBox(height: 10),
        GregDarkInfoRow(
            label: t['greg_sub_cost'] ?? 'Cost',
            value: priceLabel),
        const SizedBox(height: 10),
        GregDarkInfoRow(
          label: t['greg_sub_status'] ?? 'Status',
          value: t['greg_sub_status_active'] ?? 'Active',
          valueColor: CkColors.success400,
          icon: HugeIcons.strokeRoundedCheckmarkCircle01,
        ),

        // Next billing date — only when subscription will renew
        if (nextBillingDate != null) ...[
          const SizedBox(height: 10),
          GregDarkInfoRow(
              label: t['greg_sub_next_billing'] ?? 'Next billing',
              value: nextBillingDate!),
        ],

        // Pending cancellation — amber warning + resume button
        if (subscriptionCancelsOn != null) ...[
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: CkColors.warning500.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: CkColors.warning500.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                const Icon(HugeIcons.strokeRoundedInformationCircle,
                    color: CkColors.warning500, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    (t['greg_sub_cancel_scheduled'] ??
                            'Your subscription will be cancelled on {date}.')
                        .replaceAll('{date}', subscriptionCancelsOn!),
                    style: const TextStyle(
                        color: CkColors.warning500, fontSize: 13, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: isLoading ? null : onResume,
              icon: isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          color: CkColors.neutral0, strokeWidth: 2),
                    )
                  : const Icon(HugeIcons.strokeRoundedRefresh, size: 18),
              label: Text(
                t['greg_sub_resume_btn'] ?? 'Resume subscription',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: kGregCyan.withValues(alpha: 0.15),
                foregroundColor: kGregCyan,
                side: const BorderSide(color: kGregCyan),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
            ),
          ),
        ],

        // Cancel button — only when not already pending cancellation
        if (subscriptionCancelsOn == null) ...[
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: isLoading ? null : onCancel,
              style: ElevatedButton.styleFrom(
                backgroundColor: CkColors.error500.withValues(alpha: 0.12),
                foregroundColor: Colors.redAccent,
                side: const BorderSide(color: CkColors.error500),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
              child: isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          color: Colors.redAccent, strokeWidth: 2),
                    )
                  : Text(t['greg_sub_cancel_btn'] ?? 'Cancel subscription',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 15)),
            ),
          ),
        ],
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// No subscription — pricing cards
// ─────────────────────────────────────────────────────────────────────────────

class _PricingSection extends StatefulWidget {
  final Map<String, String> t;
  final bool isLoading;
  final ValueChanged<String> onActivate;

  const _PricingSection({
    required this.t,
    required this.isLoading,
    required this.onActivate,
  });

  @override
  State<_PricingSection> createState() => _PricingSectionState();
}

class _PricingSectionState extends State<_PricingSection> {
  bool _yearly = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final perMonth = t['greg_sub_per_month'] ?? '/mo';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t['greg_sub_choose_plan'] ?? 'Choose your plan',
          style: const TextStyle(
            color: CkColors.neutral0,
            fontSize: 20,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          t['greg_sub_choose_subtitle'] ??
              "Unlock Greg's full potential for your business.",
          style: TextStyle(
            color: CkColors.neutral0.withValues(alpha: 0.5),
            fontSize: 13,
            height: 1.4,
          ),
        ),

        const SizedBox(height: 20),

        // Billing toggle
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: CkColors.neutral0.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.08)),
          ),
          child: Row(
            children: [
              Expanded(
                child: _ToggleButton(
                  label: t['greg_sub_monthly'] ?? 'Monthly',
                  isSelected: !_yearly,
                  onTap: () => setState(() => _yearly = false),
                ),
              ),
              Expanded(
                child: _ToggleButton(
                  label: t['greg_sub_yearly'] ?? 'Yearly',
                  badge: '-50%',
                  isSelected: _yearly,
                  onTap: () => setState(() => _yearly = true),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        // Pricing card
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          child: _PricingCard(
            key: ValueKey(_yearly),
            planName: _yearly
                ? (t['greg_sub_yearly_plan'] ?? 'Yearly Plan')
                : (t['greg_sub_monthly_plan'] ?? 'Monthly Plan'),
            price: _yearly ? 50 : 100,
            period: perMonth,
            billedLabel: _yearly
                ? (t['greg_sub_billed_yearly'] ?? 'Billed \$600/year')
                    .replaceAll('{price}', '\$600')
                : null,
            savingsLabel: _yearly
                ? (t['greg_sub_save_yearly'] ?? 'Save \$600 per year')
                    .replaceAll('{price}', '\$600')
                : null,
            features: [
              t['greg_sub_feature_ai'] ?? '24/7 AI assistant',
              t['greg_sub_feature_unlimited'] ?? 'Unlimited client responses',
              t['greg_sub_feature_bookings'] ?? 'Appointment & booking management',
              t['greg_sub_feature_reports'] ?? 'Reports & analytics',
              t['greg_sub_feature_support'] ?? 'Priority support',
            ],
            ctaLabel: t['greg_sub_cta'] ?? 'Get started',
            isLoading: widget.isLoading,
            onActivate: () =>
                widget.onActivate(_yearly ? 'yearly' : 'monthly'),
            highlighted: _yearly,
          ),
        ),

        const SizedBox(height: 16),

        // Trust footer
        Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(HugeIcons.strokeRoundedSecurityCheck,
                  size: 14, color: CkColors.neutral0.withValues(alpha: 0.35)),
              const SizedBox(width: 6),
              Text(
                t['greg_sub_cancel_anytime'] ?? 'Cancel anytime',
                style: TextStyle(
                  color: CkColors.neutral0.withValues(alpha: 0.35),
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─── Toggle button ────────────────────────────────────────────────────────────

class _ToggleButton extends StatelessWidget {
  final String label;
  final String? badge;
  final bool isSelected;
  final VoidCallback onTap;

  const _ToggleButton({
    required this.label,
    this.badge,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          gradient: isSelected ? kGregGradient : null,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: TextStyle(
                color: isSelected ? CkColors.neutral0 : CkColors.white54,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isSelected
                      ? CkColors.neutral0.withValues(alpha: 0.2)
                      : CkColors.success400.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  badge!,
                  style: TextStyle(
                    color: isSelected ? CkColors.neutral0 : CkColors.success400,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─── Pricing card ─────────────────────────────────────────────────────────────

class _PricingCard extends StatelessWidget {
  final String planName;
  final int price;
  final String period;
  final String? billedLabel;
  final String? savingsLabel;
  final List<String> features;
  final String ctaLabel;
  final bool isLoading;
  final VoidCallback onActivate;
  final bool highlighted;

  const _PricingCard({
    super.key,
    required this.planName,
    required this.price,
    required this.period,
    this.billedLabel,
    this.savingsLabel,
    required this.features,
    required this.ctaLabel,
    required this.isLoading,
    required this.onActivate,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: CkBnk.bnk1,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: highlighted
              ? kGregCyan.withValues(alpha: 0.4)
              : CkColors.neutral0.withValues(alpha: 0.07),
          width: highlighted ? 1.5 : 1,
        ),
        boxShadow: highlighted
            ? [
                BoxShadow(
                  color: kGregCyan.withValues(alpha: 0.1),
                  blurRadius: 24,
                  spreadRadius: 0,
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Plan name + savings badge
          Row(
            children: [
              Text(
                planName,
                style: const TextStyle(
                  color: CkColors.white70,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (savingsLabel != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: CkColors.success400.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                        color:
                            CkColors.success400.withValues(alpha: 0.25)),
                  ),
                  child: Text(
                    savingsLabel!,
                    style: const TextStyle(
                      color: CkColors.success400,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),

          const SizedBox(height: 16),

          // Price
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              ShaderMask(
                shaderCallback: (b) => kGregGradient.createShader(b),
                child: Text(
                  '\$$price',
                  style: const TextStyle(
                    color: CkColors.neutral0,
                    fontSize: 44,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -2,
                    height: 1,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  period,
                  style: TextStyle(
                    color: CkColors.neutral0.withValues(alpha: 0.45),
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),

          if (billedLabel != null) ...[
            const SizedBox(height: 4),
            Text(
              billedLabel!,
              style: TextStyle(
                color: CkColors.neutral0.withValues(alpha: 0.35),
                fontSize: 12,
              ),
            ),
          ],

          const SizedBox(height: 24),

          Container(
            height: 1,
            color: CkColors.neutral0.withValues(alpha: 0.07),
          ),

          const SizedBox(height: 20),

          // Features
          ...features.map((f) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: kGregCyan.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(
                        HugeIcons.strokeRoundedCheckmarkSquare02,
                        size: 12,
                        color: kGregCyan,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        f,
                        style: const TextStyle(
                          color: CkColors.white70,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              )),

          const SizedBox(height: 12),

          // CTA
          GestureDetector(
            onTap: isLoading ? null : onActivate,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: 52,
              decoration: BoxDecoration(
                gradient: kGregGradient,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: kGregCyan.withValues(alpha: 0.3),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Center(
                child: isLoading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            color: CkColors.neutral0, strokeWidth: 2),
                      )
                    : Text(
                        ctaLabel,
                        style: const TextStyle(
                          color: CkColors.neutral0,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
