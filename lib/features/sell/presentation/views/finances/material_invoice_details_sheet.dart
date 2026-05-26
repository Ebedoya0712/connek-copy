import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:intl/intl.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class MaterialInvoiceDetailsSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic> invoice;

  const MaterialInvoiceDetailsSheet({super.key, required this.invoice});

  @override
  ConsumerState<MaterialInvoiceDetailsSheet> createState() =>
      _MaterialInvoiceDetailsSheetState();
}

class _MaterialInvoiceDetailsSheetState
    extends ConsumerState<MaterialInvoiceDetailsSheet> {
  
  String? _fileUrl;

  @override
  void initState() {
    super.initState();
    _resolveFileUrl();
  }

  void _resolveFileUrl() {
    final path = widget.invoice['file_path'];
    if (path != null && path.toString().isNotEmpty) {
      if (path.toString().startsWith('http')) {
        setState(() {
          _fileUrl = path;
        });
      } else {
        final url = Supabase.instance.client.storage
            .from('business')
            .getPublicUrl(path);
        setState(() {
          _fileUrl = url;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final secondaryTextColor = isDark
        ? CkColors.neutral400
        : CkColors.neutral500;

    // Data
    final invoice = widget.invoice;
    final supplierName = invoice['supplier_name']?.toString() ?? 'Proveedor Desconocido';
    final invoiceNumber = invoice['invoice_number']?.toString() ?? 'N/A';
    
    // Amount formatting
    double parsedAmount = 0.0;
    if (invoice['total_amount_cents'] != null) {
      parsedAmount = (invoice['total_amount_cents'] as num).toDouble() / 100.0;
    } else if (invoice['amount_cents'] != null) {
      parsedAmount = (invoice['amount_cents'] as num).toDouble() / 100.0;
    } else if (invoice['total_price'] != null) {
      parsedAmount = (invoice['total_price'] as num).toDouble();
    }
    
    final currency = invoice['currency']?.toString() ?? 'USD';
    final amountFormatted = NumberFormat.currency(
      symbol: '\$',
      decimalDigits: 2,
    ).format(parsedAmount);

    // Date
    DateTime? invoiceDate;
    final rawDateStr = invoice['invoice_date'] ?? invoice['created_at'];
    if (rawDateStr != null) {
      invoiceDate = DateTime.tryParse(rawDateStr.toString());
    }
    final dateFormatted = invoiceDate != null
        ? DateFormat('dd MMMM yyyy').format(invoiceDate)
        : 'Fecha no disponible';

    final notes = invoice['notes']?.toString() ?? '';

    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: isDark ? CkColors.white24 : CkColors.neutral300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Factura de Gasto / Material',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 14,
                                color: secondaryTextColor,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              supplierName,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 24,
                                color: textColor,
                                fontWeight: FontWeight.w700,
                                height: 1.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: CkColors.info500.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          amountFormatted,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: CkColors.info500,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Details grid
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isDark ? CkBnk.bnk1 : CkColors.neutral50,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark ? CkColors.white10 : CkColors.neutral200!,
                      ),
                    ),
                    child: Column(
                      children: [
                        _buildDetailRow(
                          'No. Factura',
                          invoiceNumber,
                          HugeIcons.strokeRoundedTag01,
                          textColor,
                          secondaryTextColor,
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Divider(height: 1),
                        ),
                        _buildDetailRow(
                          'Fecha',
                          dateFormatted,
                          HugeIcons.strokeRoundedCalendar01,
                          textColor,
                          secondaryTextColor,
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Divider(height: 1),
                        ),
                        _buildDetailRow(
                          'Moneda',
                          currency,
                          HugeIcons.strokeRoundedMoney01,
                          textColor,
                          secondaryTextColor,
                        ),
                        if (notes.isNotEmpty) ...[
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Divider(height: 1),
                          ),
                          _buildDetailRow(
                            'Notas',
                            notes,
                            HugeIcons.strokeRoundedNote01,
                            textColor,
                            secondaryTextColor,
                          ),
                        ]
                      ],
                    ),
                  ),

                  const SizedBox(height: 32),

                  // View attachment button
                  if (_fileUrl != null)
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          final uri = Uri.parse(_fileUrl!);
                          if (await canLaunchUrl(uri)) {
                            await launchUrl(uri);
                          }
                        },
                        icon: const Icon(HugeIcons.strokeRoundedAttachment01, size: 20),
                        label: Text(
                          'Ver Factura Original (Escaneada)',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral100,
                          foregroundColor: textColor,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),

                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, IconData icon, Color textColor, Color secondaryTextColor) {
    return Row(
      children: [
        Icon(icon, size: 18, color: secondaryTextColor),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 13,
            color: secondaryTextColor,
            fontWeight: FontWeight.w500,
          ),
        ),
        const Spacer(),
        Text(
          value,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 14,
            color: textColor,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
