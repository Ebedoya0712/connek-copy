import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:shadcn_ui/shadcn_ui.dart';
import '../../providers/business_provider.dart';
import '../../../services/accounting_service.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class AddManualJournalEntryDialog extends ConsumerStatefulWidget {
  const AddManualJournalEntryDialog({super.key});

  @override
  ConsumerState<AddManualJournalEntryDialog> createState() => _AddManualJournalEntryDialogState();
}

class _AddManualJournalEntryDialogState extends ConsumerState<AddManualJournalEntryDialog> {
  final _formKey = GlobalKey<FormState>();
  final _descController = TextEditingController();
  final _refController = TextEditingController();
  DateTime _date = DateTime.now();
  int? _costCenterId;
  
  final List<Map<String, dynamic>> _lines = [
    {'account_id': null, 'debit': 0.0, 'credit': 0.0},
    {'account_id': null, 'debit': 0.0, 'credit': 0.0},
  ];

  bool _isLoading = false;

  double get _totalDebit => _lines.fold(0.0, (sum, l) => sum + (double.tryParse(l['debit_str'] ?? '0') ?? 0.0));
  double get _totalCredit => _lines.fold(0.0, (sum, l) => sum + (double.tryParse(l['credit_str'] ?? '0') ?? 0.0));
  bool get _isBalanced => (_totalDebit - _totalCredit).abs() < 0.01;

  void _addLine() {
    setState(() => _lines.add({'account_id': null, 'debit': 0.0, 'credit': 0.0}));
  }

