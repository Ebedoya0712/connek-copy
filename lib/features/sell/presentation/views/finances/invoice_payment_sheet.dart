import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../../features/buy/providers/wallet_provider.dart';
import '../../providers/business_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─── Receipt PDF Generator ───────────────────────────────────────────────────

Future<Uint8List> generatePaymentReceipt({
  required Map<String, dynamic> invoice,
  required String paymentMethod,  // 'wallet', 'external'
  required String currency,
  required double amount,
  required String reference,
  String? evidenceStorageUrl,
  Map<String, dynamic>? cardInfo,
}) async {
  final pdf = pw.Document();

  final invNumber = (invoice['raw_id']?.toString() ?? invoice['id']?.toString() ?? '000000')
      .replaceAll('#INV-', '');
  final clientName = (invoice['client']?['name'] ?? invoice['client_name'] ?? 'Cliente').toString();
  final businessName = (invoice['business_name'] ?? 'Mi Negocio').toString();
  final now = DateTime.now();
  final dateFmt = DateFormat('dd/MM/yyyy HH:mm').format(now);
  final receiptNo = 'REC-${now.millisecondsSinceEpoch}';

  pdf.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.all(28),
      build: (pw.Context ctx) {
        return pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            // Header
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(16),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#3E8EFF'),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(12)),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'COMPROBANTE DE PAGO',
                    style: pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    businessName,
                    style: pw.TextStyle(
                      color: const PdfColor(1, 1, 1, 0.75),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 20),

            // Receipt Info
            _receiptRow('Nº Comprobante', receiptNo),
            _receiptRow('Nº Factura', '#INV-${invNumber.padLeft(6, '0')}'),
            _receiptRow('Cliente', clientName),
            _receiptRow('Fecha', dateFmt),
            pw.Divider(height: 20, color: PdfColors.grey300),

            // Payment Details
            pw.Text(
              'Detalles del Pago',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12),
            ),
            pw.SizedBox(height: 8),
            _receiptRow('Método', paymentMethod == 'wallet'
                ? 'Tarjeta: •••• ${cardInfo?['last4'] ?? '****'}'
                : 'Pago Externo'),
            _receiptRow('Moneda', currency),
            _receiptRow(
              'Monto Pagado',
              '$currency ${amount.toStringAsFixed(2)}',
              bold: true,
            ),
            if (reference.isNotEmpty) _receiptRow('Referencia', reference),
            if (evidenceStorageUrl != null && evidenceStorageUrl.isNotEmpty)
              _receiptRow('Evidencia fotográfica', 'Adjunta ✓'),
            pw.Divider(height: 20, color: PdfColors.grey300),

            // Status badge
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(vertical: 10),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#DCFCE7'),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
              ),
              child: pw.Center(
                child: pw.Text(
                  '✓  PAGO REGISTRADO EXITOSAMENTE',
                  style: pw.TextStyle(
                    color: PdfColor.fromHex('#16A34A'),
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 11,
                  ),
                ),
              ),
            ),
            pw.Spacer(),
            pw.Center(
              child: pw.Text(
                'Generado por Connek  ·  $dateFmt',
                style: pw.TextStyle(
                  color: PdfColors.grey500,
                  fontSize: 8,
                ),
              ),
            ),
          ],
        );
      },
    ),
  );

  return pdf.save();
}

pw.Widget _receiptRow(String label, String value, {bool bold = false}) {
  return pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 6),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(
          width: 110,
          child: pw.Text(
            label,
            style: pw.TextStyle(color: PdfColors.grey700, fontSize: 10),
          ),
        ),
        pw.Expanded(
          child: pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 10,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        ),
      ],
    ),
  );
}

// ─── Payment Sheet ────────────────────────────────────────────────────────────

class InvoicePaymentSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic> invoice;
  final double amount;
  final VoidCallback? onPaymentSuccess;

  const InvoicePaymentSheet({
    super.key,
    required this.invoice,
    required this.amount,
    this.onPaymentSuccess,
  });

  @override
  ConsumerState<InvoicePaymentSheet> createState() =>
      _InvoicePaymentSheetState();
}

