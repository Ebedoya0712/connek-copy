import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/locale_provider.dart';
import '../../../../features/auth/providers/accounts_provider.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/ui/componentes/widgets/app_dialog.dart';
import '../../../search/models/job_request_search_item.dart';
import 'package:connek_frontend/features/sell/presentation/views/sales/business_proposal_details_sheet.dart';
import '../../services/client_requests_service.dart';
import '../../../../core/utils/display.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import '../../../../core/ui/componentes/widgets/file_display_widget.dart';
import 'details_sheet.dart';
import 'make_offer_sheet.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';
import 'package:connek_frontend/core/ui/animations/animations.dart';

class JobDetailsSheet extends ConsumerStatefulWidget {
  final JobRequestSearchItem job;

  const JobDetailsSheet({super.key, required this.job});

  @override
  ConsumerState<JobDetailsSheet> createState() => _JobDetailsSheetState();
}

class _JobDetailsSheetState extends ConsumerState<JobDetailsSheet> {
  List<Map<String, dynamic>> _matchingQuotes = [];
  bool _loadingQuotes = false;

  @override
  void initState() {
    super.initState();
    _fetchQuotesForRequest();
  }

  Future<void> _fetchQuotesForRequest() async {
    final activeBusiness = ref.read(activeBusinessProvider);
    if (activeBusiness == null) return;

    setState(() => _loadingQuotes = true);
    try {
      final service = ref.read(clientRequestsServiceProvider);
      final quotes = await service.fetchQuotesForRequest(
        widget.job.id,
        activeBusiness.id,
      );
      if (mounted && quotes.isNotEmpty) {
        setState(() => _matchingQuotes = quotes);
      }
    } finally {
      if (mounted) setState(() => _loadingQuotes = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final t = ref.watch(translationProvider).valueOrNull ?? const {};
    final job = widget.job;

    final title = job.title.trim().isEmpty ? 'Job' : job.title.trim();
    final clientName = job.displayName;
    final budgetText = _budgetLabel(job.budgetMinCents, job.budgetMaxCents, t);

    return DetailsSheet(
      body: CkPageEntry(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Badge
          AppBadge.neutral(t['job_detail_badge'] ?? 'Job Request'),
          const SizedBox(height: 16),

          // Title
          Text(
            title,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 28,
              fontWeight: FontWeight.bold,
              height: 1.2,
              color: theme.colorScheme.foreground,
            ),
          ),
          const SizedBox(height: 8),

          // Client / Business Name
          Row(
            children: [
              Icon(
                job.isOnBehalfOfBusiness
                    ? HugeIcons.strokeRoundedStore01
                    : HugeIcons.strokeRoundedUser,
                size: 16,
                color: CkColors.neutral500,
              ),
              const SizedBox(width: 8),
              Text(
                clientName,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 14,
                  color: CkColors.neutral600,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 24),

          // Description
          Text(
            t['job_detail_about'] ?? 'About the job',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.foreground,
            ),
          ),
          const SizedBox(height: 12),

          Text(
            job.description.isNotEmpty
                ? job.description
                : (t['job_detail_no_description'] ??
                    'No description available for this job.'),
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 15,
              height: 1.5,
              color: theme.colorScheme.mutedForeground,
            ),
          ),

          if (job.files.isNotEmpty) ...[
            const SizedBox(height: 16),
            FileDisplayWidget(urls: job.resolvedFileUrls),
          ],

          const SizedBox(height: 24),

          // Status & Posted date row
          Row(
            children: [
              _statusBadge(job.status),
              const SizedBox(width: 16),
              Icon(
                HugeIcons.strokeRoundedCalendar01,
                size: 16,
                color: CkColors.neutral500,
              ),
              const SizedBox(width: 6),
              Text(
                formatDisplayDate(job.createdAt, locale: ref.watch(localeProvider)),
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 13,
                  color: CkColors.neutral600,
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),

          // Budget info row
          Row(
            children: [
              Icon(
                HugeIcons.strokeRoundedMoney01,
                color: theme.colorScheme.primary,
                size: 20,
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t['job_detail_budget_label'] ?? 'Budget',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12,
                      color: CkColors.neutral600,
                    ),
                  ),
                  Text(
                    budgetText,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.foreground,
                    ),
                  ),
                ],
              ),
            ],
          ),

          // ── My Quotes section ──────────────────────────────────────
          if (_loadingQuotes) ...[
            const SizedBox(height: 24),
            const Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ] else if (_matchingQuotes.isNotEmpty) ...[
            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 24),
            Text(
              t['job_detail_quotes_title'] ?? 'My Quotes',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.foreground,
              ),
            ),
            const SizedBox(height: 12),
            ..._matchingQuotes.map(
              (q) => _QuoteCard(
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
              ),
            ),
          ],

