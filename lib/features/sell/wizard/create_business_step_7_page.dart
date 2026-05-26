import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';
import '../presentation/providers/business_wizard_provider.dart';
import 'widgets/wizard_shell.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class CreateBusinessStep7 extends ConsumerStatefulWidget {
  const CreateBusinessStep7({super.key});
  @override
  ConsumerState<CreateBusinessStep7> createState() => _S();
}

class _S extends ConsumerState<CreateBusinessStep7> {
  late final TextEditingController _nameCtrl, _priceCtrl;
  int _duration = 60;

  static const _durations = [15, 30, 45, 60, 90, 120];

  @override
  void initState() {
    super.initState();
    final s = ref.read(businessWizardProvider);
    _nameCtrl = TextEditingController(text: s.initialServiceName ?? '');
    _priceCtrl = TextEditingController(text: s.initialServicePrice != null ? s.initialServicePrice.toString() : '');
    _duration = s.initialServiceDuration ?? 60;
  }

  @override
  void dispose() { _nameCtrl.dispose(); _priceCtrl.dispose(); super.dispose(); }

  void _save() {
    ref.read(businessWizardProvider.notifier).updateData(
      initialServiceName: _nameCtrl.text.trim(),
      initialServicePrice: double.tryParse(_priceCtrl.text.trim()),
      initialServiceDuration: _duration,
    );
  }

  @override
  Widget build(BuildContext context) {
    return WizardShell(
      step: 6,
      title: 'Tu primer servicio',
      subtitle: 'Agrega el primer servicio que ofrecerás.',
      canContinue: _nameCtrl.text.trim().isNotEmpty && (_priceCtrl.text.trim().isNotEmpty),
      onNext: () { _save(); ref.read(businessWizardProvider.notifier).nextStep(); context.push('/business/create/step7'); },
      onBack: () { _save(); ref.read(businessWizardProvider.notifier).previousStep(); context.pop(); },
      child: Column(
        children: [
          WizardInput(label: 'Nombre del servicio', hint: 'Ej. Consulta Profesional', controller: _nameCtrl, onChanged: (_) => setState(() {})),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(flex: 3, child: WizardInput(label: 'Precio (\$)', hint: '0.00', controller: _priceCtrl, keyboard: TextInputType.number, onChanged: (_) => setState(() {}))),
            const SizedBox(width: 14),
            Expanded(flex: 4, child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('DURACIÓN', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.w800, color: CkColors.neutral600, letterSpacing: 1.5)),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: CkBnk.bnk1,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: CkColors.neutral900, width: 2),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      value: _duration,
                      isExpanded: true,
                      dropdownColor: CkColors.neutral900,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral0, fontSize: 15),
                      items: _durations.map((d) => DropdownMenuItem(value: d, child: Text('$d min'))).toList(),
                      onChanged: (v) => setState(() => _duration = v ?? 60),
                    ),
                  ),
                ),
              ],
            )),
          ]),
        ],
      ),
    );
  }
}