class _InvoicePaymentSheetState extends ConsumerState<InvoicePaymentSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tab;

  // External payment state
  String _currency = 'USD';
  final _amountCtrl = TextEditingController();
  final _refCtrl = TextEditingController();
  XFile? _evidencePhoto;
  bool _processing = false;

  // Wallet state
  int? _selectedMethodId;
  Map<String, dynamic>? _selectedCard;

  static const _currencies = ['USD', 'VES', 'EUR', 'COP', 'MXN', 'BRL', 'PEN', 'CLP'];

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    _amountCtrl.text = widget.amount.toStringAsFixed(2);
  }

  @override
  void dispose() {
    _tab.dispose();
    _amountCtrl.dispose();
    _refCtrl.dispose();
    super.dispose();
  }

  // ── Helpers ──────────────────────────────────────────────────────────────

  Future<String?> _uploadEvidence(String invoiceId) async {
    if (_evidencePhoto == null) return null;
    final bytes = await _evidencePhoto!.readAsBytes();
    final ext = _evidencePhoto!.path.split('.').last.toLowerCase();
    final path =
        'payment_evidence/$invoiceId/${DateTime.now().millisecondsSinceEpoch}.$ext';
    await Supabase.instance.client.storage
        .from('business')
        .uploadBinary(path, bytes, fileOptions: const FileOptions(upsert: true));
    return path;
  }

  Future<String?> _uploadReceiptPdf({
    required Uint8List pdfBytes,
    required String invoiceId,
  }) async {
    final path = 'payment_receipts/$invoiceId/receipt_${DateTime.now().millisecondsSinceEpoch}.pdf';
    await Supabase.instance.client.storage
        .from('business')
        .uploadBinary(path, pdfBytes, fileOptions: const FileOptions(upsert: true));
    return Supabase.instance.client.storage.from('business').getPublicUrl(path);
  }

  Future<void> _pickPhoto() async {
    final picker = ImagePicker();
    final result = await showModalBottomSheet<XFile?>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(HugeIcons.strokeRoundedCamera01),
              title: const Text('Tomar foto'),
              onTap: () async {
                final img = await picker.pickImage(source: ImageSource.camera, imageQuality: 80);
                if (ctx.mounted) Navigator.pop(ctx, img);
              },
            ),
            ListTile(
              leading: const Icon(HugeIcons.strokeRoundedImage01),
              title: const Text('Seleccionar de galería'),
              onTap: () async {
                final img = await picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
                if (ctx.mounted) Navigator.pop(ctx, img);
              },
            ),
          ],
        ),
      ),
    );
    if (result != null) setState(() => _evidencePhoto = result);
  }

  Future<void> _confirmWalletPayment() async {
    if (_selectedMethodId == null) return;
    setState(() => _processing = true);
    try {
      final rawId = widget.invoice['raw_id'] ?? widget.invoice['id'];
      if (rawId == null) throw Exception('Invalid invoice ID');
      final invoiceId = int.parse(rawId.toString());

      // Generate receipt PDF
      final pdfBytes = await generatePaymentReceipt(
        invoice: widget.invoice,
        paymentMethod: 'wallet',
        currency: 'USD',
        amount: widget.amount,
        reference: '',
        cardInfo: _selectedCard,
      );

      // Upload receipt
      final receiptUrl = await _uploadReceiptPdf(
        pdfBytes: pdfBytes,
        invoiceId: invoiceId.toString(),
      );

      // Mark as paid
      final repo = ref.read(businessRepositoryProvider);
      await repo.markInvoicePaidExternal(invoiceId, {
        'payment_method_type': 'wallet',
        'payment_currency': 'USD',
        'receipt_pdf_url': receiptUrl,
      });

      ref.invalidate(businessProvider);
      if (mounted) {
        Navigator.pop(context, {'success': true, 'receiptPdf': pdfBytes});
        widget.onPaymentSuccess?.call();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: CkColors.error500),
        );
      }
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  Future<void> _confirmExternalPayment() async {
    if (_evidencePhoto == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('La foto de evidencia es obligatoria.'),
          backgroundColor: CkColors.warning500,
        ),
      );
      return;
    }
    final amount = double.tryParse(_amountCtrl.text.trim().replaceAll(',', '.'));
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa un monto válido.')),
      );
      return;
    }

    setState(() => _processing = true);
    try {
      final rawId = widget.invoice['raw_id'] ?? widget.invoice['id'];
      if (rawId == null) throw Exception('Invalid invoice ID');
      final invoiceId = int.parse(rawId.toString());

      // Upload evidence photo
      final evidencePath = await _uploadEvidence(invoiceId.toString());

      // Generate receipt PDF
      final pdfBytes = await generatePaymentReceipt(
        invoice: widget.invoice,
        paymentMethod: 'external',
        currency: _currency,
        amount: amount,
        reference: _refCtrl.text.trim(),
        evidenceStorageUrl: evidencePath,
      );

      // Upload receipt PDF
      final receiptUrl = await _uploadReceiptPdf(
        pdfBytes: pdfBytes,
        invoiceId: invoiceId.toString(),
      );

      // Mark as paid
      final repo = ref.read(businessRepositoryProvider);
      await repo.markInvoicePaidExternal(invoiceId, {
        'payment_method_type': 'external',
        'payment_currency': _currency,
        'payment_amount_manual': amount,
        'payment_reference': _refCtrl.text.trim(),
        'payment_evidence_path': evidencePath,
        'receipt_pdf_url': receiptUrl,
      });

      ref.invalidate(businessProvider);
      if (mounted) {
        Navigator.pop(context, {'success': true, 'receiptPdf': pdfBytes});
        widget.onPaymentSuccess?.call();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: CkColors.error500),
        );
      }
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral50;
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final mutedColor = isDark ? CkColors.neutral400 : CkColors.neutral500;
    const primaryBlue = CkColors.info500;

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag Handle
            Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: CkColors.neutral500.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pagar Factura',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: textColor,
                          ),
                        ),
                        Text(
                          'Total: \$${widget.amount.toStringAsFixed(2)} USD',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 14,
                            color: primaryBlue,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(HugeIcons.strokeRoundedCancel01),
                    color: mutedColor,
                  ),
                ],
              ),
            ),
            // Tab Bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Container(
                decoration: BoxDecoration(
                  color: isDark
                      ? CkColors.neutral0.withValues(alpha: 0.05)
                      : CkColors.neutral1000.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: TabBar(
                  controller: _tab,
                  indicatorSize: TabBarIndicatorSize.tab,
                  indicator: BoxDecoration(
                    color: primaryBlue,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  labelColor: CkColors.neutral0,
                  unselectedLabelColor: mutedColor,
                  labelStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                  dividerColor: Colors.transparent,
                  tabs: const [
                    Tab(icon: Icon(HugeIcons.strokeRoundedCreditCard, size: 16), text: 'Wallet / Tarjeta'),
                    Tab(icon: Icon(HugeIcons.strokeRoundedMoney01, size: 16), text: 'Pago Externo'),
                  ],
                ),
              ),
            ),
            // Tab content
            Flexible(
              child: TabBarView(
                controller: _tab,
                children: [
                  _buildWalletTab(isDark, cardBg, textColor, mutedColor, primaryBlue),
                  _buildExternalTab(isDark, cardBg, textColor, mutedColor, primaryBlue),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWalletTab(bool isDark, Color cardBg, Color textColor,
      Color mutedColor, Color primaryBlue) {
    final walletAsync = ref.watch(walletProvider);
    return walletAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(20),
        child: Text('Error: $e'),
      ),
      data: (state) {
        final methods = state.paymentMethods;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (methods.isEmpty)
                _emptyCardsState(isDark, mutedColor)
              else ...[
                Text(
                  'Selecciona una tarjeta',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: mutedColor,
                  ),
                ),
                const SizedBox(height: 10),
                ...methods.map((m) {
                  final id = (m['id'] as num).toInt();
                  final brand = (m['brand'] ?? 'TARJETA').toString().toUpperCase();
                  final last4 = (m['last4'] ?? '••••').toString();
                  final isSelected = _selectedMethodId == id;
                  return GestureDetector(
                    onTap: () => setState(() {
                      _selectedMethodId = id;
                      _selectedCard = m;
                    }),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isSelected
                              ? primaryBlue
                              : CkColors.neutral500.withValues(alpha: 0.15),
                          width: isSelected ? 2 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: primaryBlue.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(HugeIcons.strokeRoundedCreditCard,
                                color: primaryBlue, size: 20),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(brand,
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13)),
                                Text('•••• $last4',
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                        fontSize: 12, color: mutedColor)),
                              ],
                            ),
                          ),
                          if (isSelected)
                            Icon(HugeIcons.strokeRoundedCheckmarkCircle01,
                                color: primaryBlue, size: 20),
                        ],
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 16),
                _confirmButton(
                  label: 'Confirmar Pago',
                  icon: HugeIcons.strokeRoundedCheckmarkCircle01,
                  color: primaryBlue,
                  onTap: _selectedMethodId != null && !_processing
                      ? _confirmWalletPayment
                      : null,
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _emptyCardsState(bool isDark, Color mutedColor) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Column(
          children: [
            Icon(HugeIcons.strokeRoundedCreditCard, size: 48, color: mutedColor),
            const SizedBox(height: 12),
            Text(
              'No tienes tarjetas guardadas.\nUsa el método de Pago Externo.',
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: 'GoogleSansFlex', color: mutedColor, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExternalTab(bool isDark, Color cardBg, Color textColor,
      Color mutedColor, Color primaryBlue) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Currency + Amount row
          Row(
            children: [
              SizedBox(
                width: 110,
                child: _sectionLabel('Moneda', mutedColor, child: _currencyDropdown(isDark, cardBg, textColor)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _sectionLabel('Monto', mutedColor,
                  child: TextField(
                    controller: _amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14),
                    decoration: _inputDeco(hint: '0.00', isDark: isDark),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Reference
          _sectionLabel('Referencia / Nota (opcional)', mutedColor,
            child: TextField(
              controller: _refCtrl,
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14),
              decoration: _inputDeco(hint: 'Ej: Pago Zelle #1234', isDark: isDark),
            ),
          ),
          const SizedBox(height: 16),
          // Photo evidence
          _sectionLabel('Evidencia fotográfica *', mutedColor,
            child: GestureDetector(
              onTap: _pickPhoto,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: double.infinity,
                height: _evidencePhoto != null ? 160 : 90,
                decoration: BoxDecoration(
                  color: isDark ? CkColors.neutral0.withValues(alpha: 0.04) : CkColors.neutral100,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _evidencePhoto != null
                        ? primaryBlue.withValues(alpha: 0.6)
                        : CkColors.neutral500.withValues(alpha: 0.25),
                    width: _evidencePhoto != null ? 2 : 1,
                  ),
                ),
                child: _evidencePhoto == null
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(HugeIcons.strokeRoundedImageAdd01,
                              color: primaryBlue, size: 28),
                          const SizedBox(height: 8),
                          Text(
                            'Tomar / adjuntar foto del pago',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                color: primaryBlue,
                                fontSize: 13,
                                fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 4),
                          Text('Requerido',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 11, color: mutedColor)),
                        ],
                      )
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.network(
                              _evidencePhoto!.path,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Image.asset(
                                _evidencePhoto!.path,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => const Icon(
                                    HugeIcons.strokeRoundedImage01,
                                    size: 40,
                                    color: CkColors.neutral500),
                              ),
                            ),
                            Positioned(
                              top: 8,
                              right: 8,
                              child: GestureDetector(
                                onTap: () =>
                                    setState(() => _evidencePhoto = null),
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    color:
                                        CkColors.neutral1000.withValues(alpha: 0.5),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(HugeIcons.strokeRoundedCancel01,
                                      color: CkColors.neutral0, size: 16),
                                ),
                              ),
                            ),
                            Positioned(
                              bottom: 8,
                              left: 8,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: primaryBlue.withValues(alpha: 0.9),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text('✓ Foto adjunta',
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                        color: CkColors.neutral0,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600)),
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          _confirmButton(
            label: 'Registrar Pago',
            icon: HugeIcons.strokeRoundedCheckmarkCircle01,
            color: CkColors.success600,
            onTap: !_processing ? _confirmExternalPayment : null,
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String label, Color mutedColor, {required Widget child}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: mutedColor)),
        const SizedBox(height: 6),
        child,
      ],
    );
  }

  Widget _currencyDropdown(bool isDark, Color cardBg, Color textColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: isDark ? CkColors.neutral0.withValues(alpha: 0.06) : CkColors.neutral0,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: CkColors.neutral500.withValues(alpha: 0.2)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _currency,
          dropdownColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: textColor),
          onChanged: (v) => setState(() => _currency = v!),
          items: _currencies
              .map((c) => DropdownMenuItem(value: c, child: Text(c)))
              .toList(),
        ),
      ),
    );
  }

  InputDecoration _inputDeco({required String hint, required bool isDark}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500),
      filled: true,
      fillColor:
          isDark ? CkColors.neutral0.withValues(alpha: 0.06) : CkColors.neutral0,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: CkColors.neutral500.withValues(alpha: 0.2)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: CkColors.neutral500.withValues(alpha: 0.2)),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      isDense: true,
    );
  }

  Widget _confirmButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback? onTap,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton.icon(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: CkColors.neutral0,
          disabledBackgroundColor: color.withValues(alpha: 0.4),
          elevation: 0,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        icon: _processing
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    color: CkColors.neutral0, strokeWidth: 2))
            : Icon(icon, size: 20),
        label: Text(
          _processing ? 'Procesando…' : label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.bold, fontSize: 15),
        ),
      ),
    );
  }
}
