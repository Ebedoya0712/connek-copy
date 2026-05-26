import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/accounting_service.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class ChartOfAccountsSheet extends ConsumerWidget {
  final int businessId;
  const ChartOfAccountsSheet({super.key, required this.businessId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accountsAsync = ref.watch(chartOfAccountsProvider(businessId));
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: CkColors.neutral500.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Plan de Cuentas',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Jerarquía contable del negocio',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: CkColors.neutral500),
                    ),
                  ],
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(HugeIcons.strokeRoundedCancel01),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: accountsAsync.when(
              data: (accounts) {
                if (accounts.isEmpty) {
                  return _buildEmptyState(context, ref);
                }
                return ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    _buildTypeGroup(context, 'Activos', accounts.where((a) => a.type == AccountType.asset).toList()),
                    _buildTypeGroup(context, 'Pasivos', accounts.where((a) => a.type == AccountType.liability).toList()),
                    _buildTypeGroup(context, 'Patrimonio', accounts.where((a) => a.type == AccountType.equity).toList()),
                    _buildTypeGroup(context, 'Ingresos', accounts.where((a) => a.type == AccountType.income).toList()),
                    _buildTypeGroup(context, 'Gastos', accounts.where((a) => a.type == AccountType.expense).toList()),
                  ],
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Error: $err')),
            ),
          ),
          _buildAddButton(context, ref),
        ],
      ),
    );
  }

  Widget _buildTypeGroup(BuildContext context, String title, List<Account> accounts) {
    if (accounts.isEmpty) return const SizedBox();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(
            title.toUpperCase(),
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w900, color: CkColors.neutral500, letterSpacing: 1.2),
          ),
        ),
        ...accounts.map((acc) => _AccountTile(account: acc)),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildEmptyState(BuildContext context, WidgetRef ref) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(HugeIcons.strokeRoundedWorkflowCircle01, size: 64, color: CkColors.neutral500.withValues(alpha: 0.3)),
          const SizedBox(height: 16),
          Text(
            'No hay cuentas configuradas',
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'Inicializa tu plan de cuentas estándar',
            style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: () async {
              await ref.read(accountingServiceProvider).initializeDefaultAccounts(businessId);
              ref.invalidate(chartOfAccountsProvider(businessId));
            },
            child: const Text('Configuración Inicial'),
          ),

        ],
      ),
    );
  }

  Widget _buildAddButton(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: SizedBox(
        width: double.infinity,
        height: 54,
        child: ElevatedButton.icon(
          onPressed: () => _showAddAccountDialog(context, ref),
          style: ElevatedButton.styleFrom(
            backgroundColor: Theme.of(context).primaryColor,
            foregroundColor: CkColors.neutral0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            elevation: 0,
          ),
          icon: const Icon(HugeIcons.strokeRoundedAdd01),
          label: Text('Nueva Cuenta Contable', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.bold)),
        ),
      ),
    );
  }

  void _showAddAccountDialog(BuildContext context, WidgetRef ref) {
    final nameCtrl = TextEditingController();
    final codeCtrl = TextEditingController();
    String selectedType = 'asset';
    bool saving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Nueva Cuenta'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Nombre de la cuenta'),
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 10),
              TextField(
                controller: codeCtrl,
                decoration: const InputDecoration(labelText: 'Código (ej: 1101)'),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 20),
              DropdownButtonFormField<String>(
                value: selectedType,
                decoration: const InputDecoration(labelText: 'Tipo de Cuenta'),
                onChanged: (v) => setS(() => selectedType = v!),
                items: const [
                  DropdownMenuItem(value: 'asset', child: Text('Activo')),
                  DropdownMenuItem(value: 'liability', child: Text('Pasivo')),
                  DropdownMenuItem(value: 'equity', child: Text('Patrimonio')),
                  DropdownMenuItem(value: 'income', child: Text('Ingreso')),
                  DropdownMenuItem(value: 'expense', child: Text('Gasto')),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: saving ? null : () async {
                if (nameCtrl.text.isEmpty || codeCtrl.text.isEmpty) return;
                setS(() => saving = true);
                try {
                  await ref.read(accountingServiceProvider).createAccount(
                    businessId: businessId,
                    code: codeCtrl.text.trim(),
                    name: nameCtrl.text.trim(),
                    type: selectedType,
                  );
                  ref.invalidate(chartOfAccountsProvider(businessId));
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
                  }
                  setS(() => saving = false);
                }
              },
              child: saving ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Crear'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountTile extends StatelessWidget {
  final Account account;
  const _AccountTile({required this.account});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isDark ? CkColors.neutral0.withValues(alpha: 0.03) : CkColors.neutral50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.05)),
      ),
      child: ListTile(
        title: Text(account.name, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, fontWeight: FontWeight.w600)),
        subtitle: Text(account.code, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500)),
        trailing: Text(
          '\$${account.balance.toStringAsFixed(2)}',
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.bold, color: account.balance >= 0 ? CkColors.success500 : Colors.redAccent),
        ),
      ),
    );
  }
}

void showChartOfAccounts(BuildContext context, int businessId) {
  showModalBottomSheet(
    context: context,
    // Push above AppLayout's shell so the floating header / pill menu
    // don't cover the sheet's title row.
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => ChartOfAccountsSheet(businessId: businessId),
  );
}
