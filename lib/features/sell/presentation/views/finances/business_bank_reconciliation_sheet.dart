import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:intl/intl.dart';
import '../../../services/accounting_service.dart';
import '../../providers/business_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessBankReconciliationSheet extends ConsumerStatefulWidget {
  final int businessId;
  const BusinessBankReconciliationSheet({super.key, required this.businessId});

  @override
  ConsumerState<BusinessBankReconciliationSheet> createState() => _BusinessBankReconciliationSheetState();
}

class _BusinessBankReconciliationSheetState extends ConsumerState<BusinessBankReconciliationSheet> {
  bool _isLoading = false;

  @override
  Widget build(BuildContext context) {
    final transactionsAsync = ref.watch(bankTransactionsProvider(widget.businessId));
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return DraggableScrollableSheet(
      initialChildSize: 0.9,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              // Handle
              Container(
                margin: const EdgeInsets.symmetric(vertical: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: CkColors.neutral500.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: CkColors.info500.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(HugeIcons.strokeRoundedRefresh, color: CkColors.info500),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Conciliación Bancaria',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 20, fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'Compara tu banco con la contabilidad',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: CkColors.neutral500),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(HugeIcons.strokeRoundedCancel01),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),

              const Divider(height: 1),

              // Search/Filter Bar
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  decoration: InputDecoration(
                    hintText: 'Buscar movimientos...',
                    prefixIcon: const Icon(HugeIcons.strokeRoundedSearch01),
                    filled: true,
                    fillColor: isDark ? CkColors.neutral0.withValues(alpha: 0.05) : CkColors.neutral100,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                ),
              ),

              // Transactions List
              Expanded(
                child: transactionsAsync.when(
                  data: (transactions) {
                    if (transactions.isEmpty) {
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(HugeIcons.strokeRoundedCheckmarkCircle01, size: 48, color: CkColors.neutral500.withValues(alpha: 0.5)),
                            const SizedBox(height: 16),
                            const Text('Todo conciliado', style: TextStyle(color: CkColors.neutral500)),
                          ],
                        ),
                      );
                    }
                    return ListView.builder(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                      itemCount: transactions.length,
                      itemBuilder: (context, index) {
                        final tx = transactions[index];
                        return _TransactionTile(transaction: tx);
                      },
                    );
                  },
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (err, _) => Center(child: Text('Error: $err')),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TransactionTile extends StatelessWidget {
  final BankTransaction transaction;
  const _TransactionTile({required this.transaction});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isIncome = transaction.amount > 0;
    final isReconciled = transaction.status == 'reconciled';
    
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark ? CkColors.neutral0.withValues(alpha: 0.03) : CkColors.neutral0,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isReconciled 
            ? CkColors.success500.withValues(alpha: 0.3)
            : isDark ? CkColors.neutral0.withValues(alpha: 0.05) : CkColors.neutral200,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: (isIncome ? CkColors.info500 : CkColors.error500).withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(
            isIncome ? HugeIcons.strokeRoundedArrowDown01 : HugeIcons.strokeRoundedArrowUp01,
            color: isIncome ? CkColors.info500 : CkColors.error500,
            size: 20,
          ),
        ),
        title: Text(
          transaction.description,
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              DateFormat('dd MMM, yyyy').format(transaction.date),
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500),
            ),
            if (isReconciled) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: CkColors.success500.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(HugeIcons.strokeRoundedCheckmarkCircle01, size: 12, color: CkColors.success500),
                    const SizedBox(width: 4),
                    Text(
                      'CONCILIADO',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.bold, color: CkColors.success500),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '${isIncome ? '+' : ''}${NumberFormat.currency(symbol: '\$').format(transaction.amount)}',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 16, 
                fontWeight: FontWeight.bold,
                color: isIncome ? CkColors.info500 : CkColors.error400,
              ),
            ),
            if (!isReconciled) ...[
              const SizedBox(height: 4),
              Text(
                'PENDIENTE',
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.bold, color: CkColors.warning500),
              ),
            ],
          ],
        ),
        onTap: isReconciled ? null : () {
          _showMatchDialog(context, transaction);
        },
      ),
    );
  }

  void _showMatchDialog(BuildContext context, BankTransaction tx) {
    showDialog(
      context: context,
      builder: (context) => _MatchTransactionDialog(transaction: tx),
    );
  }
}

