import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../presentation/providers/business_wizard_provider.dart';
import 'widgets/wizard_shell.dart';

class CreateBusinessStep2 extends ConsumerStatefulWidget {
  const CreateBusinessStep2({super.key});
  @override
  ConsumerState<CreateBusinessStep2> createState() => _Step2State();
}

class _Step2State extends ConsumerState<CreateBusinessStep2> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _sloganCtrl;

  @override
  void initState() {
    super.initState();
    final s = ref.read(businessWizardProvider);
    _nameCtrl = TextEditingController(text: s.name ?? '');
    _sloganCtrl = TextEditingController(text: s.tagline ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _sloganCtrl.dispose();
    super.dispose();
  }

  void _save() {
    ref.read(businessWizardProvider.notifier).updateData(
      name: _nameCtrl.text.trim(),
      tagline: _sloganCtrl.text.trim(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return WizardShell(
      step: 2,
      title: '¿Cómo se llama tu negocio?',
      subtitle: 'Elige un nombre que inspire confianza.',
      canContinue: _nameCtrl.text.trim().length > 2,
      onNext: () {
        _save();
        ref.read(businessWizardProvider.notifier).nextStep();
        context.push('/business/create/step3');
      },
      onBack: () {
        _save();
        ref.read(businessWizardProvider.notifier).previousStep();
        context.pop();
      },
      child: Column(
        children: [
          WizardInput(
            label: 'Nombre del negocio',
            hint: 'Ej. Bloom Studio',
            controller: _nameCtrl,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 20),
          WizardInput(
            label: 'Eslogan (Opcional)',
            hint: 'Ej. Belleza en cada detalle',
            controller: _sloganCtrl,
          ),
        ],
      ),
    );
  }
}