          const SizedBox(height: 100), // Space for bottom bar
        ],
      ),
      ),
      bottomActions: Row(
        children: [
          // Chat Button
          Expanded(
            child: SizedBox(
              height: 54,
              child: OutlinedButton(
                onPressed: () {
                  final activeBusiness = ref.read(activeBusinessProvider);
                  if (activeBusiness == null) {
                    showAppDialog(
                      context: context,
                      title: t['offer_no_business_title'] ?? 'Business Required',
                      description: t['offer_no_business_desc'] ?? 'You need an active business account to chat.',
                      icon: HugeIcons.strokeRoundedStore01,
                    );
                    return;
                  }
                  Navigator.pop(context);
                  context.push('/chats/new', extra: {
                    'clientId': job.client?.id,
                    'clientName': clientName,
                    'initialMessage':
                        (t['job_detail_interest_message'] ??
                                'Hi, I\'m interested in your job request: {jobTitle}')
                            .replaceAll('{jobTitle}', title),
                  });
                },
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: theme.colorScheme.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      HugeIcons.strokeRoundedMessage01,
                      color: theme.colorScheme.foreground,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      t['job_detail_chat'] ?? 'Chat',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.foreground,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          // Make Offer Button
          Expanded(
            child: SizedBox(
              height: 54,
              child: ElevatedButton(
                onPressed: () async {
                  final activeBusiness = ref.read(activeBusinessProvider);
                  if (activeBusiness == null) {
                    showAppDialog(
                      context: context,
                      title: t['offer_no_business_title'] ?? 'Business Required',
                      description: t['offer_no_business_desc'] ?? 'You need an active business account to make an offer.',
                      icon: HugeIcons.strokeRoundedStore01,
                    );
                    return;
                  }
                  final created = await showModalBottomSheet<bool>(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => MakeOfferSheet(job: job),
                  );
                  if (created == true) {
                    _fetchQuotesForRequest();
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.colorScheme.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  elevation: 0,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      HugeIcons.strokeRoundedTag01,
                      color: theme.colorScheme.primaryForeground,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      t['job_detail_make_offer'] ?? 'Make Offer',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.primaryForeground,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusBadge(String status) {
    return switch (status.toLowerCase()) {
      'open' => AppBadge.success(status.toUpperCase()),
      'pending' => AppBadge.warning(status.toUpperCase()),
      'closed' => AppBadge.neutral(status.toUpperCase()),
      _ => AppBadge.neutral(status.toUpperCase()),
    };
  }

  String _budgetLabel(int? minCents, int? maxCents, Map<String, String> t) {
    String money(int cents) => (cents / 100).toStringAsFixed(0);
    if (minCents == null && maxCents == null) {
      return t['job_detail_no_budget'] ?? 'No budget';
    }
    if (minCents != null && maxCents != null) {
      return (t['job_detail_budget_range'] ?? '\${min} - \${max}')
          .replaceAll('{min}', money(minCents))
          .replaceAll('{max}', money(maxCents));
    }
    if (maxCents != null) return 'Max: \$${money(maxCents)}';
    return 'Min: \$${money(minCents!)}';
  }

}

// ── Quote card widget ─────────────────────────────────────────────────────────

class _QuoteCard extends StatelessWidget {
  final Map<String, dynamic> quote;
  final bool isDark;
  final Map<String, String> t;
  final VoidCallback onTap;

  const _QuoteCard({
    required this.quote,
    required this.isDark,
    required this.t,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final status = (quote['status'] ?? 'pending').toString().toLowerCase();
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
        (quote['amountCents'] ?? quote['amount_cents'] ?? 0) as num;
    final amount = amountCents / 100.0;
    final description = (quote['description'] ?? '').toString();

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(AppSpacing.px14),
        decoration: BoxDecoration(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.04)
              : CkColors.neutral1000.withValues(alpha: 0.02),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.08)
                : CkColors.neutral1000.withValues(alpha: 0.05),
          ),
        ),
        child: Row(
          children: [
            // Icon
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: CkColors.primary500.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: const Icon(
                HugeIcons.strokeRoundedFile01,
                size: 20,
                color: CkColors.primary500,
              ),
            ),
            const SizedBox(width: AppSpacing.px12),
            // Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '\$${amount.toStringAsFixed(2)}',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: AppTypography.textMd,
                          fontWeight: AppTypography.bold,
                          color: AppColors.primary(context),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.px8,
                          vertical: AppSpacing.px2,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.1),
                          borderRadius:
                              BorderRadius.circular(AppRadius.xs),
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
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: AppTypography.textSm,
                        color: AppColors.muted(context),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.px8),
            Icon(
              HugeIcons.strokeRoundedArrowRight01,
              size: 18,
              color: AppColors.muted(context),
            ),
          ],
        ),
      ),
    );
  }
}