  void _removeLine(int index) {
    if (_lines.length > 2) {
      setState(() => _lines.removeAt(index));
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_totalDebit == 0 && _totalCredit == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingrese montos válidos')),
      );
      return;
    }
    if (!_isBalanced) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El asiento no está cuadrado (Débitos != Créditos)')),
      );
      return;
    }
    if (_lines.any((l) => l['account_id'] == null)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Seleccione una cuenta para todas las líneas')),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      final businessId = ref.read(businessProvider).value?.businessProfile?['id'] as int?;
      if (businessId == null) throw Exception('No se encontró el negocio');

      final formattedLines = _lines.map((l) => {
        'account_id': l['account_id'],
        'debit': double.tryParse(l['debit_str'] ?? '0') ?? 0.0,
        'credit': double.tryParse(l['credit_str'] ?? '0') ?? 0.0,
      }).toList();

      await ref.read(accountingServiceProvider).createJournalEntry(
        businessId: businessId,
        description: _descController.text.trim(),
        reference: _refController.text.trim(),
        costCenterId: _costCenterId,
        lines: formattedLines,
      );

      if (mounted) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Póliza/Asiento registrado')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final businessId = ref.watch(businessProvider).value?.businessProfile?['id'] as int?;
    final accountsFuture = businessId != null ? ref.watch(chartOfAccountsProvider(businessId)) : null;
    final costCentersFuture = businessId != null ? ref.watch(costCentersProvider(businessId)) : null;
    
    final theme = ShadTheme.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.colorScheme.background,
      appBar: AppBar(
        title: Text('Registrar Asiento Manual', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 18, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(icon: const Icon(HugeIcons.strokeRoundedCancel01), onPressed: () => Navigator.pop(context)),
        actions: [
          if (_isLoading)
            const Center(child: Padding(padding: EdgeInsets.only(right: 16), child: CircularProgressIndicator(strokeWidth: 2)))
          else
            TextButton(
              onPressed: _submit,
              child: const Text('Guardar', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header data
              _buildHeaderFields(theme, costCentersFuture),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                   Text('Líneas de Asiento', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 16, fontWeight: FontWeight.w600)),
                   ElevatedButton.icon(
                     onPressed: _addLine,
                     icon: const Icon(HugeIcons.strokeRoundedAdd01, size: 16),
                     label: const Text('Agregar Línea'),
                   ),
                ],
              ),
              const SizedBox(height: 12),
              
              // Lines
              ..._lines.asMap().entries.map((entry) => _buildLineCard(entry.key, entry.value, theme, accountsFuture)),
              
              const SizedBox(height: 32),
              
              // Totals summary
              _buildTotalsSummary(theme),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderFields(ShadThemeData theme, AsyncValue<List<CostCenter>>? costCentersFuture) {
    return Column(
      children: [
        TextFormField(
          controller: _descController,
          decoration: const InputDecoration(
            hintText: 'Descripción de la póliza...',
            border: OutlineInputBorder(),
          ),
          textCapitalization: TextCapitalization.sentences,
          validator: (v) => v!.isEmpty ? 'Requerido' : null,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: _refController,
                decoration: const InputDecoration(
                  hintText: 'Referencia (Doc #)',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            GestureDetector(
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2030),
                );
                if (picked != null) setState(() => _date = picked);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  border: Border.all(color: theme.colorScheme.border),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(HugeIcons.strokeRoundedCalendar01, size: 16),
                    const SizedBox(width: 8),
                    Text(DateFormat('dd/MM/yyyy').format(_date)),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        costCentersFuture?.when(
          data: (list) => DropdownButtonFormField<int>(
            value: _costCenterId,
            decoration: const InputDecoration(
              labelText: 'Centro de Costos (Opcional)',
              border: OutlineInputBorder(),
            ),
            onChanged: (v) => setState(() => _costCenterId = v),
            items: list.map<DropdownMenuItem<int>>((c) => DropdownMenuItem<int>(value: c.id, child: Text(c.name))).toList(),
          ),
          loading: () => const Text('Cargando centros...'),
          error: (_, __) => const SizedBox(),
        ) ?? const SizedBox(),
      ],
    );
  }

  Widget _buildLineCard(int index, Map<String, dynamic> line, ShadThemeData theme, AsyncValue<List<Account>>? accountsFuture) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? CkColors.neutral0.withValues(alpha: 0.03) : CkColors.neutral500.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.border.withValues(alpha: 0.5)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: accountsFuture?.when(
                  data: (list) => DropdownButtonFormField<int>(
                    value: line['account_id'],
                    decoration: const InputDecoration(
                      labelText: 'Seleccionar cuenta',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) => setState(() => line['account_id'] = v),
                    items: list.map<DropdownMenuItem<int>>((a) => DropdownMenuItem<int>(
                      value: a.id, 
                      child: Text('[${a.code}] ${a.name}', overflow: TextOverflow.ellipsis),
                    )).toList(),
                  ),
                  loading: () => const CircularProgressIndicator(),
                  error: (_, __) => const Text('Error al cargar cuentas'),
                ) ?? const SizedBox(),
              ),
              if (_lines.length > 2)
                IconButton(
                  icon: const Icon(HugeIcons.strokeRoundedDelete01, color: CkColors.error500, size: 20),
                  onPressed: () => _removeLine(index),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  decoration: const InputDecoration(
                    labelText: 'Débito \$',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (v) => setState(() => line['debit_str'] = v),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  decoration: const InputDecoration(
                    labelText: 'Crédito \$',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (v) => setState(() => line['credit_str'] = v),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTotalsSummary(ShadThemeData theme) {
    final balanced = _isBalanced;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: balanced ? CkColors.success500.withValues(alpha: 0.1) : CkColors.error500.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: balanced ? CkColors.success500.withValues(alpha: 0.3) : CkColors.error500.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Total Débitos:', style: TextStyle(fontWeight: FontWeight.w600)),
              Text('\$${_totalDebit.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Total Créditos:', style: TextStyle(fontWeight: FontWeight.w600)),
              Text('\$${_totalCredit.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          const Divider(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(balanced ? 'Asiento Cuadrado' : 'Diferencia:', 
                  style: TextStyle(fontWeight: FontWeight.w900, color: balanced ? CkColors.success500 : CkColors.error500)),
              if (!balanced)
                Text('\$${(_totalDebit - _totalCredit).abs().toStringAsFixed(2)}', 
                    style: const TextStyle(fontWeight: FontWeight.w900, color: CkColors.error500)),
              if (balanced)
                const Icon(HugeIcons.strokeRoundedCheckmarkCircle01, color: CkColors.success500),
            ],
          ),
        ],
      ),
    );
  }
}
