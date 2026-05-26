import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'marketplace_bot_card.dart';
import '../../../../core/theme/locale_provider.dart';
import '../../../core/ui/componentes/widgets/page_top_clearance.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class OfficeMarketplaceWidget extends ConsumerStatefulWidget {
  const OfficeMarketplaceWidget({super.key});

  @override
  ConsumerState<OfficeMarketplaceWidget> createState() =>
      _OfficeMarketplaceWidgetState();
}

class _OfficeMarketplaceWidgetState
    extends ConsumerState<OfficeMarketplaceWidget> {
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};

    final textSecondary = isDark
        ? CkColors.neutral0.withValues(alpha: 0.5)
        : CkColors.neutral500;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PageTopSpacer(),
          SizedBox(
            height: 250,
            child: AppCard(
              child: Stack(
                children: [
                  Positioned(
                    top: -52,
                    right: -28,
                    child: Container(
                      width: 190,
                      height: 190,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: CkColors.info500.withValues(
                          alpha: isDark ? 0.20 : 0.16,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: -56,
                    left: -24,
                    child: Container(
                      width: 150,
                      height: 150,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: CkColors.success500.withValues(
                          alpha: isDark ? 0.20 : 0.14,
                        ),
                      ),
                    ),
                  ),
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: CkColors.info500.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: CkColors.info500.withValues(alpha: 0.25),
                              ),
                            ),
                            child: Text(
                              'AI Marketplace',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: CkColors.info500,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            t['office_marketplace_title'] ?? 'Marketplace',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            t['office_marketplace_subtitle'] ??
                                'Explora nuestra coleccion de bots especializados disenados para transformar tu negocio',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 14,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 28),

          // Community section
          Text(
            'Community',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Bots creados por la comunidad de Connek',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 13,
              color: textSecondary,
            ),
          ),

          const SizedBox(height: 16),

          MarketplaceBotCard(
            name: 'Sofia',
            creator: 'MarketPro Studio',
            description: 'Gestiona tus redes sociales: programa posts, analiza métricas de engagement y sugiere contenido basado en tendencias.',
            imageUrl: 'https://images.unsplash.com/photo-1494790108377-be9c29b29330?auto=format&fit=crop&w=256&q=80',
            price: '\$29',
            rating: 4.9,
            userCount: 8200,
            onAction: () {},
          ),

          const SizedBox(height: 10),

          MarketplaceBotCard(
            name: 'Max',
            creator: 'CloserAI Labs',
            description: 'Seguimiento automático de leads, envío de propuestas personalizadas y cierre de ventas con tu CRM.',
            imageUrl: 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?auto=format&fit=crop&w=256&q=80',
            price: '\$49',
            rating: 4.7,
            userCount: 3400,
            onAction: () {},
          ),

          const SizedBox(height: 10),

          MarketplaceBotCard(
            name: 'Aria',
            creator: 'PeopleOps Inc.',
            description: 'Asistente de RRHH: onboarding, gestión de horarios, nómina y políticas internas.',
            imageUrl: 'https://images.unsplash.com/photo-1573497019940-1c28c88b4f3e?auto=format&fit=crop&w=256&q=80',
            price: '\$35',
            rating: 4.6,
            userCount: 2100,
            onAction: () {},
          ),

          const SizedBox(height: 10),

          MarketplaceBotCard(
            name: 'Leo',
            creator: 'FinBot Solutions',
            description: 'Control financiero: facturas, gastos, reportes de P&L y alertas de flujo de caja.',
            imageUrl: 'https://images.unsplash.com/photo-1472099645785-5658abf4ff4e?auto=format&fit=crop&w=256&q=80',
            price: '\$39',
            rating: 4.8,
            userCount: 4700,
            onAction: () {},
          ),

          const SizedBox(height: 10),

          MarketplaceBotCard(
            name: 'Nova',
            creator: 'GrowthHack AI',
            description: 'Estratega de marketing: campañas, A/B testing, ROI y optimización de presupuesto publicitario.',
            imageUrl: 'https://images.unsplash.com/photo-1580489944761-15a19d654956?auto=format&fit=crop&w=256&q=80',
            price: '\$45',
            rating: 4.9,
            userCount: 6100,
            onAction: () {},
          ),

          const SizedBox(height: 28),

          // Integrations
          Text(
            t['office_integrations_title'] ?? 'Integraciones',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            t['office_integrations_subtitle'] ??
                'Conecta tus plataformas favoritas',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 13,
              color: textSecondary,
            ),
          ),

          const SizedBox(height: 16),

          MarketplaceBotCard(
            name: 'WhatsApp Business',
            description: t['integration_whatsapp_description'] ??
                'Automatiza conversaciones, gestiona clientes y envía mensajes masivos.',
            imageUrl: 'https://images.unsplash.com/photo-1614680376739-414d95ff43df?auto=format&fit=crop&w=256&q=80',
            price: '\$0',
            actionLabel: 'Setup',
            onAction: () {
              context.push('/office/whatsapp-setup');
            },
          ),

          const SizedBox(height: 80),
        ],
      ),
    );
  }
}
