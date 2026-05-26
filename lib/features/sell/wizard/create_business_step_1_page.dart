import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';
import '../presentation/providers/business_wizard_provider.dart';
import 'widgets/wizard_shell.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class CreateBusinessStep1 extends ConsumerWidget {
  const CreateBusinessStep1({super.key});

  static const _categories = [
    ('beauty', 'Salón de Belleza', HugeIcons.strokeRoundedSparkles),
    ('barbershop', 'Barbería', HugeIcons.strokeRoundedScissor),
    ('spa', 'Spa & Masajes', HugeIcons.strokeRoundedHeartCheck),
    ('nails', 'Manicure', HugeIcons.strokeRoundedFingerPrint),
    ('yoga', 'Yoga & Pilates', HugeIcons.strokeRoundedYoga01),
    ('gym', 'Gimnasio', HugeIcons.strokeRoundedDumbbell01),
    ('personal_trainer', 'Entrenador Personal', HugeIcons.strokeRoundedFlash),
    ('cleaning', 'Limpieza', HugeIcons.strokeRoundedHome01),
    ('plumbing', 'Plomería', HugeIcons.strokeRoundedSettings01),
    ('electrician', 'Electricista', HugeIcons.strokeRoundedFlash),
    ('catering', 'Catering', HugeIcons.strokeRoundedCoffee01),
    ('photography', 'Fotografía', HugeIcons.strokeRoundedCamera01),
    ('consulting', 'Consultoría', HugeIcons.strokeRoundedBriefcase01),
    ('design', 'Diseño', HugeIcons.strokeRoundedPaintBrush01),
    ('marketing', 'Marketing', HugeIcons.strokeRoundedMarketing),
    ('tutoring', 'Tutorías', HugeIcons.strokeRoundedBook01),
    ('music', 'Música', HugeIcons.strokeRoundedMusicNote01),
    ('event_planning', 'Eventos', HugeIcons.strokeRoundedStar),
    ('pet_grooming', 'Peluquería Mascotas', HugeIcons.strokeRoundedPenTool01),
    ('veterinary', 'Veterinaria', HugeIcons.strokeRoundedBuilding01),
    ('other', 'Otro', HugeIcons.strokeRoundedMore),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(businessWizardProvider);
    final selected = state.categoryId ?? '';

    return WizardShell(
      step: 1,
      title: '¿Qué define a tu negocio?',
      subtitle: 'Selecciona la categoría principal de tus servicios.',
      canContinue: selected.isNotEmpty,
      onNext: () {
        ref.read(businessWizardProvider.notifier).nextStep();
        context.push('/business/create/step2');
      },
      onBack: () => context.canPop() ? context.pop() : context.go('/'),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 4,
          mainAxisSpacing: 20,
          crossAxisSpacing: 12,
          childAspectRatio: 0.72,
        ),
        itemCount: _categories.length,
        itemBuilder: (context, i) {
          final (id, label, icon) = _categories[i];
          final isActive = selected == id;

          return GestureDetector(
            onTap: () => ref.read(businessWizardProvider.notifier).updateData(categoryId: id),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isActive ? CkColors.primary500.withOpacity(0.1) : CkColors.neutral1000,
                    border: Border.all(
                      color: isActive ? CkColors.primary500 : CkColors.neutral900,
                      width: 2,
                    ),
                    boxShadow: isActive
                        ? [BoxShadow(color: CkColors.primary500.withOpacity(0.2), blurRadius: 16)]
                        : null,
                  ),
                  child: Stack(
                    children: [
                      Center(child: Icon(icon, size: 24, color: isActive ? CkColors.primary400 : CkColors.neutral600)),
                      if (isActive)
                        Positioned(
                          top: -1, right: -1,
                          child: Container(
                            width: 12, height: 12,
                            decoration: BoxDecoration(
                              color: CkColors.primary500,
                              shape: BoxShape.circle,
                              border: Border.all(color: CkColors.neutral1000, width: 2),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.w500, color: isActive ? CkColors.neutral0 : CkColors.neutral600),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