class _MatchTransactionDialog extends ConsumerStatefulWidget {
  final BankTransaction transaction;
  const _MatchTransactionDialog({required this.transaction});

  @override
  ConsumerState<_MatchTransactionDialog> createState() => _MatchTransactionDialogState();
}

class _MatchTransactionDialogState extends ConsumerState<_MatchTransactionDialog> {
  final List<int> _selectedLineIds = [];
  bool _isSaving = false;

  @override
  Widget build(BuildContext context) {
    final businessId = ref.watch(businessProvider).value?.businessProfile?['id'] as int?;
    if (businessId == null) return const SizedBox();
    
    final journalAsync = ref.watch(journalEntriesProvider(businessId));
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    // Simple logic to calculate current selection total
    double selectionTotal = 0;
    // Note: We need the actual lines to calculate the total properly. 
    // Usually, you'd match the transaction amount (absolute) with either a Debit or Credit.

    return AlertDialog(
      backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(HugeIcons.strokeRoundedExchange01, color: CkColors.info500),
              const SizedBox(width: 12),
              Text('Conciliar Movimiento', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            widget.transaction.description,
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: CkColors.neutral500),
          ),
          Text(
            NumberFormat.currency(symbol: '\$').format(widget.transaction.amount),
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 20, 
              fontWeight: FontWeight.w900, 
              color: widget.transaction.amount > 0 ? CkColors.info500 : CkColors.error400
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        height: 400,
        child: journalAsync.when(
          data: (entries) {
            final allLines = <Map<String, dynamic>>[];
            for (var e in entries) {
              for (var l in e.lines) {
                // Heuristic: If tx is positive (income), we look for Credits in Revenue/Asset accounts or Debits in Bank
                // For simplicity, we show all lines and let user pick.
                allLines.add({
                  'entryDesc': e.description,
                  'date': e.date,
                  'line': l,
                });
              }
            }

            if (allLines.isEmpty) {
              return const Center(child: Text('No hay registros contables pendientes', style: TextStyle(color: CkColors.neutral500)));
            }

            return ListView.builder(
              itemCount: allLines.length,
              itemBuilder: (context, index) {
                final item = allLines[index];
                final JournalEntryLine line = item['line'];
                final amount = line.debit > 0 ? line.debit : line.credit;
                final isSelected = _selectedLineIds.contains(index); // Using index as mock ID for now

                return CheckboxListTile(
                  value: isSelected,
                  onChanged: (val) {
                    setState(() {
                      if (val == true) _selectedLineIds.add(index);
                      else _selectedLineIds.remove(index);
                    });
                  },
                  title: Text(line.accountName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                  subtitle: Text('${item['entryDesc']} - ${DateFormat('dd/MM').format(item['date'])}', style: const TextStyle(fontSize: 12, color: CkColors.neutral500)),
                  secondary: Text('\$${amount.toStringAsFixed(0)}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.bold)),
                );
              },
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(child: Text('Error: $err')),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: CkColors.success500,
            foregroundColor: CkColors.neutral0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: _selectedLineIds.isEmpty || _isSaving ? null : () async {
            setState(() => _isSaving = true);
            try {
              // In real scenario, we'd pass real IDs
              await ref.read(accountingServiceProvider).reconcileTransaction(
                businessId, 
                widget.transaction.id, 
                _selectedLineIds
              );
              if (mounted) {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Transacción conciliada correctamente ✓')),
                );
                ref.invalidate(bankTransactionsProvider(businessId));
              }
            } catch (e) {
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
            } finally {
              if (mounted) setState(() => _isSaving = false);
            }
          },
          child: _isSaving 
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: CkColors.neutral0))
            : const Text('Conciliar'),
        ),
      ],
    );
  }
}

final journalEntriesProvider = FutureProvider.family<List<JournalEntry>, int>((ref, businessId) async {
  return ref.watch(accountingServiceProvider).getJournalEntries(businessId);
});

// Provider for bank transactions
final bankTransactionsProvider = FutureProvider.family<List<BankTransaction>, int>((ref, businessId) async {
  return ref.watch(accountingServiceProvider).getBankTransactions(businessId);
});

void showBankReconciliation(BuildContext context, int businessId) {
  showModalBottomSheet(
    context: context,
    // Push above AppLayout's shell so the floating header / pill menu
    // don't cover the sheet's title row.
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => BusinessBankReconciliationSheet(businessId: businessId),
  );
}
