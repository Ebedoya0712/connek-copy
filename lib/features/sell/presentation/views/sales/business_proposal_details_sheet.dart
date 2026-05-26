import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../../core/theme/app_tokens.dart';
import '../../../../../core/theme/locale_provider.dart';
import '../../../../../core/ui/componentes/widgets/app_dialog.dart';
import '../../../../../core/ui/componentes/widgets/send_widget.dart';
import 'package:connek_frontend/features/buy/presentation/sheets/details_sheet.dart';
import '../../providers/business_provider.dart';
import '../../../../../core/utils/display.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessProposalDetailsSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic> quote;

  const BusinessProposalDetailsSheet({super.key, required this.quote});

  @override
  ConsumerState<BusinessProposalDetailsSheet> createState() =>
      _BusinessProposalDetailsSheetState();
}

class _BusinessProposalDetailsSheetState
    extends ConsumerState<BusinessProposalDetailsSheet> {
  Map<String, dynamic>? _fullQuote;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _fetchFullQuote();
  }

  Future<void> _fetchFullQuote() async {
    final quoteId = widget.quote['id'];
    if (quoteId == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final data = await ref
        .read(businessProvider.notifier)
        .getFullQuote(quoteId as int);
    if (mounted) {
      setState(() {
        _fullQuote = data;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final t = ref.watch(translationProvider).valueOrNull ?? const {};
    final locale = ref.watch(localeProvider);

    final quote = _fullQuote ?? widget.quote;

    // ── Extract data ──
    final description =
        quote['description'] ??
        (t['proposal_detail_no_desc'] ?? 'No description');
    final amountCents = quote['amountCents'] ?? quote['amount_cents'] ?? 0;
    final amount = NumberFormat.currency(symbol: '\$').format(amountCents / 100);
    final status = (quote['status'] ?? 'pending') as String;
    final isAccepted = status.toLowerCase() == 'accepted' || status.toLowerCase() == 'paid';

    final createdDate = DateTime.tryParse(
        (quote['created_at'] ?? '').toString());
    final expiringDate = DateTime.tryParse(
        (quote['expiring'] ?? '').toString());

    // ── Resolve lead info ──
    final leads = quote['leads'];
    final requests = leads is Map ? leads['requests'] : null;
    final obo = requests is Map ? requests['obo_business_id'] : null;
    final client = requests is Map
        ? requests['client']
        : (leads is Map ? leads['client'] : null);
    final bool hasObo = obo is Map && obo.isNotEmpty;

    String displayName;
    String? displayImage;

    if (hasObo) {
      displayName = obo['name'] ?? 'Unknown';
      final oboImage = obo['profile_image']?.toString();
      displayImage = _resolveStorageUrl(oboImage, 'business', obo['id']);
    } else if (client is Map) {
      displayName =
          '${client['first_name'] ?? ''} ${client['last_name'] ?? ''}'.trim();
      if (displayName.isEmpty) displayName = 'Unknown';
      final clientImage =
          (client['photo_id'] ?? client['profile_url'] ?? client['profile_image'])
              ?.toString();
      displayImage = _resolveStorageUrl(clientImage, 'client', client['id']);
    } else {
      displayName = 'Unknown';
      displayImage = null;
    }

    final statusInfo = _resolveStatus(status, t);

    return DetailsSheet(
      body: _loading
          ? const SizedBox(
              height: 200,
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Header: Status + Amount ──
                Center(
                  child: Column(
                    children: [
                      // Status pill
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: statusInfo.color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(100),
                          border: Border.all(
                            color: statusInfo.color.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: statusInfo.color,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              statusInfo.label.toUpperCase(),
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                color: statusInfo.color,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      // Amount
                      Text(
                        amount,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 48,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.5,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        t['proposal_detail_title'] ?? 'Proposal Details',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: AppColors.muted(context),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),

                // ── Lead card ──
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isDark
                          ? [
                              CkColors.neutral800,
                              CkColors.neutral800.withValues(alpha: 0.6),
                            ]
                          : [CkColors.neutral50, CkColors.neutral0],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark
                          ? CkColors.neutral0.withValues(alpha: 0.08)
                          : CkColors.neutral1000.withValues(alpha: 0.05),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            colors: AppColors.businessGradient,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: CircleAvatar(
                            radius: 22,
                            backgroundColor: AppColors.surface(context),
                            backgroundImage: displayImage != null
                                ? CachedNetworkImageProvider(displayImage)
                                : null,
                            child: displayImage == null
                                ? Icon(
                                    hasObo
                                        ? HugeIcons.strokeRoundedStore01
                                        : HugeIcons.strokeRoundedUser,
                                    size: 22,
                                    color: AppColors.muted(context),
                                  )
                                : null,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'LEAD',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: CkColors.primary500,
                                letterSpacing: 1.0,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              displayName,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontWeight: FontWeight.w700,
                                fontSize: 17,
                                color: theme.colorScheme.foreground,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),
                Divider(
                  color: isDark
                      ? CkColors.neutral0.withValues(alpha: 0.06)
                      : CkColors.neutral1000.withValues(alpha: 0.06),
                ),
                const SizedBox(height: 24),

                // ── Description ──
                Text(
                  t['proposal_detail_description_title'] ?? 'Description',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.foreground,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  description,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 14,
                    height: 1.6,
                    color: theme.colorScheme.mutedForeground,
                  ),
                ),

                const SizedBox(height: 24),

                // ── Dates — simple, one above the other ──
                if (createdDate != null)
                  Text(
                    '${t['proposal_detail_created'] ?? 'Created'}: ${formatDisplayDate(createdDate.toLocal(), locale: locale)}',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 13,
                      color: AppColors.muted(context),
                    ),
                  ),
                if (expiringDate != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    '${t['proposal_detail_expires'] ?? 'Expires'}: ${formatDisplayDate(expiringDate.toLocal(), locale: locale)}',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 13,
                      color: AppColors.muted(context),
                    ),
                  ),
                ],

                const SizedBox(height: 100),
              ],
            ),
      bottomActions: _BottomActions(quote: widget.quote, t: t),
    );
  }

  static String? _resolveStorageUrl(String? file, String bucket, dynamic id) {
    if (file == null || file.isEmpty) return null;
    if (file.startsWith('http')) return file;
    const base =
        'https://bzndcfewyihbytjpitil.supabase.co/storage/v1/object/public';
    if (id != null) return '$base/$bucket/$id/$file';
    return '$base/$bucket/$file';
  }

  static _StatusInfo _resolveStatus(String status, Map<String, String> t) {
    switch (status.toLowerCase()) {
      case 'accepted':
      case 'paid':
        return _StatusInfo(
          color: CkColors.success500,
          label: t['proposal_detail_status_accepted'] ?? 'Accepted',
        );
      case 'pending':
      case 'sent':
        return _StatusInfo(
          color: CkColors.warning500,
          label: t['proposal_detail_status_pending'] ?? 'Pending',
        );
      case 'declined':
      case 'rejected':
        return _StatusInfo(
          color: CkColors.error500,
          label: t['proposal_detail_status_declined'] ?? 'Declined',
        );
      default:
        return _StatusInfo(color: CkColors.neutral500, label: status);
    }
  }
}

class _StatusInfo {
  final Color color;
  final String label;
  const _StatusInfo({required this.color, required this.label});
}

class _BottomActions extends ConsumerWidget {
  final Map<String, dynamic> quote;
  final Map<String, String> t;

  const _BottomActions({required this.quote, required this.t});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ShadTheme.of(context);
    final quoteId = quote['id'];
    final status = (quote['status'] as String?)?.toLowerCase() ?? 'pending';
    final isAccepted = status == 'accepted' || status == 'paid';

    if (isAccepted) {
      final amountCents =
          (quote['amountCents'] ?? quote['amount_cents'] ?? 0) as num;
      final amountStr = '\$${(amountCents / 100).toStringAsFixed(2)}';

      // Send Invoice button only
      return SizedBox(
        width: double.infinity,
        height: 54,
        child: ElevatedButton(
          onPressed: () {
            final navContext = Navigator.of(context, rootNavigator: true).context;
            Navigator.pop(context);
            showSendWidget(
              context: navContext,
              attachment: SendAttachment(
                title: 'Invoice',
                subtitle: amountStr,
                icon: HugeIcons.strokeRoundedReceiptDollar,
              ),
              onSend: () {
                showAppDialog(
                  context: navContext,
                  title: 'Invoice Sent',
                  description: 'The invoice for $amountStr has been sent successfully.',
                  icon: HugeIcons.strokeRoundedCheckmarkCircle01,
                );
              },
            );
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: CkColors.success600,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            elevation: 0,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                HugeIcons.strokeRoundedReceiptDollar,
                color: CkColors.neutral0,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                t['send_invoice'] ?? 'Send Invoice',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: CkColors.neutral0,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Delete + Close
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 54,
            child: OutlinedButton(
              onPressed: quoteId != null
                  ? () => _handleDelete(context, ref, quoteId as int)
                  : null,
              style: OutlinedButton.styleFrom(
                side: BorderSide(
                  color: CkColors.error500.withValues(alpha: 0.4),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    HugeIcons.strokeRoundedDelete01,
                    color: CkColors.error500,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    t['proposal_detail_delete'] ?? 'Delete',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: CkColors.error500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: SizedBox(
            height: 54,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.colorScheme.primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
              child: Text(
                t['proposal_detail_close'] ?? 'Close',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.primaryForeground,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _handleDelete(
    BuildContext context,
    WidgetRef ref,
    int quoteId,
  ) async {
    showAppDialog(
      context: context,
      title: t['proposal_detail_delete_title'] ?? 'Delete Proposal',
      description: t['proposal_detail_delete_desc'] ??
          'Are you sure? This action cannot be undone.',
      okText: t['proposal_detail_delete_confirm'] ?? 'Delete',
      cancelText: t['proposal_detail_delete_cancel'] ?? 'Cancel',
      destructive: true,
      icon: HugeIcons.strokeRoundedDelete01,
      okCallback: () async {
        final success =
            await ref.read(businessProvider.notifier).deleteQuote(quoteId);
        if (!context.mounted) return;

        Navigator.pop(context);

        if (success) {
          ref.invalidate(businessProvider);
          if (context.mounted) {
            showAppDialog(
              context: context,
              title: 'Proposal Deleted',
              description: 'The proposal has been removed.',
              icon: HugeIcons.strokeRoundedCheckmarkCircle01,
            );
          }
        } else {
          if (context.mounted) {
            showAppDialog(
              context: context,
              title: 'Error',
              description: 'Could not delete the proposal. Please try again.',
              icon: HugeIcons.strokeRoundedAlert01,
              destructive: true,
            );
          }
        }
      },
    );
  }
}
