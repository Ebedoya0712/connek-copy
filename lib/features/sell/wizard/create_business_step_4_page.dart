import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../presentation/providers/business_wizard_provider.dart';
import 'widgets/wizard_shell.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class CreateBusinessStep4 extends ConsumerStatefulWidget {
  const CreateBusinessStep4({super.key});
  @override
  ConsumerState<CreateBusinessStep4> createState() => _S();
}

class _S extends ConsumerState<CreateBusinessStep4> {
  late final TextEditingController _descCtrl;
  Uint8List? _logoBytes;

  @override
  void initState() {
    super.initState();
    final s = ref.read(businessWizardProvider);
    _descCtrl = TextEditingController(text: s.description ?? '');
    _logoBytes = s.logoBytes;
  }

  @override
  void dispose() { _descCtrl.dispose(); super.dispose(); }

  void _save() => ref.read(businessWizardProvider.notifier).updateData(
    description: _descCtrl.text.trim(),
    logoBytes: _logoBytes,
  );

  Future<void> _pickLogo() async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: ImageSource.gallery, maxWidth: 512, maxHeight: 512, imageQuality: 80);
      if (picked != null) {
        final bytes = await picked.readAsBytes();
        setState(() => _logoBytes = bytes);
      }
    } catch (e) {
      debugPrint('Logo pick error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return WizardShell(
      step: 4,
      title: 'Tu imagen y esencia',
      subtitle: 'Sube un logo y cuéntanos un poco más.',
      canContinue: _descCtrl.text.trim().length >= 20,
      onNext: () { _save(); ref.read(businessWizardProvider.notifier).nextStep(); context.push('/business/create/step5'); },
      onBack: () { _save(); ref.read(businessWizardProvider.notifier).previousStep(); context.pop(); },
      child: Column(
        children: [
          // Logo upload
          GestureDetector(
            onTap: _pickLogo,
            child: Container(
              width: 120, height: 120,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                color: CkBnk.bnk1,
                border: Border.all(color: CkColors.neutral800, width: 2, strokeAlign: BorderSide.strokeAlignInside),
              ),
              clipBehavior: Clip.antiAlias,
              child: _logoBytes != null
                  ? Image.memory(_logoBytes!, fit: BoxFit.cover, width: 120, height: 120)
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(HugeIcons.strokeRoundedCamera01, size: 28, color: CkColors.primary500),
                        const SizedBox(height: 6),
                        Text('SUBIR LOGO', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, fontWeight: FontWeight.w800, color: CkColors.neutral600, letterSpacing: 1)),
                      ],
                    ),
            ),
          ),
          if (_logoBytes != null)
            TextButton(
              onPressed: () => setState(() => _logoBytes = null),
              child: Text('Cambiar', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.primary500)),
            ),

          const SizedBox(height: 24),

          // Description
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('DESCRIPCIÓN', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.w800, color: CkColors.neutral600, letterSpacing: 1.5)),
              const SizedBox(height: 6),
              TextField(
                controller: _descCtrl,
                maxLines: 5,
                onChanged: (_) => setState(() {}),
                style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral0, fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Cuéntanos qué hace especial a tu negocio...',
                  hintStyle: TextStyle(color: CkColors.neutral700),
                  filled: true,
                  fillColor: CkColors.neutral1000,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: CkColors.neutral900, width: 2)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: CkColors.neutral900, width: 2)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: CkColors.primary500, width: 2)),
                  contentPadding: const EdgeInsets.all(18),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${_descCtrl.text.trim().length}/20 caracteres mínimo',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 10,
                  color: _descCtrl.text.trim().length >= 20 ? CkColors.success500 : CkColors.neutral700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
