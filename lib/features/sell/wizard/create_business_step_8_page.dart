import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';
import '../../../core/theme/app_tokens.dart';
import 'package:connek_frontend/features/auth/providers/accounts_provider.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/features/sell/wizard/widgets/business_success_overlay.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_wizard_provider.dart';
import 'package:connek_frontend/features/settings/providers/profile_provider.dart';
import 'widgets/wizard_shell.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class CreateBusinessStep8 extends ConsumerStatefulWidget {
  const CreateBusinessStep8({super.key});
  @override
  ConsumerState<CreateBusinessStep8> createState() => _S();
}

class _S extends ConsumerState<CreateBusinessStep8> {
  bool _isCreating = false;

  /// The backend expects the raw category id from BusinessCategories.
  /// Default to 'other' if nothing is selected (safe fallback).
  static String _mapCategory(String? id) {
    final trimmed = id?.trim().toLowerCase();
    if (trimmed == null || trimmed.isEmpty) return 'other';
    return trimmed;
  }

  Future<void> _handleCreateBusiness() async {
    setState(() => _isCreating = true);
    final state = ref.read(businessWizardProvider);
    final businessNotifier = ref.read(businessProvider.notifier);
    final profile = ref.read(profileProvider).value;

    if (profile == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo encontrar el perfil del usuario')));
      setState(() => _isCreating = false);
      return;
    }

    try {
      final taxId = (state.taxId ?? '').trim();
      // If user picked "company" but skipped tax_id, downgrade to individual
      // to avoid the backend's `tax_id is required for company accounts` error.
      final businessType = (state.entityType ?? 'individual') == 'company' && taxId.isEmpty
          ? 'individual'
          : (state.entityType ?? 'individual');

      final payload = <String, dynamic>{
        'client_id': profile.id,
        'business_name': (state.name ?? '').trim(),
        'business_email': (state.email ?? '').trim(),
        'business_description': (state.description ?? '').trim(),
        'business_category_name': _mapCategory(state.categoryId),
        'business_type': businessType,
        'business_phone': (state.phone ?? '').trim(),
        'business_url': null,
        'profile_image': null,
        'banner_image': null,
        'line_1': (state.address ?? '').trim(),
        'postal_code': (state.postalCode ?? '').trim(),
        'city': (state.city ?? '').trim(),
        'state': (state.state ?? '').trim(),
        'country': (state.country ?? 'US').toUpperCase().trim(),
        'services': state.initialServiceName != null && state.initialServiceName!.trim().isNotEmpty
            ? [{
                'name': state.initialServiceName!.trim(),
                'service_category': 'General',
                'price_cents': ((state.initialServicePrice ?? 0) * 100).toInt(),
                'duration_minutes': state.initialServiceDuration ?? 60,
              }]
            : <Map<String, dynamic>>[],
        'tax_id': taxId,
        'company_structure': 'private_corporation',
      };

      debugPrint('🚀 Sending createBusiness payload: ${json.encode(payload)}');
      final business = await businessNotifier.createBusiness(payload);

      if (business != null && mounted) {
        await showBusinessSuccessDialog(context, businessName: state.name ?? 'tu negocio', onComplete: () async {
          // CRITICAL: invalidar accountsProvider — sin esto, el negocio
          // recien creado NO aparece en `userBusinessesProvider` (que es
          // de donde lee el toggle "Switch to Business" en /profile y
          // tambien el selector de cuentas). Antes solo invalidamos
          // profileProvider y businessProvider y el negocio quedaba
          // "fantasma" hasta el siguiente hard reload.
          ref.invalidate(accountsProvider);
          ref.invalidate(profileProvider);
          ref.invalidate(businessProvider);
          ref.read(businessWizardProvider.notifier).reset();

          // Esperamos a que accountsProvider termine de refrescar antes
          // de cambiar a modo business — asi el `selectBusiness` lee la
          // lista nueva (con el negocio recien creado).
          try {
            await ref.read(accountsProvider.future);
          } catch (_) {}

          // Auto-switch a modo business: el usuario ya pago el costo de
          // crear el negocio, lo natural es aterrizar como dueño activo.
          final bizId = (business['id'] as num?)?.toInt();
          if (bizId != null) {
            ref.read(accountsProvider.notifier).selectBusiness(bizId);
          }

          // Salir del wizard y reemplazar con /business para que el back
          // button no lleve al usuario de vuelta a los steps del wizard.
          if (mounted) {
            GoRouter.of(context).go('/business');
          }
        });
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('El servidor no devolvió los datos del negocio.'), backgroundColor: AppColors.error));
      }
    } catch (e) {
      debugPrint('❌ _handleCreateBusiness error: $e');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: AppColors.error));
    } finally {
      if (mounted) setState(() => _isCreating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(businessWizardProvider);

    return WizardShell(
      step: 7,
      title: 'Revisa y Lanza',
      subtitle: 'Verifica tu información antes de crear tu negocio.',
      canContinue: !_isCreating,
      isLastStep: true,
      loading: _isCreating,
      onNext: _handleCreateBusiness,
      onBack: () { ref.read(businessWizardProvider.notifier).previousStep(); context.pop(); },
      child: Container(
        decoration: BoxDecoration(
          color: CkBnk.bnk1,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: CkColors.neutral900),
        ),
        child: Column(
          children: [
            // Header — business name + category
            Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: CkColors.neutral900)),
                gradient: LinearGradient(colors: [CkColors.neutral900, CkColors.neutral900], begin: Alignment.topCenter, end: Alignment.bottomCenter),
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Row(children: [
                Container(
                  width: 56, height: 56,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), color: CkColors.neutral800, border: Border.all(color: CkColors.neutral800)),
                  child: const Center(child: Icon(HugeIcons.strokeRoundedImage01, color: CkColors.neutral500, size: 24)),
                ),
                const SizedBox(width: 14),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.name ?? 'Nombre del negocio', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 18, fontWeight: FontWeight.w700, color: CkColors.neutral0)),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(color: CkColors.primary500.withOpacity(0.1), borderRadius: BorderRadius.circular(20)),
                    child: Text(s.categoryId ?? 'Categoría', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w500, color: CkColors.primary400)),
                  ),
                ])),
              ]),
            ),

            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(children: [
                // Contact
                _ReviewSection(title: 'Información de Contacto', items: [
                  _ReviewItem(icon: HugeIcons.strokeRoundedMail01, label: 'Correo', value: s.email ?? '—'),
                  _ReviewItem(icon: HugeIcons.strokeRoundedSmartPhone01, label: 'Teléfono', value: s.phone ?? '—'),
                ]),
                const SizedBox(height: 20),
                const Divider(color: CkColors.neutral900, height: 1),
                const SizedBox(height: 20),
                // Finance + Service
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: _ReviewSection(title: 'Finanzas', items: [
                    _ReviewItem(icon: HugeIcons.strokeRoundedCreditCard, label: 'Cuenta', value: s.bankAccount != null && s.bankAccount!.length >= 4 ? '****${s.bankAccount!.substring(s.bankAccount!.length - 4)}' : '—'),
                  ])),
                  const SizedBox(width: 20),
                  Expanded(child: _ReviewSection(title: 'Servicio', items: [
                    _ReviewItem(icon: HugeIcons.strokeRoundedTag01, label: s.initialServiceName ?? 'Sin nombre', value: s.initialServicePrice != null ? '\$${s.initialServicePrice!.toStringAsFixed(2)}' : '—', valueColor: CkColors.primary400),
                  ])),
                ]),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReviewSection extends StatelessWidget {
  final String title;
  final List<_ReviewItem> items;
  const _ReviewSection({required this.title, required this.items});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title.toUpperCase(), style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.w800, color: CkColors.neutral600, letterSpacing: 1.5)),
      const SizedBox(height: 12),
      ...items,
    ]);
  }
}

class _ReviewItem extends StatelessWidget {
  final IconData icon;
  final String label, value;
  final Color? valueColor;
  const _ReviewItem({required this.icon, required this.label, required this.value, this.valueColor});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(children: [
        Container(
          width: 36, height: 36,
          decoration: BoxDecoration(shape: BoxShape.circle, color: CkColors.neutral900),
          child: Icon(icon, size: 16, color: CkColors.neutral500),
        ),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: CkColors.neutral600)),
          Text(value, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w500, color: valueColor ?? CkColors.neutral0)),
        ])),
      ]),
    );
  }
}
