import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:printing/printing.dart';
import 'dart:typed_data';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:intl/intl.dart';
import 'dart:convert';

import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/features/chat/presentation/providers/chat_provider.dart';
import 'package:connek_frontend/features/auth/providers/accounts_provider.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/image_viewer.dart';
import 'invoice_payment_sheet.dart';
import 'business_invoice_sheet.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessInvoiceDetailsSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic> invoice;

  const BusinessInvoiceDetailsSheet({super.key, required this.invoice});

  @override
  ConsumerState<BusinessInvoiceDetailsSheet> createState() =>
      _BusinessInvoiceDetailsSheetState();
}

class _BusinessInvoiceDetailsSheetState
    extends ConsumerState<BusinessInvoiceDetailsSheet> {
  Uint8List? _pdfBytes;
  bool _isLoadingPdf = true;
  List<dynamic> _fullLineItems = [];
  Uint8List? _receiptPdfBytes;
  bool _localPaidOverride = false;

  bool get _isPaid {
    if (_localPaidOverride) return true;
    final status = (widget.invoice['raw_status'] ??
            widget.invoice['status'] ??
            '')
        .toString()
        .toLowerCase();
    final paidFlag = widget.invoice['paid'] == true;
    return paidFlag ||
        status == 'paid' ||
        status == 'pagada' ||
        status == 'completed';
  }

  @override
  void initState() {
    super.initState();
    _fetchPdfBytes();
  }

  Future<void> _shareInvoiceToChat() async {
    final invoice = widget.invoice;
    final rawId = invoice['raw_id'] ?? invoice['id'];
    if (rawId == null) return;
    final int invoiceId = int.tryParse(rawId.toString()) ?? 0;
    if (invoiceId == 0) return;

    final clientMap = invoice['client'] as Map?;
    final dynamic rawClientId = clientMap?['id'] ?? invoice['client_id'];
    final int? clientId = int.tryParse(rawClientId?.toString() ?? '');

    if (clientId == null || clientId == 0) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Error: Cliente no encontrado')));
      return;
    }

    final rawAmtStr = invoice['amount']?.toString().replaceAll(RegExp(r'[^\d.]'), '') ?? '0';
    final amount = double.tryParse(rawAmtStr) ?? 0.0;
    final description = invoice['title'] ?? invoice['serviceName'] ?? 'Service';
    final status = invoice['status']?.toString().toLowerCase() ?? 'pending';

    final businessData = await ref.read(businessProvider.future);
    final businessId = businessData.businessProfile?['id'] as int?;
    if (businessId == null) return;

    int? targetConvId;
    try {
      final convs = await ref.read(chatProvider.future);
      final match = convs.cast<ChatConversation?>().firstWhere(
            (c) => c != null && c.contactId == clientId,
            orElse: () => null,
          );
      targetConvId = match?.id;
    } catch (_) {}

    if (targetConvId == null) {
      try {
        targetConvId = await ref.read(chatProvider.notifier).createConversation(
              clientId: clientId,
              businessId: businessId,
            );
      } catch (_) {}
    }

    if (targetConvId != null) {
      final content = jsonEncode({
        'invoiceId': invoiceId,
        'amount': amount,
        'currency': 'USD',
        'description': description,
        'status': status,
        'created_at': DateTime.now().toIso8601String(),
      });
      await ref.read(chatProvider.notifier).sendMessage(
            targetConvId,
            content,
            contentType: 'invoice_request',
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Factura interactiva enviada al chat del cliente ✓'),
            backgroundColor: CkColors.success600,
            duration: Duration(seconds: 3),
          ),
        );
      }
    } else {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Error: No se pudo abrir chat con el cliente')));
    }
  }

  Future<void> _fetchPdfBytes() async {
    final rawId = widget.invoice['raw_id'] ?? widget.invoice['id'];

    if (rawId == null) {
      if (mounted) setState(() => _isLoadingPdf = false);
      return;
    }

    final invoiceId = rawId is int ? rawId : int.tryParse(rawId.toString());
    final businessId = (widget.invoice['business_id'] as num?)?.toInt() ??
        (ref.read(businessProvider).valueOrNull?.businessProfile?['id'] as num?)?.toInt();

    // Load line items from widget data or fetch from DB
    dynamic widgetItems = widget.invoice['line_items'];
    if (widgetItems is String && widgetItems.isNotEmpty) {
      try { widgetItems = jsonDecode(widgetItems); } catch (_) { widgetItems = null; }
    }
    if (widgetItems is List && widgetItems.isNotEmpty) {
      if (mounted) setState(() => _fullLineItems = widgetItems);
    } else if (invoiceId != null) {
      // Fetch from invoices table directly
      try {
        final row = await Supabase.instance.client
            .from('invoices')
            .select('line_items, description')
            .eq('id', invoiceId)
            .maybeSingle();
        if (row != null && mounted) {
          dynamic rawItems = row['line_items'];
          if (rawItems is String && rawItems.isNotEmpty) {
            try { rawItems = jsonDecode(rawItems); } catch (_) {}
          }
          if (rawItems is List && rawItems.isNotEmpty) {
            setState(() => _fullLineItems = rawItems);
          }
        }
      } catch (_) {}
    }

    // Fetch PDF from backend
    try {
      final repo = ref.read(businessRepositoryProvider);
      Uint8List? bytes;

      // Try invoice PDF endpoint (invoices table)
      if (businessId != null && invoiceId != null) {
        bytes = await repo.getInvoicePdfBytes(businessId, invoiceId);
      }

      bool isValid = false;
      if (bytes != null && bytes.length > 50) {
        final header = String.fromCharCodes(bytes.take(5));
        if (header.contains('%PDF')) {
          isValid = true;
        }
      }

      if (mounted) {
        if (isValid) {
          setState(() {
            _pdfBytes = bytes;
            _isLoadingPdf = false;
          });
        } else {
          // Fallback: generate local PDF
          final localBytes = await _generateLocalPdf();
          setState(() {
            _pdfBytes = localBytes;
            _isLoadingPdf = false;
          });
        }
      }
    } catch (e) {
      try {
        final localBytes = await _generateLocalPdf();
        if (mounted) {
          setState(() {
            _pdfBytes = localBytes;
            _isLoadingPdf = false;
          });
        }
      } catch (e2) {
        if (mounted) setState(() => _isLoadingPdf = false);
      }
    }
  }

  Future<Uint8List> _generateLocalPdf() async {
    final pdf = pw.Document();
    final inv = widget.invoice;
    final businessState = ref.read(businessProvider).value;
    final business = businessState?.businessProfile ?? inv['business'];
    final activeBiz = ref.read(activeBusinessProvider);

    final invNumber = inv['raw_id']?.toString().padLeft(6, '0') ??
        inv['id']?.toString().replaceAll('#INV-', '').replaceAll('#', '') ??
        '000000';

    final docType = (inv['document_type'] ?? 'factura').toString().toLowerCase();
    final docLabel = docType == 'estimacion' ? 'ESTIMACIÓN' : 'FACTURA';

    // Dates
    DateTime? issuedDate;
    final rawDateStr = inv['rawDate'] ?? inv['fullDate'] ?? inv['created_at'];
    if (rawDateStr != null) issuedDate = DateTime.tryParse(rawDateStr.toString());
    issuedDate ??= DateTime.now();
    final dueDate = issuedDate.add(const Duration(days: 30));
    final fmt2 = DateFormat('dd/MM/yyyy');

    // Business info
    final businessName = business?['name']?.toString() ?? inv['business_name']?.toString() ?? '';
    final businessEmail = business?['email']?.toString() ??
        (ref.read(businessProvider).value?.businessProfile?['email']?.toString() ?? '');
    final businessPhone = business?['phone']?.toString() ??
        (ref.read(businessProvider).value?.businessProfile?['phone']?.toString() ?? '');
    final businessAddress = business?['address']?.toString() ??
        (ref.read(businessProvider).value?.businessProfile?['address']?.toString() ?? '');

    // Client info
    final clientMap = inv['client'] as Map?;
    final clientName = (clientMap?['name'] ?? inv['client_name'] ?? 'Cliente').toString();
    final clientEmail = (clientMap?['email'] ?? '').toString();
    final clientPhone = (clientMap?['phone'] ?? '').toString();
    final clientAddress = (clientMap?['address'] ?? '').toString();

    // Fiscal
    final isFiscal = inv['isFiscal'] == true || inv['is_fiscal'] == true;
    final ncf = inv['ncf']?.toString() ?? '';
    final rnc = inv['rnc']?.toString() ?? '';

    // Resolve business logo
    pw.ImageProvider? businessLogo;
    try {
      String logoUrl = '';
      if (activeBiz?.profileImage != null) {
        logoUrl = _resolveBusinessImage({
          'profile_image': activeBiz?.profileImage,
          'id': activeBiz?.id,
        });
      } else if (business != null) {
        logoUrl = _resolveBusinessImage(business);
      }
      if (logoUrl.isNotEmpty) businessLogo = await networkImage(logoUrl);
    } catch (_) {}

    // Items
    final List<dynamic> items = _fullLineItems.isNotEmpty
        ? _fullLineItems
        : (inv['line_items'] as List<dynamic>? ?? [
            {
              'description': inv['title'] ?? 'Servicio',
              'quantity': 1,
              'unit_price': inv['amount'] ?? '0.00',
              'total_price': inv['amount'] ?? '0.00',
            },
          ]);

    // Totals
    final subTotal = items.fold(0.0, (s, i) => s + _itemTotal(i));
    final rawTaxCents = (inv['taxAmountCents'] ?? inv['tax_amount_cents'] ?? 0) as num;
    final taxVal = rawTaxCents / 100.0;
    final isTaxApplied = inv['isTaxApplied'] == true || taxVal > 0;
    final grandTotal = subTotal + taxVal;
    final fmtCurrency = NumberFormat.currency(symbol: '\$', decimalDigits: 2, locale: 'en_US');

    // Color palette
    const primaryColor = PdfColor.fromInt(0xFF1F2937);   // dark gray
    const accentColor = PdfColor.fromInt(0xFF4285F4);    // blue
    const lightGray = PdfColor.fromInt(0xFFF3F4F6);
    const mediumGray = PdfColor.fromInt(0xFF6B7280);
    const dividerColor = PdfColor.fromInt(0xFFE5E7EB);

    pw.Widget pdfCell(String text, {
      pw.TextStyle? style,
      pw.Alignment alignment = pw.Alignment.centerLeft,
      PdfColor? bg,
    }) {
      return pw.Container(
        alignment: alignment,
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        color: bg,
        child: pw.Text(text, style: style),
      );
    }

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(36, 36, 36, 36),
        build: (pw.Context ctx) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // ── HEADER ──────────────────────────────────────────────────
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  // Logo / business name
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        if (businessLogo != null)
                          pw.Container(
                            height: 52,
                            child: pw.Image(businessLogo, fit: pw.BoxFit.contain),
                          )
                        else
                          pw.Text(
                            businessName,
                            style: pw.TextStyle(
                              fontSize: 20,
                              fontWeight: pw.FontWeight.bold,
                              color: primaryColor,
                            ),
                          ),
                        pw.SizedBox(height: 6),
                        if (businessAddress.isNotEmpty)
                          pw.Text(businessAddress, style: pw.TextStyle(fontSize: 8, color: mediumGray)),
                        if (businessPhone.isNotEmpty)
                          pw.Text(businessPhone, style: pw.TextStyle(fontSize: 8, color: mediumGray)),
                        if (businessEmail.isNotEmpty)
                          pw.Text(businessEmail, style: pw.TextStyle(fontSize: 8, color: mediumGray)),
                      ],
                    ),
                  ),
                  // Invoice title + number
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        docLabel,
                        style: pw.TextStyle(
                          fontSize: 28,
                          fontWeight: pw.FontWeight.bold,
                          color: accentColor,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        '#$invNumber',
                        style: pw.TextStyle(
                          fontSize: 13,
                          fontWeight: pw.FontWeight.bold,
                          color: primaryColor,
                        ),
                      ),
                      pw.SizedBox(height: 8),
                      pw.Row(
                        children: [
                          pw.Text('Fecha:  ', style: pw.TextStyle(fontSize: 8, color: mediumGray)),
                          pw.Text(fmt2.format(issuedDate!), style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: primaryColor)),
                        ],
                      ),
                      pw.SizedBox(height: 2),
                      pw.Row(
                        children: [
                          pw.Text('Vence:  ', style: pw.TextStyle(fontSize: 8, color: mediumGray)),
                          pw.Text(fmt2.format(dueDate), style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: primaryColor)),
                        ],
                      ),
                      if (isFiscal && ncf.isNotEmpty) ...[
                        pw.SizedBox(height: 4),
                        pw.Text('NCF: $ncf', style: pw.TextStyle(fontSize: 7, color: mediumGray)),
                      ],
                    ],
                  ),
                ],
              ),

              pw.SizedBox(height: 20),
              pw.Divider(color: dividerColor, thickness: 1),
              pw.SizedBox(height: 12),

              // ── BILL TO / FROM ──────────────────────────────────────────
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('FACTURAR A', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: accentColor, letterSpacing: 1)),
                        pw.SizedBox(height: 4),
                        pw.Text(clientName, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: primaryColor)),
                        if (clientEmail.isNotEmpty)
                          pw.Text(clientEmail, style: pw.TextStyle(fontSize: 8, color: mediumGray)),
                        if (clientPhone.isNotEmpty)
                          pw.Text(clientPhone, style: pw.TextStyle(fontSize: 8, color: mediumGray)),
                        if (clientAddress.isNotEmpty)
                          pw.Text(clientAddress, style: pw.TextStyle(fontSize: 8, color: mediumGray)),
                        if (isFiscal && rnc.isNotEmpty)
                          pw.Text('RNC/Cédula: $rnc', style: pw.TextStyle(fontSize: 8, color: mediumGray)),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 40),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('DE PARTE DE', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: accentColor, letterSpacing: 1)),
                        pw.SizedBox(height: 4),
                        pw.Text(businessName, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: primaryColor)),
                        if (businessEmail.isNotEmpty)
                          pw.Text(businessEmail, style: pw.TextStyle(fontSize: 8, color: mediumGray)),
                        if (businessPhone.isNotEmpty)
                          pw.Text(businessPhone, style: pw.TextStyle(fontSize: 8, color: mediumGray)),
                        if (businessAddress.isNotEmpty)
                          pw.Text(businessAddress, style: pw.TextStyle(fontSize: 8, color: mediumGray)),
                      ],
                    ),
                  ),
                ],
              ),

              pw.SizedBox(height: 20),

              // ── ITEMS TABLE HEADER ───────────────────────────────────────
              pw.Container(
                decoration: const pw.BoxDecoration(color: primaryColor),
                child: pw.Row(
                  children: [
                    pw.Expanded(
                      flex: 5,
                      child: pdfCell(
                        'DESCRIPCIÓN',
                        style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                      ),
                    ),
                    pw.SizedBox(
                      width: 40,
                      child: pdfCell(
                        'CANT.',
                        alignment: pw.Alignment.center,
                        style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                      ),
                    ),
                    pw.SizedBox(
                      width: 70,
                      child: pdfCell(
                        'PRECIO UNIT.',
                        alignment: pw.Alignment.centerRight,
                        style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                      ),
                    ),
                    pw.SizedBox(
                      width: 70,
                      child: pdfCell(
                        'TOTAL',
                        alignment: pw.Alignment.centerRight,
                        style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                      ),
                    ),
                  ],
                ),
              ),

              // ── ITEMS TABLE ROWS ─────────────────────────────────────────
              ...items.asMap().entries.map((entry) {
                final idx = entry.key;
                final item = entry.value;
                final isEven = idx % 2 == 0;
                final rowBg = isEven ? lightGray : PdfColors.white;
                final unitP = _itemUnitPrice(item);
                final totP = _itemTotal(item);
                final qty = _itemQty(item);
                return pw.Container(
                  decoration: pw.BoxDecoration(color: rowBg),
                  child: pw.Row(
                    children: [
                      pw.Expanded(
                        flex: 5,
                        child: pw.Container(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          color: rowBg,
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text('${idx + 1}. ${_itemDesc(item)}',
                                style: pw.TextStyle(fontSize: 9, color: primaryColor)),
                              if (_itemDetail(item).isNotEmpty)
                                pw.Text(_itemDetail(item),
                                  style: pw.TextStyle(fontSize: 7, color: mediumGray,
                                    fontStyle: pw.FontStyle.italic)),
                            ],
                          ),
                        ),
                      ),
                      pw.SizedBox(
                        width: 40,
                        child: pdfCell(
                          '$qty',
                          alignment: pw.Alignment.center,
                          style: pw.TextStyle(fontSize: 9, color: mediumGray),
                        ),
                      ),
                      pw.SizedBox(
                        width: 70,
                        child: pdfCell(
                          fmtCurrency.format(unitP),
                          alignment: pw.Alignment.centerRight,
                          style: pw.TextStyle(fontSize: 9, color: mediumGray),
                        ),
                      ),
                      pw.SizedBox(
                        width: 70,
                        child: pdfCell(
                          fmtCurrency.format(totP),
                          alignment: pw.Alignment.centerRight,
                          style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: primaryColor),
                        ),
                      ),
                    ],
                  ),
                );
              }),

              pw.Divider(color: dividerColor, thickness: 0.5),
              pw.SizedBox(height: 8),

              // ── TOTALS ───────────────────────────────────────────────────
              pw.Align(
                alignment: pw.Alignment.centerRight,
                child: pw.SizedBox(
                  width: 200,
                  child: pw.Column(
                    children: [
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text('Subtotal:', style: pw.TextStyle(fontSize: 9, color: mediumGray)),
                          pw.Text(fmtCurrency.format(subTotal), style: pw.TextStyle(fontSize: 9, color: primaryColor)),
                        ],
                      ),
                      if (isTaxApplied) ...[
                        pw.SizedBox(height: 4),
                        pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          children: [
                            pw.Text('ITBIS (18%):', style: pw.TextStyle(fontSize: 9, color: mediumGray)),
                            pw.Text(fmtCurrency.format(taxVal), style: pw.TextStyle(fontSize: 9, color: primaryColor)),
                          ],
                        ),
                      ],
                      pw.SizedBox(height: 6),
                      pw.Divider(color: accentColor, thickness: 1),
                      pw.SizedBox(height: 4),
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text('TOTAL:', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: accentColor)),
                          pw.Text(fmtCurrency.format(grandTotal), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: accentColor)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              pw.Spacer(),

              // ── FOOTER ───────────────────────────────────────────────────
              pw.Divider(color: dividerColor, thickness: 1),
              pw.SizedBox(height: 6),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Expanded(
                    child: pw.Text(
                      (inv['terms'] as String?)?.isNotEmpty == true
                          ? inv['terms'] as String
                          : 'Gracias por su preferencia. Los honorarios y condiciones de pago quedan establecidos en el contrato o acuerdo previo al inicio del proyecto.',
                      style: pw.TextStyle(fontSize: 7, color: mediumGray, fontStyle: pw.FontStyle.italic),
                    ),
                  ),
                  pw.SizedBox(width: 16),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text('connek', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: accentColor)),
                      pw.Text('connek.app', style: pw.TextStyle(fontSize: 7, color: mediumGray)),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 4),
              pw.Center(
                child: pw.Text(
                  'Generado por Connek · connek.app',
                  style: pw.TextStyle(fontSize: 7, color: mediumGray),
                ),
              ),
            ],
          );
        },
      ),
    );
    return pdf.save();
  }

  Future<void> _printPdf() async {
    if (_pdfBytes != null) {
      final rawId = widget.invoice['raw_id'] ?? widget.invoice['id'];
      await Printing.layoutPdf(
        onLayout: (_) => _pdfBytes!,
        name: 'Factura ${rawId?.toString() ?? ''}',
      );
    }
  }

  String _resolveClientImage(dynamic clientData) {
    if (clientData == null) return '';
    if (clientData is String) {
      if (clientData.startsWith('http')) return clientData;
      return Supabase.instance.client.storage
          .from('client')
          .getPublicUrl(clientData);
    }

    if (clientData is Map) {
      String? path =
          clientData['image'] ??
          clientData['photo_id'] ??
          clientData['profile_url'];
      if (path == null || path.isEmpty) return '';
      if (path.startsWith('http')) return path;

      if (!path.contains('/') && clientData['id'] != null) {
        path = '${clientData['id']}/$path';
      }
      return Supabase.instance.client.storage.from('client').getPublicUrl(path);
    }
    return '';
  }

  String _resolveBusinessImage(dynamic businessData) {
    if (businessData == null) return '';
    if (businessData is Map) {
      String? path = businessData['profile_image'] ?? businessData['image'];
      if (path == null || path.isEmpty) return '';
      if (path.startsWith('http')) return path;

      if (!path.contains('/') && businessData['id'] != null) {
        path = '${businessData['id']}/$path';
      }
      return Supabase.instance.client.storage
          .from('business_profile')
          .getPublicUrl(path);
    }
    return '';
  }

  // ── Line-item field normalizers (handle both API and direct-DB formats) ──────
  String _itemDesc(dynamic item) {
    final t = item['title']?.toString() ?? '';
    if (t.isNotEmpty) return t;
    final d = item['description']?.toString() ?? '';
    if (d.isNotEmpty) return d;
    return item['name']?.toString() ?? '';
  }

  /// Returns the detail/sub-description or empty string when none.
  String _itemDetail(dynamic item) {
    final detail = item['detail']?.toString() ?? '';
    if (detail.isNotEmpty) return detail;
    // Backwards compat: if description differs from title, treat it as detail
    final desc = item['description']?.toString() ?? '';
    final title = _itemDesc(item);
    if (desc.isNotEmpty && desc != title) return desc;
    return '';
  }

  int _itemQty(dynamic item) =>
      ((item['quantity'] ?? item['qty'] ?? 1) as num).toInt();

  double _itemUnitPrice(dynamic item) {
    final raw = item['unit_price'] ?? item['price'];
    if (raw is num) return raw.toDouble();
    return double.tryParse(raw?.toString() ?? '') ?? 0.0;
  }

  double _itemTotal(dynamic item) {
    final raw = item['total_price'];
    if (raw is num) return raw.toDouble();
    final t = double.tryParse(raw?.toString() ?? '');
    if (t != null) return t;
    return _itemUnitPrice(item) * _itemQty(item);
  }
  // ────────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final secondaryTextColor = isDark
        ? CkColors.neutral400
        : CkColors.neutral500;
    final primaryBlue = CkColors.info500;

    // Data
    final invoice = widget.invoice;
    final invoiceNumber = invoice['id']
            ?.toString()
            .replaceAll('#INV-', '')
            .replaceAll('INV-', '') ??
        '000000';
    final rawAmountCents = (invoice['raw_amount_cents'] as num?)?.toInt();
    final parsedAmount = rawAmountCents != null
        ? rawAmountCents / 100.0
        : double.tryParse(
                (invoice['amount'] ?? '')
                    .toString()
                    .replaceAll('\$', '')
                    .replaceAll(',', '')
                    .trim(),
              ) ??
              0.0;
    final amount = NumberFormat.currency(
      symbol: '\$',
      decimalDigits: 2,
    ).format(parsedAmount);

    // Dates — try rawDate (ISO string added in business_invoices_widget), then fullDate for compat
    DateTime? createdDate;
    final rawDateStr = invoice['rawDate'] ?? invoice['fullDate'] ?? invoice['created_at'];
    if (rawDateStr != null) {
      createdDate = DateTime.tryParse(rawDateStr.toString());
    }

    final issuedDate = createdDate != null
        ? DateFormat('MMMM dd, yyyy').format(createdDate)
        : 'Unknown Date';

    // Mock Due Date logic: +30 days from issued or use 'expiring' if available
    // invoice map from widget doesn't strictly have expiring, but the quote object might have.
    // For now, we fallback to issued + 30 days.
    final dueDateObj = createdDate?.add(const Duration(days: 30));
    final dueDate = dueDateObj != null
        ? DateFormat('MMMM dd, yyyy').format(dueDateObj)
        : 'Unknown Date';

    // Support both flat keys (from _buildInvoices) and nested 'client' map
    final clientMap = invoice['client'] as Map?;
    final clientName = (clientMap?['name'] ?? invoice['client_name'] ?? 'Cliente').toString();
    // Resolving Client Email
    final clientEmail =
        (clientMap?['email']?.toString().isNotEmpty == true)
            ? clientMap!['email'].toString()
            : '';

    final clientPhone = (clientMap?['phone'] ?? '').toString();
    final clientAddress = (clientMap?['address'] ?? '').toString();

    final businessState = ref.watch(businessProvider);
    final businessProfile = businessState.value?.businessProfile;

    final businessName =
        businessProfile?['name']?.toString() ??
        invoice['business_name']?.toString() ??
        '';

    final businessEmail =
        businessProfile?['email']?.toString() ?? '';
    final businessPhone =
        businessProfile?['phone']?.toString() ?? '';
    final businessAddress =
        businessProfile?['address']?.toString() ?? '';

    // Get active business for direct image access
    final activeBiz = ref.watch(activeBusinessProvider);

    // Images
    String businessImage = '';
    // Priority to active business provider
    if (activeBiz?.profileImage != null) {
      businessImage = _resolveBusinessImage({
        'profile_image': activeBiz?.profileImage,
        'id': activeBiz?.id,
      });
    } else if (businessProfile != null) {
      businessImage = _resolveBusinessImage(businessProfile);
    } else {
      businessImage = _resolveBusinessImage(invoice['business']);
    }

    final clientImage = _resolveClientImage(invoice['client'] ?? invoice['client_image']);


    // Use freshly-fetched line_items from getFullQuote; fallback to widget data or single-item
    List<dynamic> items = _fullLineItems;
    if (items.isEmpty) {
      dynamic rawItems = invoice['line_items'];
      if (rawItems is String && rawItems.isNotEmpty) {
        try { rawItems = jsonDecode(rawItems); } catch (_) { rawItems = null; }
      }
      items = rawItems is List ? rawItems : [
        {
          'description': invoice['title'] ?? invoice['serviceName'] ?? 'Service',
          'quantity': 1,
          'unit_price': invoice['subtotal'] ?? amount,
          'total_price': invoice['subtotal'] ?? amount,
        },
      ];
    }

    return Scaffold(
      backgroundColor: backgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            // Top Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Back Button (Left)
                  ElevatedButton.icon(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: CkBnk.bnk2,
                      foregroundColor: CkColors.neutral0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      elevation: 0,
                    ),
                    icon: const Icon(HugeIcons.strokeRoundedArrowLeft01, size: 16),
                    label: Text(
                      'Back',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 13,
                        fontWeight: FontWeight.normal,
                      ),
                    ),
                  ),

                  // Right side: title + paid badge
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (_isPaid)
                          Container(
                            margin: const EdgeInsets.only(right: 8),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: CkColors.success600.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                  color: CkColors.success600.withValues(alpha: 0.4)),
                            ),
                            child: Text(
                              '✓ PAGADA',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: CkColors.success600,
                              ),
                            ),
                          )
                        else
                          // Edit button
                          IconButton(
                            tooltip: 'Editar factura',
                            onPressed: () async {
                              final result = await showModalBottomSheet<dynamic>(
                                context: context,
                                isScrollControlled: true,
                                useRootNavigator: true,
                                backgroundColor: Colors.transparent,
                                builder: (_) => BusinessInvoiceSheet(
                                  initialData: widget.invoice,
                                ),
                              );
                              if (!mounted) return;
                              if (result is Map && result['refreshInvoices'] == true) {
                                // Propagate the refresh signal and close details sheet
                                Navigator.pop(context, result);
                              }
                            },
                            icon: Icon(
                              HugeIcons.strokeRoundedEdit01,
                              color: textColor.withValues(alpha: 0.7),
                              size: 20,
                            ),
                          ),
                        Text(
                          'Factura #$invoiceNumber',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: textColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 10),
                    // Top Cards Row
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Left Card: Logo
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: isDark ? CkBnk.bnk1
                                    : CkColors.neutral0,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: CkColors.neutral500.withValues(alpha: 0.1),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: CkColors.black12,
                                    blurRadius: 10,
                                    offset: Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Center(
                                child: businessImage.isNotEmpty
                                    ? Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Expanded(
                                            child: AppImageViewer.wrap(
                                              context: context,
                                              url: businessImage,
                                              child: CachedNetworkImage(
                                                imageUrl: businessImage,
                                                fit: BoxFit.contain,
                                                errorWidget: (_, _, _) =>
                                                    const Icon(
                                                      HugeIcons.strokeRoundedAlert01,
                                                      color: CkColors.error500,
                                                    ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            businessName,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                              fontWeight: FontWeight.bold,
                                              fontSize: 14,
                                              color: textColor,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      )
                                    : Text(
                                        businessName,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                          fontWeight: FontWeight.bold,
                                          fontSize: 18,
                                          color: textColor,
                                        ),
                                      ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          // Right Card: Client & Total
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: isDark ? CkBnk.bnk1
                                    : CkColors.neutral0,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: CkColors.neutral500.withValues(alpha: 0.1),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: CkColors.black12,
                                    blurRadius: 10,
                                    offset: Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      CircleAvatar(
                                        radius: 10,
                                        backgroundImage: clientImage.isNotEmpty
                                            ? CachedNetworkImageProvider(
                                                clientImage,
                                              )
                                            : null,
                                        backgroundColor: CkColors.neutral200,
                                        child: clientImage.isEmpty
                                            ? Icon(
                                                HugeIcons.strokeRoundedUser,
                                                size: 12,
                                                color: CkColors.neutral500,
                                              )
                                            : null,
                                      ),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          clientName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12,
                                            color: textColor,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    "Total amount:",
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: 10,
                                      color: secondaryTextColor,
                                    ),
                                  ),
                                  Text(
                                    amount.replaceAll('\$', ''),
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontWeight: FontWeight.bold,
                                      fontSize: 22,
                                      color: textColor,
                                    ),
                                  ),
                                  Text(
                                    "\$ USD",
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: 10,
                                      color: secondaryTextColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Pills Row
                    // Invoice Number Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        vertical: 16,
                        horizontal: 24,
                      ),
                      decoration: BoxDecoration(
                        color: isDark ? CkBnk.bnk1
                            : CkColors.neutral100,
                        borderRadius: BorderRadius.circular(50), // Pill shape
                      ),
                      child: Column(
                        children: [
                          Text(
                            "Invoice Number",
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 12,
                              color: secondaryTextColor,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "#$invoiceNumber",
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 24, // Large
                              fontWeight: FontWeight.bold,
                              color: textColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Dates Card (Issued / Due)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        vertical: 20,
                        horizontal: 24,
                      ),
                      decoration: BoxDecoration(
                        color: isDark ? CkBnk.bnk1
                            : CkColors.neutral100,
                        borderRadius: BorderRadius.circular(50),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // Issued
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  "Issued:",
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 12,
                                    color: secondaryTextColor,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  issuedDate,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: textColor,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          // Due
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  "Due date:",
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 12,
                                    color: secondaryTextColor,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  dueDate,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: textColor,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),

                    const SizedBox(height: 24),

                    // Addresses Cards
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Client Card
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: isDark ? CkBnk.bnk1
                                  : CkColors.neutral100,
                              borderRadius: BorderRadius.circular(30),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  clientName,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                    color: textColor,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  [clientPhone, clientEmail, clientAddress]
                                      .where((s) => s.isNotEmpty)
                                      .join('\n'),
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 11,
                                    color: secondaryTextColor,
                                    height: 1.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Business Card
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: isDark ? CkBnk.bnk1
                                  : CkColors.neutral100,
                              borderRadius: BorderRadius.circular(30),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  businessName,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                    color: textColor,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  "$businessPhone\n$businessEmail\n$businessAddress",
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 11,
                                    color: secondaryTextColor,
                                    height: 1.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),

                    // Table
                    // Header
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: Text(
                            "Description",
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 11,
                              color: secondaryTextColor,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 1,
                          child: Text(
                            "Qty",
                            textAlign: TextAlign.center,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 11,
                              color: secondaryTextColor,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            "Price",
                            textAlign: TextAlign.right,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 11,
                              color: secondaryTextColor,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            "Total",
                            textAlign: TextAlign.right,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 11,
                              color: secondaryTextColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Divider(height: 1, color: CkColors.neutral500.withValues(alpha: 0.2)),
                    const SizedBox(height: 12),

                    // Items
                    ...items.asMap().entries.map(
                      (entry) {
                        final idx = entry.key;
                        final item = entry.value;
                        final unitP = _itemUnitPrice(item);
                        final totalP = _itemTotal(item);
                        final qty = _itemQty(item);
                        final fmt = NumberFormat.currency(symbol: '\$', decimalDigits: 2, locale: 'en_US');
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Index
                              SizedBox(
                                width: 22,
                                child: Text(
                                  '${idx + 1}.',
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: secondaryTextColor),
                                ),
                              ),
                              Expanded(
                                flex: 3,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      _itemDesc(item),
                                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: textColor,
                                      ),
                                    ),
                                    if (_itemDetail(item).isNotEmpty)
                                      Text(
                                        _itemDetail(item),
                                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                          fontSize: 10,
                                          color: secondaryTextColor,
                                          height: 1.3,
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                  ],
                                ),
                              ),
                              Expanded(
                                flex: 1,
                                child: Text(
                                  '$qty',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 12,
                                    color: secondaryTextColor,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  fmt.format(unitP),
                                  textAlign: TextAlign.right,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 12,
                                    color: secondaryTextColor,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  fmt.format(totalP),
                                  textAlign: TextAlign.right,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: primaryBlue,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),

                    const SizedBox(height: 16),
                    Divider(height: 1, color: CkColors.neutral500.withValues(alpha: 0.2)),
                    const SizedBox(height: 16),

                    // Total
                    // Tax Breakdown & Total (using actual stored tax data)
                    Builder(
                      builder: (ctx) {
                        final currencyFormat = NumberFormat.currency(
                          symbol: '\$',
                          decimalDigits: 2,
                          locale: 'en_US',
                        );

                        // Sum items for subtotal; fall back to stored total if no items
                        double subTotalVal = items.fold(0.0, (s, i) => s + _itemTotal(i));
                        if (subTotalVal == 0.0) {
                          final cleanAmount = amount.replaceAll(RegExp(r'[^0-9.]'), '');
                          subTotalVal = double.tryParse(cleanAmount) ?? 0.0;
                        }

                        // Use stored taxAmountCents; fall back to 0 (no tax shown)
                        final rawTaxCents = (invoice['taxAmountCents'] ?? invoice['tax_amount_cents'] ?? 0) as num;
                        final taxVal = rawTaxCents / 100.0;
                        final isTaxApplied = invoice['isTaxApplied'] == true || taxVal > 0;
                        final totalVal = subTotalVal + taxVal;

                        // Compute tax rate label for display
                        String taxLabel = 'ITBIS';
                        if (isTaxApplied && subTotalVal > 0) {
                          final rate = (taxVal / subTotalVal * 100).round();
                          taxLabel = 'ITBIS ($rate%)';
                        }

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Text(
                                  "Sub-Total:",
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 12,
                                    color: secondaryTextColor,
                                  ),
                                ),
                                const SizedBox(width: 20),
                                SizedBox(
                                  width: 100,
                                  child: Text(
                                    currencyFormat.format(subTotalVal),
                                    textAlign: TextAlign.right,
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: textColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (isTaxApplied) ...[
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Text(
                                    "$taxLabel:",
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: 12,
                                      color: secondaryTextColor,
                                    ),
                                  ),
                                  const SizedBox(width: 20),
                                  SizedBox(
                                    width: 100,
                                    child: Text(
                                      currencyFormat.format(taxVal),
                                      textAlign: TextAlign.right,
                                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: textColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Text(
                                  "Total:",
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 12,
                                    color: secondaryTextColor,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(width: 20),
                                SizedBox(
                                  width: 120,
                                  child: Text(
                                    currencyFormat.format(totalVal),
                                    textAlign: TextAlign.right,
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                      color: primaryBlue,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),

                    const SizedBox(height: 24),

                    // Terms & QR
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 3,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "Terms & Conditions:",
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: textColor,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                (widget.invoice['terms'] as String?)?.isNotEmpty == true
                                    ? widget.invoice['terms'] as String
                                    : "Fees and payment terms will be established in the contract or agreement prior to the commencement of the project.",
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 10,
                                  color: secondaryTextColor,
                                  height: 1.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          flex: 1,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              QrImageView(
                                data: 'invoice-$invoiceNumber',
                                size: 40,
                                padding: EdgeInsets.zero,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                "connek",
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: textColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),

                    const SizedBox(height: 8),

                    // ── PAY BUTTON (only when unpaid) ──────────────────
                    if (!_isPaid) ...[  
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            final rawAmountStr = invoice['amount']
                                ?.toString()
                                .replaceAll(RegExp(r'[^\d.]'), '') ?? '0';
                            final rawAmount =
                                double.tryParse(rawAmountStr) ?? 0.0;

                            final result =
                                await showModalBottomSheet<Map<String, dynamic>?>(
                              context: context,
                              isScrollControlled: true,
                              backgroundColor: Colors.transparent,
                              builder: (_) => DraggableScrollableSheet(
                                initialChildSize: 0.75,
                                minChildSize: 0.5,
                                maxChildSize: 0.95,
                                expand: false,
                                builder: (ctx, scroll) => InvoicePaymentSheet(
                                  invoice: invoice,
                                  amount: rawAmount,
                                  onPaymentSuccess: () {
                                    if (mounted) {
                                      setState(() =>
                                          _localPaidOverride = true);
                                    }
                                  },
                                ),
                              ),
                            );

                            if (result != null && result['success'] == true) {
                              if (mounted) {
                                setState(() {
                                  _localPaidOverride = true;
                                  if (result['receiptPdf'] is Uint8List) {
                                    _receiptPdfBytes =
                                        result['receiptPdf'] as Uint8List;
                                  }
                                });
                              }
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: CkColors.info500,
                            foregroundColor: CkColors.neutral0,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(30),
                            ),
                            elevation: 0,
                          ),
                          icon: const Icon(HugeIcons.strokeRoundedCreditCard),
                          label: Text(
                            'Pagar Factura',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // PDF Preview
                    Container(
                      height: 400,
                      decoration: BoxDecoration(
                        color: CkColors.neutral100,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: CkColors.neutral300!),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: _isLoadingPdf
                            ? const Center(child: CircularProgressIndicator())
                            : _pdfBytes != null
                            ? PdfPreview(
                                build: (format) => _pdfBytes!,
                                useActions: false,
                                scrollViewDecoration: BoxDecoration(
                                  color: CkColors.neutral100,
                                ),
                                allowPrinting: false,
                                allowSharing: false,
                                canChangeOrientation: false,
                                canChangePageFormat: false,
                              )
                            : const Center(child: Text("Preview unavailable")),
                      ),
                    ),

                    const SizedBox(height: 20),
                    
                    // Share in Chat button
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _shareInvoiceToChat,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: CkColors.primary50, // Light blue tint
                          foregroundColor: CkColors.info600, // Primary blue
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30),
                          ),
                          elevation: 0,
                        ),
                        icon: const Icon(HugeIcons.strokeRoundedMessage01),
                        label: Text(
                          'Compartir Factura en Chat',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Download Invoice PDF button
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _printPdf,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: CkBnk.bnk2,
                          foregroundColor: CkColors.neutral0,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30),
                          ),
                        ),
                        icon: const Icon(HugeIcons.strokeRoundedDownload01),
                        label: Text(
                          'Descargar PDF',
                          style:
                              TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),

                    // ── RECEIPT DOWNLOAD (shown after payment) ───────────
                    if (_receiptPdfBytes != null) ...[  
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            await Printing.layoutPdf(
                              onLayout: (_) => _receiptPdfBytes!,
                              name: 'Comprobante_Factura_$invoiceNumber',
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: CkColors.success600,
                            foregroundColor: CkColors.neutral0,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(30),
                            ),
                            elevation: 0,
                          ),
                          icon: const Icon(HugeIcons.strokeRoundedReceiptDollar),
                          label: Text(
                            'Descargar Comprobante de Pago',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 30),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
