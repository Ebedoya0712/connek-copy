import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';
import '../presentation/providers/business_wizard_provider.dart';
import 'widgets/wizard_shell.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class CreateBusinessStep5 extends ConsumerStatefulWidget {
  const CreateBusinessStep5({super.key});
  @override
  ConsumerState<CreateBusinessStep5> createState() => _S();
}

class _S extends ConsumerState<CreateBusinessStep5> {
  late String _entityType;
  // One of: 'tax_id', 'rbq', 'inc'
  String _idKind = 'tax_id';
  late final TextEditingController _taxIdCtrl, _taxId2Ctrl, _transitCtrl, _institutionCtrl, _accountCtrl;

  // Country/province context (read from previous steps).
  String get _country => (ref.read(businessWizardProvider).country ?? 'CA').toUpperCase();
  String get _province => (ref.read(businessWizardProvider).state ?? '').toLowerCase();
  bool get _isCanada => _country == 'CA';
  bool get _isQuebec =>
      _isCanada && (_province.contains('quebec') || _province.contains('québec') || _province == 'qc');

  @override
  void initState() {
    super.initState();
    final s = ref.read(businessWizardProvider);
    _entityType = s.entityType ?? '';
    // taxId stored as comma-separated when two values (GST/HST + QST).
    final taxParts = (s.taxId ?? '').split(',').map((e) => e.trim()).toList();
    _taxIdCtrl = TextEditingController(text: taxParts.isNotEmpty ? taxParts[0] : '');
    _taxId2Ctrl = TextEditingController(text: taxParts.length > 1 ? taxParts[1] : '');
    _transitCtrl = TextEditingController();
    _institutionCtrl = TextEditingController();
    _accountCtrl = TextEditingController(text: s.bankAccount ?? '');
    final rn = s.routingNumber ?? '';
    if (rn.length >= 8) {
      _transitCtrl.text = rn.substring(0, 5);
      _institutionCtrl.text = rn.substring(5);
    }
  }

  @override
  void dispose() {
    _taxIdCtrl.dispose();
    _taxId2Ctrl.dispose();
    _transitCtrl.dispose();
    _institutionCtrl.dispose();
    _accountCtrl.dispose();
    super.dispose();
  }

  void _save() {
    final routing = '${_transitCtrl.text.trim()}${_institutionCtrl.text.trim()}';
    final val = _taxIdCtrl.text.trim();
    // Prefix con el tipo para que el backend/UI sepan qué es
    final prefix = _idKind == 'rbq' ? 'RBQ: ' : _idKind == 'inc' ? 'Inc: ' : '';
    ref.read(businessWizardProvider.notifier).updateData(
      entityType: _entityType,
      taxId: val.isEmpty ? '' : '$prefix$val',
      routingNumber: routing.isNotEmpty ? routing : null,
      bankAccount: _accountCtrl.text.trim().isNotEmpty ? _accountCtrl.text.trim() : null,
    );
  }

  // Dynamic labels based on country/province/entity type
  String get _tax1Label {
    if (_isCanada && _entityType == 'company') return 'Inc Number *';
    return _entityType == 'company' ? 'Tax ID *' : 'Tax ID';
  }

  String get _tax1Hint {
    if (_isCanada && _entityType == 'company') return 'Ej. 1234567890 Inc';
    if (_isCanada) return 'Ej. 123456789RT0001';
    return 'Ej. 12345678-9';
  }

  String? get _tax2Label => _isQuebec ? 'RBQ Number *' : null;
  String get _tax2Hint => 'Ej. 1234-5678-90';

  /// Validation for Canada company: Business Number must end in "RC" followed by digits
  /// (e.g. "123456789RC0001"). We accept any BN ending in a word containing "inc"
  /// or a number with RC suffix for leniency.
  bool get _tax1Valid {
    final v = _taxIdCtrl.text.trim();
    if (v.isEmpty) return _entityType != 'company';
    if (_isCanada && _entityType == 'company') {
      // Canada company BN: must contain "RC" or company name ending with Inc
      final upper = v.toUpperCase();
      return upper.contains('RC') || upper.endsWith('INC') || upper.endsWith('INC.');
    }
    return true;
  }

  bool get _tax2Valid {
    if (!_isQuebec) return true;
    final v = _taxId2Ctrl.text.trim();
    return _entityType == 'company' ? v.isNotEmpty : true;
  }

  bool get _canContinue =>
      _entityType.isNotEmpty &&
      (_entityType != 'company' || _taxIdCtrl.text.trim().isNotEmpty);

