import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';

import '../../../providers/business_provider.dart';
import '../../../../../leads/models/lead_model.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

const _kIndigo = CkColors.primary500;
const _kGreen = CkColors.success500;

/// One-shot invoicing from a lead. Opens as a bottom sheet, asks for amount +
/// description + due date, calls `POST /leads/{id}/invoice`, marks the lead
/// as "Ganado" and closes.
class QuickInvoiceSheet extends ConsumerStatefulWidget {
  final Lead lead;

  const QuickInvoiceSheet({super.key, required this.lead});

  static Future<bool?> show(BuildContext context, {required Lead lead}) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: QuickInvoiceSheet(lead: lead),
      ),
    );
  }

  @override
  ConsumerState<QuickInvoiceSheet> createState() => _QuickInvoiceSheetState();
}

class _QuickInvoiceSheetState extends ConsumerState<QuickInvoiceSheet> {
  final _amountCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  DateTime _dueDate = DateTime.now().add(const Duration(days: 7));
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    // Prefill description with the lead's request description if short.
    final raw = widget.lead.requestDescription;
    if (raw.isNotEmpty && raw.length <= 120) {
      _descCtrl.text = raw;
    } else {
      _descCtrl.text = 'Servicios';
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  double? _parsedAmount() {
    final raw = _amountCtrl.text.trim().replaceAll(',', '.');
    return double.tryParse(raw);
  }

  Future<void> _submit() async {
    final amount = _parsedAmount();
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa un monto válido')),
      );
      return;
    }
    setState(() => _saving = true);
    final res = await ref.read(businessProvider.notifier).quickInvoiceLead(
          leadId: widget.lead.id,
          amount: amount,
          description: _descCtrl.text.trim(),
          dueDate: _dueDate.toUtc().toIso8601String(),
        );
    if (!mounted) return;
    setState(() => _saving = false);

    if (res != null) {
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '✓ Factura generada por \$${amount.toStringAsFixed(2)}',
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600),
          ),
          backgroundColor: _kGreen,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Error al generar la factura')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final clientName = [widget.lead.clientFirstName, widget.lead.clientLastName]
        .where((s) => s.isNotEmpty)
        .join(' ')
        .trim();

    return Container(
      padding: EdgeInsets.fromLTRB(
        20, 12, 20,
        20 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: CkColors.neutral400,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Title
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: _kGreen.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  HugeIcons.strokeRoundedReceiptDollar,
                  color: _kGreen,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Facturar ahora',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: isDark ? CkColors.neutral0 : CkColors.black87,
                      ),
                    ),
                    if (clientName.isNotEmpty)
                      Text(
                        'Para: $clientName',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 12,
                          color: CkColors.neutral500,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Amount (big & prominent)
          Text('Monto', style: _labelStyle()),
          const SizedBox(height: 6),
          TextField(
            controller: _amountCtrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: isDark ? CkColors.neutral0 : CkColors.black87,
            ),
            decoration: InputDecoration(
              prefixText: '\$ ',
              prefixStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: _kGreen,
              ),
              hintText: '0.00',
              filled: true,
              fillColor: isDark ? CkColors.neutral0.withValues(alpha: 0.04) : CkColors.neutral100,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            ),
          ),
          const SizedBox(height: 16),

          // Description
          Text('Descripción', style: _labelStyle()),
          const SizedBox(height: 6),
          TextField(
            controller: _descCtrl,
            maxLines: 2,
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14),
            decoration: InputDecoration(
              hintText: 'Servicios prestados…',
              hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500, fontSize: 13),
              filled: true,
              fillColor: isDark ? CkColors.neutral0.withValues(alpha: 0.04) : CkColors.neutral100,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            ),
          ),
          const SizedBox(height: 16),

          // Due date
          Text('Vencimiento', style: _labelStyle()),
          const SizedBox(height: 6),
          GestureDetector(
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _dueDate,
                firstDate: DateTime.now(),
                lastDate: DateTime.now().add(const Duration(days: 365)),
              );
              if (picked != null) setState(() => _dueDate = picked);
            },
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark ? CkColors.neutral0.withValues(alpha: 0.04) : CkColors.neutral100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(HugeIcons.strokeRoundedCalendar03, size: 16, color: CkColors.neutral600),
                  const SizedBox(width: 10),
                  Text(
                    _fmtDate(_dueDate),
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isDark ? CkColors.neutral0 : CkColors.black87,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    _daysUntil(_dueDate),
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12,
                      color: CkColors.neutral500,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // CTA
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _saving ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: _kGreen,
                foregroundColor: CkColors.neutral0,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
              icon: _saving
                  ? const SizedBox(
                      width: 18, height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation(CkColors.neutral0),
                      ),
                    )
                  : const Icon(HugeIcons.strokeRoundedCheckmarkCircle02, size: 18),
              label: Text(
                _saving ? 'Generando…' : 'Generar factura',
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              'El lead se marcará como Ganado automáticamente',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: CkColors.neutral500),
            ),
          ),
        ],
      ),
    );
  }

  String _fmtDate(DateTime d) {
    const months = ['ene', 'feb', 'mar', 'abr', 'may', 'jun',
                    'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  String _daysUntil(DateTime d) {
    final now = DateTime.now();
    final diff = DateTime(d.year, d.month, d.day)
        .difference(DateTime(now.year, now.month, now.day))
        .inDays;
    if (diff == 0) return 'Hoy';
    if (diff == 1) return 'Mañana';
    if (diff > 0) return 'En $diff días';
    return 'Hace ${-diff} d';
  }

  TextStyle _labelStyle() => TextStyle(fontFamily: 'GoogleSansFlex', 
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: CkColors.neutral600,
        letterSpacing: 0.3,
      );
}
