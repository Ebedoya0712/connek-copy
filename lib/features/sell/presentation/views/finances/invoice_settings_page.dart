import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../../features/auth/providers/accounts_provider.dart';
import '../../../services/canadian_tax_service.dart';
import 'invoice_templates_store_page.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

const _indigo = CkColors.primary600;
const _green = CkColors.success600;

/// Invoice configuration page — pre-configure defaults so creating invoices is instant.
class InvoiceSettingsPage extends ConsumerStatefulWidget {
  final int? businessId;
  const InvoiceSettingsPage({super.key, this.businessId});

  @override
  ConsumerState<InvoiceSettingsPage> createState() => _InvoiceSettingsPageState();
}

class _InvoiceSettingsPageState extends ConsumerState<InvoiceSettingsPage> {
  // Keys for SharedPreferences
  static const _kProvince = 'invoice_default_province';
  static const _kCurrency = 'invoice_default_currency';
  static const _kDueDays = 'invoice_default_due_days';
  static const _kApplyTax = 'invoice_default_apply_tax';
  static const _kNotes = 'invoice_default_notes';
  static const _kStyleId = 'invoice_default_style_id';
  static const _kTemplateId = 'invoice_default_template_id';
  static const _kInvoiceTerms = 'invoice_terms';
  static const _kQuoteTerms = 'quote_terms';

  String _province = 'QC';
  String _currency = 'CAD';
  int _dueDays = 30;
  bool _applyTax = true;
  String _notes = '';
  String _invoiceTerms = '';
  String _quoteTerms = '';
  String? _styleId;
  String? _templateId;
  bool _loaded = false;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    _province = prefs.getString(_kProvince) ?? 'QC';
    _currency = prefs.getString(_kCurrency) ?? 'CAD';
    _dueDays = prefs.getInt(_kDueDays) ?? 30;
    _applyTax = prefs.getBool(_kApplyTax) ?? true;
    _notes = prefs.getString(_kNotes) ?? '';
    _invoiceTerms = prefs.getString(_kInvoiceTerms) ?? '';
    _quoteTerms = prefs.getString(_kQuoteTerms) ?? '';
    _styleId = prefs.getString(_kStyleId);
    _templateId = prefs.getString(_kTemplateId);

