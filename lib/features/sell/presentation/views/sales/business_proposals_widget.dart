import 'package:connek_frontend/core/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/features/sell/presentation/sheets/business_proposal_sheet.dart';
import 'business_proposal_details_sheet.dart';
import 'sales_shared_widgets.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessProposalsWidget extends ConsumerStatefulWidget {
  const BusinessProposalsWidget({super.key});

  @override
  ConsumerState<BusinessProposalsWidget> createState() =>
      _BusinessProposalsWidgetState();
}

class _BusinessProposalsWidgetState
    extends ConsumerState<BusinessProposalsWidget> {
  String _selectedTab = 'upcoming'; // 'upcoming' | 'past'
  final TextEditingController _searchController = TextEditingController();

  // ── Status helpers ─────────────────────────────────────────────────────────

  bool _isUpcoming(String status) {
    final s = status.toLowerCase();
    return s == 'pending' || s == 'sent';
  }

  _StatusStyle _statusStyle(String status, Map<String, dynamic> t) {
    switch (status.toLowerCase()) {
      case 'pending':
      case 'sent':
        return _StatusStyle(
          color: CkColors.warning500,
          bg: CkColors.warning50,
          label: t['sent'] ?? 'Sent',
        );
      case 'accepted':
        return _StatusStyle(
          color: CkColors.info500,
          bg: CkColors.primary50,
          label: t['accepted'] ?? 'Accepted',
        );
      case 'declined':
      case 'rejected':
        return _StatusStyle(
          color: CkColors.error500,
          bg: CkColors.error50,
          label: t['rejected'] ?? 'Rejected',
        );
      default:
        return _StatusStyle(
          color: CkColors.neutral500,
          bg: CkColors.neutral200,
          label: status.isEmpty
              ? (t['pending'] ?? 'Pending')
              : status[0].toUpperCase() + status.substring(1),
        );
    }
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final businessDataAsync = ref.watch(businessProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final t = ref.watch(translationProvider).value ?? {};

    return businessDataAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error: $err')),
      data: (data) {
        final allQuotes = (data.quotes as List).cast<Map<String, dynamic>>();

        final filtered = allQuotes.where((q) {
          final status = (q['status'] ?? 'pending') as String;

          // Tab filter
          final inTab = _selectedTab == 'upcoming'
              ? _isUpcoming(status)
              : !_isUpcoming(status);
          if (!inTab) return false;

          // Search filter
          final query = _searchController.text.trim().toLowerCase();
          if (query.isNotEmpty) {
            final desc = (q['description'] ?? '').toString().toLowerCase();
            final leads = q['leads'];
            final requests = leads is Map ? leads['requests'] : null;
            final client = requests is Map
                ? requests['client']
                : (leads is Map ? leads['client'] : null);
            final name = client != null
                ? '${client['first_name'] ?? ''} ${client['last_name'] ?? ''}'
                      .toLowerCase()
                : '';
            if (!desc.contains(query) && !name.contains(query)) return false;
          }

          return true;
        }).toList();

        return Stack(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: AppComponents.appHorizontalPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  EmptySpace(),
                  // ── Header ────────────────────────────────────────────────
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            HeaderText(t['proposals'] ?? 'Proposals'),
                            const SizedBox(height: 3),
                            Text(
                              t['proposals_subtitle'] ?? 'Manage proposals sent to clients.',
                              style: TextStyle(
                                fontSize: 12,
                                color: CkColors.neutral500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      ActionButton(
                        icon: HugeIcons.strokeRoundedAdd01,
                        label: t['new_item'] ?? 'New',
                        onTap: () => _showCreateProposalSheet(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // ── Toggle ────────────────────────────────────────────────
                  SalesToggleBar(
                    selected: _selectedTab,
                    onChanged: (v) => setState(() => _selectedTab = v),
                    isDark: isDark,
                    upcomingLabel: t['active'] ?? 'Active',
                    pastLabel: t['closed'] ?? 'Closed',
                  ),
                  const SizedBox(height: 16),

                  // ── Search ────────────────────────────────────────────────
                  AppInput.text(
                    controller: _searchController,
                    placeholder: t['search_proposals'] ?? 'Search proposals',
                    leading: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(HugeIcons.strokeRoundedSearch01, size: 18, color: CkColors.neutral500),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 20),

                  // ── Count ─────────────────────────────────────────────────
                  if (filtered.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        '${filtered.length} propuesta${filtered.length == 1 ? '' : 's'}',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 12,
                          color: CkColors.neutral500,
                        ),
                      ),
                    ),

                  // ── List ──────────────────────────────────────────────────
                  if (filtered.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: DsEmptyState.withIcon(
                        icon: HugeIcons.strokeRoundedFile01,
                        text: _selectedTab == 'upcoming'
                            ? (t['no_active_proposals'] ??
                                'No active proposals')
                            : (t['no_closed_proposals'] ??
                                'No closed proposals'),
                        hint: _selectedTab == 'upcoming'
                            ? (t['pending_proposals_hint'] ??
                                'Pending proposals will appear here.')
                            : (t['closed_proposals_hint'] ??
                                'Accepted or rejected proposals will appear here.'),
                      ),
                    )
                  else
                    ...filtered.map((q) => _buildCard(context, q, isDark, t)),

                  const SizedBox(height: 80),
                ],
              ),
            ),

            // FAB
            Positioned(
              left: 20,
              bottom: 20,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 80),
                child: GlassFabButton(
                  icon: HugeIcons.strokeRoundedAdd01,
                  onPressed: () => _showCreateProposalSheet(context),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // ── Card builder ───────────────────────────────────────────────────────────

  Widget _buildCard(BuildContext context, Map<String, dynamic> q, bool isDark, Map<String, dynamic> t) {
    final status = (q['status'] ?? 'pending') as String;
    final style = _statusStyle(status, t);

    final amountCents = q['amountCents'] ?? q['amount_cents'] ?? 0;
    final amount = NumberFormat.currency(
      symbol: '\$',
      decimalDigits: 2,
    ).format(amountCents / 100);

    final dateStr = q['created_at'] as String?;
    final date = dateStr != null ? DateTime.tryParse(dateStr) : null;
    final dateLabel = date != null
        ? DateFormat('dd MMM yyyy').format(date)
        : '—';

    final id = 'PRO-${(q['id'] ?? 0).toString().padLeft(4, '0')}';
    final title = (q['description'] ?? (t['service_proposal'] ?? 'Service Proposal')) as String;

    final leads = q['leads'];
    final requests = leads is Map ? leads['requests'] : null;
    final client = requests is Map
        ? requests['client']
        : (leads is Map ? leads['client'] : null);
    final clientName = client != null
        ? '${client['first_name'] ?? ''} ${client['last_name'] ?? ''}'.trim()
        : (t['unknown_client'] ?? 'Unknown Client');
    final clientImage =
        (client?['photo_id'] ??
                client?['profile_url'] ??
                client?['profile_image'])
            as String?;

    return SalesItemCard(
      id: id,
      title: title,
      status: style.label,
      statusColor: style.color,
      statusBgColor: style.bg,
      clientName: clientName.isEmpty ? (t['client'] ?? 'Client') : clientName,
      clientImageUrl: clientImage,
      amount: amount,
      dateLabel: dateLabel,
      isInvoice: false,
      onTap: () => _showDetailsSheet(context, q),
      onEdit: () => _showEditProposalSheet(context, q),
      onDelete: () => _deleteProposal(context, q['id'], ref),
    );
  }

  // ── Sheet helpers ──────────────────────────────────────────────────────────

  void _showCreateProposalSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const BusinessProposalSheet(),
    );
  }

  void _showEditProposalSheet(
    BuildContext context,
    Map<String, dynamic> quote,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BusinessProposalSheet(quoteToEdit: quote),
    );
  }

  void _showDetailsSheet(BuildContext context, Map<String, dynamic> quote) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BusinessProposalDetailsSheet(quote: quote),
    );
  }

  Future<void> _deleteProposal(
    BuildContext context,
    dynamic id,
    WidgetRef ref,
  ) async {
    final t = ref.read(translationProvider).value ?? {};
    final theme = ShadTheme.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.colorScheme.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: theme.colorScheme.border.withValues(alpha: 0.5),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t['delete_proposal'] ?? 'Delete Proposal',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                t['confirm_delete_proposal'] ?? 'Are you sure you want to delete this proposal?',
                style: TextStyle(color: theme.colorScheme.mutedForeground),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AppButton.ghost(
                    text: t['cancel'] ?? 'Cancel',
                    onPressed: () => Navigator.pop(ctx, false),
                  ),
                  const SizedBox(width: 8),
                  AppButton.destructive(
                    text: t['delete'] ?? 'Delete',
                    icon: HugeIcons.strokeRoundedDelete01,
                    onPressed: () => Navigator.pop(ctx, true),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (confirm == true) {
      final success = await ref.read(businessProvider.notifier).deleteQuote(id);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            success ? (t['proposal_deleted'] ?? 'Proposal deleted') : (t['error_deleting_proposal'] ?? 'Error deleting proposal'),
          ),
        ),
      );
    }
  }
}

// ─── STATUS STYLE ─────────────────────────────────────────────────────────────

class _StatusStyle {
  final Color color;
  final Color bg;
  final String label;
  const _StatusStyle({
    required this.color,
    required this.bg,
    required this.label,
  });
}
