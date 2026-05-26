import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';
import '../presentation/providers/business_wizard_provider.dart';
import 'widgets/wizard_shell.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class CreateBusinessStep6 extends ConsumerStatefulWidget {
  const CreateBusinessStep6({super.key});
  @override
  ConsumerState<CreateBusinessStep6> createState() => _S();
}

class _S extends ConsumerState<CreateBusinessStep6> {
  late final TextEditingController _transitCtrl, _institutionCtrl, _accountCtrl;

  @override
  void initState() {
    super.initState();
    final s = ref.read(businessWizardProvider);
    _transitCtrl = TextEditingController(text: s.routingNumber ?? '');
    _institutionCtrl = TextEditingController();
    _accountCtrl = TextEditingController(text: s.bankAccount ?? '');
  }

  @override
  void dispose() { _transitCtrl.dispose(); _institutionCtrl.dispose(); _accountCtrl.dispose(); super.dispose(); }

  void _save() {
    final routing = '${_transitCtrl.text.trim()}${_institutionCtrl.text.trim()}';
    ref.read(businessWizardProvider.notifier).updateData(
      routingNumber: routing,
      bankAccount: _accountCtrl.text.trim(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return WizardShell(
      step: 6,
      title: 'Datos bancarios',
      subtitle: 'Ingresa tu información bancaria para recibir pagos.',
      canContinue: _transitCtrl.text.length == 5 && _accountCtrl.text.length >= 7,
      onNext: () { _save(); ref.read(businessWizardProvider.notifier).nextStep(); context.push('/business/create/step7'); },
      onBack: () { _save(); ref.read(businessWizardProvider.notifier).previousStep(); context.pop(); },
      child: Column(
        children: [
          Row(children: [
            Expanded(child: _NumInput(label: 'Transit Number', hint: '00000', maxLen: 5, ctrl: _transitCtrl, sub: '5 dígitos (Sucursal)', onChanged: (_) => setState(() {}))),
            const SizedBox(width: 14),
            Expanded(child: _NumInput(label: 'Institution Number', hint: '000', maxLen: 3, ctrl: _institutionCtrl, sub: '3 dígitos (Banco)', onChanged: (_) => setState(() {}))),
          ]),
          const SizedBox(height: 20),
          _NumInput(label: 'Account Number', hint: '123456789', maxLen: 12, ctrl: _accountCtrl, sub: 'Entre 7 y 12 dígitos', onChanged: (_) => setState(() {})),
          const SizedBox(height: 28),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(HugeIcons.strokeRoundedSecurityCheck, size: 14, color: CkColors.primary500),
            const SizedBox(width: 6),
            Text('Verificación encriptada por Stripe', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: CkColors.neutral600)),
          ]),
        ],
      ),
    );
  }
}

class _NumInput extends StatelessWidget {
  final String label, hint, sub;
  final int maxLen;
  final TextEditingController ctrl;
  final ValueChanged<String>? onChanged;
  const _NumInput({required this.label, required this.hint, required this.maxLen, required this.ctrl, required this.sub, this.onChanged});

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
