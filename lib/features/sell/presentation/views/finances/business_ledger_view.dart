import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/accounting_service.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

void showLedgerView(BuildContext context, int businessId) {
  showModalBottomSheet(
    context: context,
    // Push above AppLayout's shell so the floating header / pill menu
    // don't cover the sheet's title row.
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => DraggableScrollableSheet(
      initialChildSize: 0.9,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (_, controller) => BusinessLedgerView(
        businessId: businessId,
        scrollController: controller,
      ),
    ),
  );
}

class BusinessLedgerView extends ConsumerWidget {
  final int businessId;
  final ScrollController scrollController;

  const BusinessLedgerView({
    super.key,
    required this.businessId,
    required this.scrollController,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final journalAsync = ref.watch(journalEntriesProvider(businessId));
    final chartAsync = ref.watch(chartOfAccountsProvider(businessId));
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          _buildHeader(context, isDark),
          Expanded(
            child: journalAsync.when(
              data: (entries) {
                return chartAsync.when(
                  data: (accounts) {
                    // Group entries by account
                    final accountGroups = _groupEntriesByAccount(entries, accounts);
                    if (accountGroups.isEmpty) return _buildEmptyState(isDark);

                    return ListView.builder(
                      controller: scrollController,
                      padding: const EdgeInsets.all(20),
                      itemCount: accountGroups.length,
                      itemBuilder: (context, index) {
                        final accountId = accountGroups.keys.elementAt(index);
                        final accountName = accounts.firstWhere((a) => a.id == accountId).name;
                        final accountLines = accountGroups[accountId]!;

                        return _LedgerAccountSection(
                          accountName: accountName,
                          lines: accountLines,
                          isDark: isDark,
                        );
                      },
                    );
                  },
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (err, _) => Center(child: Text('Error: $err')),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Error: $err')),
            ),
          ),
        ],
      ),
    );
  }

  Map<int, List<JournalEntryLine>> _groupEntriesByAccount(List<JournalEntry> entries, List<Account> accounts) {
    final Map<int, List<JournalEntryLine>> groups = {};
    for (final entry in entries) {
      for (final line in entry.lines) {
        groups.putIfAbsent(line.accountId, () => []).add(line);
      }
    }
    return groups;
  }

  Widget _buildHeader(BuildContext context, bool isDark) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: isDark ? CkColors.white10 : CkColors.neutral1000.withValues(alpha: 0.05),
          ),
        ),
      ),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: CkColors.neutral500.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Libro Mayor',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: isDark ? CkColors.neutral0 : CkColors.black87,
                    ),
                  ),
                  Text(
                    'Movimientos agrupados por cuenta contable',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12,
                      color: CkColors.neutral500,
                    ),
                  ),
                ],
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(HugeIcons.strokeRoundedCancel01),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(HugeIcons.strokeRoundedBank, size: 64, color: CkColors.neutral500.withValues(alpha: 0.2)),
          const SizedBox(height: 16),
          Text(
            'Sin movimientos acumulados',
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 16, fontWeight: FontWeight.bold, color: CkColors.neutral500),
          ),
        ],
      ),
    );
  }
}

class _LedgerAccountSection extends StatelessWidget {
  final String accountName;
  final List<JournalEntryLine> lines;
  final bool isDark;

  const _LedgerAccountSection({
    required this.accountName,
    required this.lines,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    double totalDebit = 0;
    double totalCredit = 0;
    for (final l in lines) {
      totalDebit += l.debit;
      totalCredit += l.credit;
    }
    final balance = totalDebit - totalCredit;

    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      decoration: BoxDecoration(
        color: isDark ? CkColors.neutral0.withValues(alpha: 0.02) : CkColors.neutral0,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? CkColors.white10 : CkColors.neutral1000.withValues(alpha: 0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  accountName,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 16, fontWeight: FontWeight.bold),
                ),
                Text(
                  'Saldo: \$${balance.toStringAsFixed(2)}',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: balance >= 0 ? CkColors.success500 : CkColors.error400,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: CkColors.white10),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: lines.map((l) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Ref: #${l.accountId}', // Simplified for now
                        style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500),
                      ),
                    ),
                    Text(
                      l.debit > 0 ? '+ \$${l.debit.toStringAsFixed(2)}' : '- \$${l.credit.toStringAsFixed(2)}',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 12,
                        color: l.debit > 0 ? CkColors.success500 : CkColors.error500,
                      ),
                    ),
                  ],
                ),
              )).toList(),
            ),
          ),
        ],
      ),
    );
  }
}
