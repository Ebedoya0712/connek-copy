import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/theme/app_tokens.dart';
import '../views/finances/business_invoice_details_sheet.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';
import 'package:connek_frontend/core/ui/animations/animations.dart';

/// Page shown when a client opens an invoice deeplink from email.
/// Deeplink: io.supabase.connek://invoice/accept?invoice_id=123&token=...
class InvoiceAcceptPage extends ConsumerStatefulWidget {
  final int invoiceId;
  final String token;

  const InvoiceAcceptPage({
    super.key,
    required this.invoiceId,
    required this.token,
  });

  @override
  ConsumerState<InvoiceAcceptPage> createState() => _InvoiceAcceptPageState();
}

class _InvoiceAcceptPageState extends ConsumerState<InvoiceAcceptPage> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _invoice;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadInvoice());
  }

  Future<void> _loadInvoice() async {
    try {
      final supabase = Supabase.instance.client;

      // Fetch invoice with business join for display
      final row = await supabase
          .from('invoices')
          .select('*, client:client_id(id, first_name, last_name, email, phone, photo_id)')
          .eq('id', widget.invoiceId)
          .maybeSingle();

      if (row == null) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error = 'Factura no encontrada';
        });
        return;
      }

      // Build display map
      final client = row['client'] as Map?;
      final clientName = client != null
          ? '${client['first_name'] ?? ''} ${client['last_name'] ?? ''}'.trim()
          : 'Cliente';

      final amountCents = (row['amount_cents'] as num?)?.toInt() ?? 0;
      final dateStr = row['created_at'] as String?;

      // Normalise line_items
      dynamic rawLineItems = row['line_items'];
      if (rawLineItems is String && rawLineItems.isNotEmpty) {
        try {
          rawLineItems = jsonDecode(rawLineItems);
        } catch (_) {
          rawLineItems = null;
        }
      }

      final invoice = <String, dynamic>{
        'id': row['invoice_number'] ??
            '#INV-${(row['id'] ?? 0).toString().padLeft(6, '0')}',
        'raw_id': row['id'],
        'business_id': row['business_id'],
        'client_id': row['client_id'],
        'raw_status': row['status'] ?? 'pending',
        'raw_amount_cents': amountCents,
        'taxAmountCents': (row['tax_amount_cents'] as num?)?.toInt() ?? 0,
        'isTaxApplied': row['is_tax_applied'] ?? false,
        'document_type': row['document_type'] ?? 'factura',
        'status': row['status'] ?? 'pending',
        'paid': (row['status']?.toString().toLowerCase() == 'paid' ||
            row['status']?.toString().toLowerCase() == 'pagada'),
        'client_name': clientName.isEmpty ? 'Cliente' : clientName,
        'client': client,
        'title': row['description']?.toString() ?? '',
        'line_items': rawLineItems is List ? rawLineItems : null,
        'rawDate': dateStr,
        'amount': NumberFormat.currency(
          symbol: '\$',
          decimalDigits: 2,
        ).format(amountCents / 100),
      };

      if (!mounted) return;
      setState(() {
        _loading = false;
        _invoice = invoice;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.darkBackground : AppColors.lightBackground;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral800;

    // Already loaded — show the full invoice details sheet directly
    if (_invoice != null) {
      return BusinessInvoiceDetailsSheet(invoice: _invoice!);
    }

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: CkPageEntry(
        child: Center(
          child: _loading
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 24),
                    Text(
                      'Cargando factura...',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 16,
                        color: textColor.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                )
              : Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        HugeIcons.strokeRoundedAlert01,
                        size: 48,
                        color: CkColors.error500,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _error ?? 'Error desconocido',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 16,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(height: 24),
                      ElevatedButton(
                        onPressed: () => context.go('/'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: CkColors.info500,
                          foregroundColor: CkColors.neutral0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text('Ir al inicio'),
                      ),
                    ],
                  ),
                ),
        ),
        ),
      ),
    );
  }
}
