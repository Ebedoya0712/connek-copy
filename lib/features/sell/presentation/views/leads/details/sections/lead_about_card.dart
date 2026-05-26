import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/features/leads/models/lead_model.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/features/buy/presentation/sheets/make_offer_sheet.dart';
import 'package:connek_frontend/features/search/models/job_request_search_item.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class LeadAboutCard extends ConsumerWidget {
  final Lead lead;
  final Map<String, dynamic>? service;
  final bool hideQuoteButton;

  const LeadAboutCard({
    super.key,
    required this.lead,
    this.service,
    this.hideQuoteButton = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final t = ref.watch(translationProvider).value ?? {};

    // Resolve service
    Map<String, dynamic>? resolvedService = service;
    if (resolvedService == null) {
      final businessData = ref.watch(businessProvider).value;
      if (businessData != null) {
        try {
          resolvedService = businessData.services.firstWhere(
            (s) => s['id'] == lead.serviceId,
            orElse: () => {},
          );
          if (resolvedService.isEmpty) resolvedService = null;
        } catch (_) {}
      }
    }

    final serviceName = resolvedService?['name'] ??
        (t['lead_label_service'] ?? 'Service');
    String servicePrice = '\$--';
    if (resolvedService?['price_cents'] != null) {
      final price = (resolvedService!['price_cents'] as int) / 100.0;
      servicePrice = '\$${price.toStringAsFixed(2)}';
    }

    String? serviceImage = resolvedService?['profile_image'] as String?;
    if (serviceImage != null && !serviceImage.startsWith('http')) {
      serviceImage =
          'https://bzndcfewyihbytjpitil.supabase.co/storage/v1/object/public/business/$serviceImage';
    }

    final amount = (lead.requestBudgetMax ?? 0) / 100.0;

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
            t['lead_section_about'] ?? 'Request Details',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: AppTypography.textXl,
              fontWeight: AppTypography.bold,
              color: AppColors.primary(context),
            ),
          ),
          const SizedBox(height: AppSpacing.px16),

          // ── Service card ──────────────────────────────────────────
          if (resolvedService != null)
            GestureDetector(
              onTap: () => context.push(
                '/business/create-service',
                extra: resolvedService,
              ),
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.px12),
                decoration: BoxDecoration(
                  color: isDark
                      ? CkColors.neutral0.withValues(alpha: 0.04)
                      : CkColors.neutral1000.withValues(alpha: 0.02),
                  borderRadius: AppRadius.cardAll,
                  border: Border.all(
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.06)
                        : CkColors.neutral1000.withValues(alpha: 0.04),
                  ),
                ),
                child: Row(
                  children: [
                    // Service image
                    Container(
                      width: 56,
                      height: 44,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        color: isDark
                            ? CkColors.neutral700
                            : CkColors.neutral200,
                        image: serviceImage != null
                            ? DecorationImage(
                                image: NetworkImage(serviceImage),
                                fit: BoxFit.cover,
                              )
                            : null,
                      ),
                      child: serviceImage == null
                          ? Icon(
                              HugeIcons.strokeRoundedBrain01,
                              size: 20,
                              color: AppColors.muted(context),
                            )
                          : null,
                    ),
                    const SizedBox(width: AppSpacing.px12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            serviceName,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: AppTypography.textMd,
                              fontWeight: AppTypography.semibold,
                              color: AppColors.primary(context),
                            ),
                          ),
                          Text(
                            servicePrice,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: AppTypography.textSm,
                              color: CkColors.success500,
                              fontWeight: AppTypography.medium,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      HugeIcons.strokeRoundedArrowRight01,
                      size: 20,
                      color: AppColors.muted(context),
                    ),
                  ],
                ),
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(AppSpacing.px12),
              decoration: BoxDecoration(
                color: CkColors.warning500.withValues(alpha: 0.06),
                borderRadius: AppRadius.cardAll,
              ),
              child: Row(
                children: [
                  Icon(
                    HugeIcons.strokeRoundedInformationCircle,
                    size: 16,
                    color: CkColors.warning500,
                  ),
                  const SizedBox(width: AppSpacing.px8),
                  Text(
                    t['lead_error_no_service'] ?? 'No service info available',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: AppTypography.textSm,
                      color: AppColors.muted(context),
                    ),
                  ),
                ],
              ),
            ),

          const SizedBox(height: AppSpacing.px16),

          // ── Request message ───────────────────────────────────────
          Text(
            t['lead_label_message'] ?? 'Message',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: AppTypography.textSm,
              fontWeight: AppTypography.medium,
              color: AppColors.muted(context),
            ),
          ),
          const SizedBox(height: AppSpacing.px4),
          Text(
            lead.requestDescription.isNotEmpty
                ? lead.requestDescription
                : (t['lead_no_description'] ?? 'No description.'),
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: AppTypography.textBase,
              color: AppColors.primary(context),
              height: AppTypography.leadingRelaxed,
            ),
          ),

          // ── Budget ────────────────────────────────────────────────
          if (amount > 0) ...[
            const SizedBox(height: AppSpacing.px16),
            Row(
              children: [
                Text(
                  t['lead_label_budget'] ?? 'Budget',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: AppTypography.textSm,
                    fontWeight: AppTypography.medium,
                    color: AppColors.muted(context),
                  ),
                ),
                const SizedBox(width: AppSpacing.px8),
                Text(
                  '\$${amount.toStringAsFixed(0)}',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: AppTypography.textMd,
                    fontWeight: AppTypography.bold,
                    color: CkColors.success500,
                  ),
                ),
              ],
            ),
          ],

          // ── Quote button ──────────────────────────────────────────
          if (!hideQuoteButton) ...[
            const SizedBox(height: AppSpacing.px20),
            _QuoteButton(
              label: t['lead_action_quote'] ?? 'Send Quote',
              isDark: isDark,
              onTap: () {
                final job = JobRequestSearchItem(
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
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  useRootNavigator: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => MakeOfferSheet(job: job),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

}

// ── Quote button ─────────────────────────────────────────────────────────────

class _QuoteButton extends StatefulWidget {
  final String label;
  final bool isDark;
  final VoidCallback onTap;
  const _QuoteButton({
    required this.label,
    required this.isDark,
    required this.onTap,
  });
  @override
  State<_QuoteButton> createState() => _QuoteButtonState();
}

class _QuoteButtonState extends State<_QuoteButton> {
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
        curve: AppCurves.standard,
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