    // Cargar términos desde Supabase si están vacíos localmente
    if (_invoiceTerms.isEmpty || _quoteTerms.isEmpty) {
      try {
        final bizId = ref.read(accountsProvider).valueOrNull?.businessId;
        if (bizId != null) {
          final biz = await Supabase.instance.client
              .from('business')
              .select('invoice_terms, quote_terms')
              .eq('id', bizId)
              .maybeSingle();
          if (biz != null && mounted) {
            if (_invoiceTerms.isEmpty && biz['invoice_terms'] != null) {
              _invoiceTerms = biz['invoice_terms'] as String;
            }
            if (_quoteTerms.isEmpty && biz['quote_terms'] != null) {
              _quoteTerms = biz['quote_terms'] as String;
            }
          }
        }
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      _loaded = true;
    });
  }

  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kProvince, _province);
    await prefs.setString(_kCurrency, _currency);
    await prefs.setInt(_kDueDays, _dueDays);
    await prefs.setBool(_kApplyTax, _applyTax);
    await prefs.setString(_kNotes, _notes);
    await prefs.setString(_kInvoiceTerms, _invoiceTerms);
    await prefs.setString(_kQuoteTerms, _quoteTerms);
    // También guardar en Supabase para que persista entre dispositivos
    try {
      final bizId = ref.read(accountsProvider).valueOrNull?.businessId;
      if (bizId != null) {
        await Supabase.instance.client.from('business').update({
          'invoice_terms': _invoiceTerms,
          'quote_terms': _quoteTerms,
        }).eq('id', bizId);
      }
    } catch (_) {}
    if (mounted) {
      setState(() => _saved = true);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text('Configuración guardada'),
        backgroundColor: _green,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
      Future.delayed(const Duration(seconds: 2), () { if (mounted) setState(() => _saved = false); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral100;
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final textClr = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final subClr = isDark ? CkColors.white54 : CkColors.neutral600!;
    final borderClr = isDark ? CkColors.neutral0.withValues(alpha: 0.07) : CkColors.neutral1000.withValues(alpha: 0.06);
    final inputBg = isDark ? CkBnk.bnk1 : CkColors.neutral100;
    final taxRate = CanadianTaxService.getByCode(_province);
    final notesCtrl = TextEditingController(text: _notes);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: !_loaded
            ? const Center(child: CircularProgressIndicator())
            : CustomScrollView(
                slivers: [
                  // ── Header ──────────────────────────────────────────
                  SliverToBoxAdapter(child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Row(children: [
                      GestureDetector(
                        onTap: () => Navigator.of(context).pop(),
                        child: Container(
                          width: 40, height: 40,
                          decoration: BoxDecoration(color: isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral0, borderRadius: BorderRadius.circular(12)),
                          child: Icon(Icons.arrow_back_ios_new_rounded, size: 16, color: textClr),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(child: Text('Configuración de Facturas', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 20, fontWeight: FontWeight.w800, color: textClr, letterSpacing: -0.5))),
                    ]),
                  )),

                  SliverToBoxAdapter(child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

                      // ── Template ────────────────────────────────────
                      _SectionTitle(label: 'Template Predeterminado', isDark: isDark),
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: () async {
                          await Navigator.of(context, rootNavigator: true).push(
                            MaterialPageRoute(builder: (_) => InvoiceTemplatesStore(businessId: widget.businessId)),
                          );
                          _loadSettings(); // Reload after template store closes
                        },
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: borderClr)),
                          child: Row(children: [
                            Container(
                              width: 40, height: 40,
                              decoration: BoxDecoration(color: _indigo.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
                              child: const Icon(HugeIcons.strokeRoundedInvoice01, size: 20, color: _indigo),
                            ),
                            const SizedBox(width: 14),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(_templateId ?? 'Sin template', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, fontWeight: FontWeight.w600, color: textClr)),
                              Text(_styleId != null ? 'Estilo: $_styleId' : 'Toca para seleccionar', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: subClr)),
                            ])),
                            Icon(Icons.chevron_right_rounded, color: subClr),
                          ]),
                        ),
                      ),

                      const SizedBox(height: 24),

                      // ── Impuestos ───────────────────────────────────
                      _SectionTitle(label: 'Impuestos', isDark: isDark),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: borderClr)),
                        child: Column(children: [
                          // Province
                          DropdownButtonFormField<String>(
                            value: _province,
                            decoration: InputDecoration(
                              labelText: 'Provincia / Territorio',
                              filled: true, fillColor: inputBg,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            ),
                            style: TextStyle(color: textClr, fontSize: 14),
                            dropdownColor: cardBg,
                            items: CanadianTaxService.provinces.map((p) => DropdownMenuItem(
                              value: p.provinceCode,
                              child: Text('${p.provinceName} (${p.provinceCode})', style: TextStyle(color: textClr)),
                            )).toList(),
                            onChanged: (v) { if (v != null) setState(() => _province = v); },
                          ),
                          const SizedBox(height: 12),

                          // Tax rates display
                          Row(children: [
                            _TaxChip(label: taxRate.taxLabel1, rate: taxRate.isHst ? taxRate.hstRate : taxRate.gstRate, isDark: isDark),
                            if (taxRate.hasPst) ...[
                              const SizedBox(width: 8),
                              _TaxChip(label: taxRate.taxLabel2, rate: taxRate.pstRate, isDark: isDark),
                            ],
                            const Spacer(),
                            Row(children: [
                              Text('Aplicar impuestos', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: subClr)),
                              const SizedBox(width: 6),
                              Switch.adaptive(value: _applyTax, onChanged: (v) => setState(() => _applyTax = v), activeColor: _indigo),
                            ]),
                          ]),
                        ]),
                      ),

                      const SizedBox(height: 24),

                      // ── Moneda y Vencimiento ────────────────────────
                      _SectionTitle(label: 'Moneda y Vencimiento', isDark: isDark),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: borderClr)),
                        child: Row(children: [
                          Expanded(child: DropdownButtonFormField<String>(
                            value: _currency,
                            decoration: InputDecoration(
                              labelText: 'Moneda',
                              filled: true, fillColor: inputBg,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            ),
                            style: TextStyle(color: textClr, fontSize: 14),
                            dropdownColor: cardBg,
                            items: ['CAD', 'USD', 'EUR', 'MXN', 'COP', 'DOP'].map((c) => DropdownMenuItem(value: c, child: Text(c, style: TextStyle(color: textClr)))).toList(),
                            onChanged: (v) { if (v != null) setState(() => _currency = v); },
                          )),
                          const SizedBox(width: 12),
                          Expanded(child: DropdownButtonFormField<int>(
                            value: _dueDays,
                            decoration: InputDecoration(
                              labelText: 'Vencimiento (días)',
                              filled: true, fillColor: inputBg,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            ),
                            style: TextStyle(color: textClr, fontSize: 14),
                            dropdownColor: cardBg,
                            items: [7, 15, 30, 45, 60, 90].map((d) => DropdownMenuItem(value: d, child: Text('$d días', style: TextStyle(color: textClr)))).toList(),
                            onChanged: (v) { if (v != null) setState(() => _dueDays = v); },
                          )),
                        ]),
                      ),

                      const SizedBox(height: 24),

                      // ── Notas predeterminadas ───────────────────────
                      _SectionTitle(label: 'Notas Predeterminadas', isDark: isDark),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: borderClr)),
                        child: TextField(
                          controller: notesCtrl,
                          onChanged: (v) => _notes = v,
                          maxLines: 3,
                          style: TextStyle(color: textClr, fontSize: 14),
                          decoration: InputDecoration(
                            hintText: 'Ej: Pago a 30 días. Transferencia o cheque.',
                            hintStyle: TextStyle(color: subClr),
                            filled: true, fillColor: inputBg,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          ),
                        ),
                      ),

                      const SizedBox(height: 24),

                      // ── Términos de Factura ────────────────────────
                      _SectionTitle(label: 'Términos y Condiciones — Facturas', isDark: isDark),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: borderClr)),
                        child: TextField(
                          controller: TextEditingController(text: _invoiceTerms),
                          onChanged: (v) => _invoiceTerms = v,
                          maxLines: 4,
                          style: TextStyle(color: textClr, fontSize: 14),
                          decoration: InputDecoration(
                            hintText: 'Ej: Pago neto a 30 días. Se aplicarán intereses del 1.5% mensual sobre saldos vencidos.',
                            hintStyle: TextStyle(color: subClr),
                            filled: true, fillColor: inputBg,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          ),
                        ),
                      ),

                      const SizedBox(height: 24),

                      // ── Términos de Cotización ─────────────────────
                      _SectionTitle(label: 'Términos y Condiciones — Cotizaciones', isDark: isDark),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: borderClr)),
                        child: TextField(
                          controller: TextEditingController(text: _quoteTerms),
                          onChanged: (v) => _quoteTerms = v,
                          maxLines: 4,
                          style: TextStyle(color: textClr, fontSize: 14),
                          decoration: InputDecoration(
                            hintText: 'Ej: Esta cotización es válida por 15 días. Precios sujetos a cambio sin previo aviso.',
                            hintStyle: TextStyle(color: subClr),
                            filled: true, fillColor: inputBg,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          ),
                        ),
                      ),

                      const SizedBox(height: 32),

                      // ── Save button ─────────────────────────────────
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton.icon(
                          onPressed: _saveSettings,
                          icon: Icon(_saved ? Icons.check_circle_rounded : HugeIcons.strokeRoundedFloppyDisk, size: 20),
                          label: Text(_saved ? 'Guardado' : 'Guardar Configuración', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 15, fontWeight: FontWeight.w700)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _saved ? _green : _indigo,
                            foregroundColor: CkColors.neutral0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            elevation: 0,
                          ),
                        ),
                      ),

                      const SizedBox(height: 40),
                    ]),
                  )),
                ],
              ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String label;
  final bool isDark;
  const _SectionTitle({required this.label, required this.isDark});
  @override
  Widget build(BuildContext context) {
    return Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w700, color: isDark ? CkColors.white70 : CkColors.neutral700, letterSpacing: 0.3));
  }
}

class _TaxChip extends StatelessWidget {
  final String label;
  final double rate;
  final bool isDark;
  const _TaxChip({required this.label, required this.rate, required this.isDark});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: _indigo.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
      child: Text('$label ${rate.toStringAsFixed(rate == rate.roundToDouble() ? 0 : 3)}%',
        style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w600, color: _indigo)),
    );
  }
}