  @override
  Widget build(BuildContext context) {
    return WizardShell(
      step: 5,
      title: 'Configuración de pagos',
      subtitle: 'Selecciona tu estructura legal para cumplir con las regulaciones.',
      canContinue: _canContinue,
      onNext: () { _save(); ref.read(businessWizardProvider.notifier).nextStep(); context.push('/business/create/step6'); },
      onBack: () { _save(); ref.read(businessWizardProvider.notifier).previousStep(); context.pop(); },
      child: Column(
        children: [
          // ── Entity type selector ──
          Row(children: [
            Expanded(child: _EntityCard(
              icon: HugeIcons.strokeRoundedUser, label: 'Self-employed', sub: 'Propietario único / Freelance',
              active: _entityType == 'individual', onTap: () => setState(() => _entityType = 'individual'),
            )),
            const SizedBox(width: 12),
            Expanded(child: _EntityCard(
              icon: HugeIcons.strokeRoundedBuilding01, label: 'Company', sub: 'LLC, Corp o No lucrativa',
              active: _entityType == 'company', onTap: () => setState(() => _entityType = 'company'),
            )),
          ]),

          const SizedBox(height: 28),

          // ── Divider ──
          Stack(
            alignment: Alignment.center,
            children: [
              const Divider(color: CkColors.neutral900),
              Container(
                color: CkBnk.bnk1,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'O INGRESA LOS DATOS MANUALMENTE',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, fontWeight: FontWeight.w800, color: CkColors.neutral700, letterSpacing: 1.5),
                ),
              ),
            ],
          ),

          const SizedBox(height: 28),

          // ── Bank fields ──
          Row(children: [
            Expanded(child: _NumField(label: 'Transit Number', hint: '00000', maxLen: 5, ctrl: _transitCtrl, sub: '5 dígitos (Sucursal)', onChanged: (_) => setState(() {}))),
            const SizedBox(width: 14),
            Expanded(child: _NumField(label: 'Institution Number', hint: '000', maxLen: 3, ctrl: _institutionCtrl, sub: '3 dígitos (Banco)', onChanged: (_) => setState(() {}))),
          ]),
          const SizedBox(height: 20),
          _NumField(label: 'Account Number', hint: '123456789', maxLen: 12, ctrl: _accountCtrl, sub: 'Entre 7 y 12 dígitos', onChanged: (_) => setState(() {})),

          const SizedBox(height: 20),

          // ── Tipo de identificación ──
          if (_entityType.isNotEmpty) ...[
            Text(
              'TIPO DE IDENTIFICACIÓN',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: CkColors.neutral600,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: _KindChip(label: 'Tax ID', active: _idKind == 'tax_id', onTap: () => setState(() => _idKind = 'tax_id'))),
              const SizedBox(width: 8),
              Expanded(child: _KindChip(label: 'RBQ', active: _idKind == 'rbq', onTap: () => setState(() => _idKind = 'rbq'))),
              const SizedBox(width: 8),
              Expanded(child: _KindChip(label: 'Inc', active: _idKind == 'inc', onTap: () => setState(() => _idKind = 'inc'))),
            ]),
            const SizedBox(height: 14),
            WizardInput(
              label: _idKind == 'tax_id'
                  ? (_entityType == 'company' ? 'Tax ID *' : 'Tax ID')
                  : _idKind == 'rbq'
                      ? 'RBQ Number *'
                      : 'Inc Number *',
              hint: _idKind == 'tax_id'
                  ? 'Ej. 123456789RT0001'
                  : _idKind == 'rbq'
                      ? 'Ej. 1234-5678-90'
                      : 'Ej. 1234567890 Inc',
              controller: _taxIdCtrl,
              onChanged: (_) => setState(() {}),
            ),
            if (_entityType == 'company' && _taxIdCtrl.text.trim().isEmpty) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Número de identificación obligatorio para empresas.',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: CkColors.warning500),
                ),
              ),
            ],
          ],

          const SizedBox(height: 28),

          // ── Security footer ──
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(HugeIcons.strokeRoundedSecurityCheck, size: 14, color: CkColors.primary500),
            const SizedBox(width: 6),
            Text('Verificación encriptada', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w500, color: CkColors.neutral600)),
          ]),
        ],
      ),
    );
  }
}

// ── Entity card ──────────────────────────────────────────────────────────────

class _EntityCard extends StatelessWidget {
  final IconData icon;
  final String label, sub;
  final bool active;
  final VoidCallback onTap;
  const _EntityCard({required this.icon, required this.label, required this.sub, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: active ? CkColors.primary500.withOpacity(0.05) : CkColors.neutral1000,
          border: Border.all(color: active ? CkColors.primary500 : CkColors.neutral900, width: 2),
          boxShadow: active ? [BoxShadow(color: CkColors.primary500.withOpacity(0.1), blurRadius: 12)] : null,
        ),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), color: active ? CkColors.primary500 : CkColors.neutral900),
            child: Icon(icon, size: 20, color: active ? CkColors.neutral0 : CkColors.neutral600),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, fontWeight: FontWeight.w700, color: CkColors.neutral0)),
            Text(sub, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, color: CkColors.neutral600)),
          ])),
        ]),
      ),
    );
  }
}

// ── Numeric input field ──────────────────────────────────────────────────────

// ── Kind chip (Tax ID / RBQ / Inc) ──────────────────────────────────────────

class _KindChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _KindChip({required this.label, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: active ? CkColors.primary500.withOpacity(0.1) : CkColors.neutral1000,
          border: Border.all(
            color: active ? CkColors.primary500 : CkColors.neutral900,
            width: active ? 2 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 13,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? CkColors.primary500 : CkColors.neutral500,
          ),
        ),
      ),
    );
  }
}

class _NumField extends StatelessWidget {
  final String label, hint, sub;
  final int maxLen;
  final TextEditingController ctrl;
  final ValueChanged<String>? onChanged;
  const _NumField({required this.label, required this.hint, required this.maxLen, required this.ctrl, required this.sub, this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label.toUpperCase(), style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.w800, color: CkColors.neutral600, letterSpacing: 1.5)),
      const SizedBox(height: 6),
      TextField(
        controller: ctrl, maxLength: maxLen, onChanged: onChanged,
        keyboardType: TextInputType.number,
        style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral0, fontSize: 15),
        decoration: InputDecoration(
          hintText: hint, hintStyle: TextStyle(color: CkColors.neutral800), counterText: '',
          filled: true, fillColor: CkColors.neutral1000,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: CkColors.neutral900)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: CkColors.neutral900)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: CkColors.primary500, width: 1.5)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        ),
      ),
      const SizedBox(height: 4),
      Text(sub, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, color: CkColors.neutral700)),
    ]);
  }
}
