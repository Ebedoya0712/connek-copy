import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:intl/intl.dart';
import '../../../services/accounting_service.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

void showJournalView(BuildContext context, int businessId) {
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
      builder: (_, controller) => BusinessJournalView(
        businessId: businessId,
        scrollController: controller,
      ),
    ),
  );
}

class BusinessJournalView extends ConsumerWidget {
  final int businessId;
  final ScrollController scrollController;

  const BusinessJournalView({
    super.key,
    required this.businessId,
    required this.scrollController,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final journalAsync = ref.watch(journalEntriesProvider(businessId));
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
                if (entries.isEmpty) {
                  return _buildEmptyState(isDark);
                }
                return ListView.builder(
                  controller: scrollController,
                  padding: const EdgeInsets.all(20),
                  itemCount: entries.length,
                  itemBuilder: (context, index) => _JournalEntryCard(
                    entry: entries[index],
                    isDark: isDark,
                  ),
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
                    'Libro Diario',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: isDark ? CkColors.neutral0 : CkColors.black87,
                    ),
                  ),
                  Text(
                    'Registro cronológico de operaciones',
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
    final accent = CkColors.success500;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accent.withValues(alpha: 0.12),
                border: Border.all(
                  color: accent.withValues(alpha: 0.25),
                  width: 1,
                ),
              ),
              child: Icon(
                HugeIcons.strokeRoundedBook01,
                size: 40,
                color: accent,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Sin registros contables',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: isDark ? CkColors.neutral0 : CkColors.black87,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Las facturas y gastos que registres generarán asientos automáticamente y aparecerán aquí.',
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                height: 1.4,
                color: isDark ? CkColors.white60 : CkColors.black54,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _JournalEntryCard extends StatelessWidget {
  final JournalEntry entry;
  final bool isDark;

  const _JournalEntryCard({required this.entry, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd MMM yyyy, HH:mm');
    
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? CkColors.neutral0.withValues(alpha: 0.03) : CkColors.neutral0,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? CkColors.white10 : CkColors.neutral1000.withValues(alpha: 0.05),
        ),
        boxShadow: isDark
            ? []
            : [
                BoxShadow(
                  color: CkColors.neutral1000.withValues(alpha: 0.02),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: CkColors.info500.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Asiento #${entry.id}',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: CkColors.info500,
                  ),
                ),
              ),
              Text(
                dateFormat.format(entry.date),
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 11,
                  color: CkColors.neutral500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            entry.description,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: isDark ? CkColors.neutral0 : CkColors.black87,
            ),
          ),
          if (entry.reference != null) ...[
            const SizedBox(height: 4),
            Text(
              'Ref: ${entry.reference}',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 12,
                color: CkColors.neutral500,
              ),
            ),
          ],
          const SizedBox(height: 16),
          const Divider(height: 1, color: CkColors.white10),
          const SizedBox(height: 12),
          ...entry.lines.map((line) => _JournalLineRow(line: line, isDark: isDark)),
        ],
      ),
    );
  }
}

class _JournalLineRow extends StatelessWidget {
  final JournalEntryLine line;
  final bool isDark;

  const _JournalLineRow({required this.line, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final hasDebit = line.debit > 0;
    
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          if (!hasDebit) const SizedBox(width: 16), // Indent credits
          Expanded(
            child: Text(
              line.accountName,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                color: isDark ? CkColors.neutral300 : CkColors.neutral700,
              ),
            ),
          ),
          SizedBox(
            width: 80,
            child: Text(
              line.debit > 0 ? '\$${line.debit.toStringAsFixed(2)}' : '',
              textAlign: TextAlign.right,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: isDark ? CkColors.neutral0 : CkColors.black87,
              ),
            ),
          ),
          SizedBox(
            width: 80,
            child: Text(
              line.credit > 0 ? '\$${line.credit.toStringAsFixed(2)}' : '',
              textAlign: TextAlign.right,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: isDark ? CkColors.neutral0 : CkColors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
