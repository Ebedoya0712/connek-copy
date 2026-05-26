import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:url_launcher/url_launcher.dart';
import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/features/support/presentation/pages/support_chat_page.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class ClientDashboardSupport extends ConsumerWidget {
  const ClientDashboardSupport({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppBreakpoints.ultraWide),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Hero Banner ──────────────────────────────────────────────
                _HeroBanner(t: t),

                // ── Contenido ────────────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Acciones rápidas
                      _SectionLabel(
                        label: t['client_support_quick_actions'] ?? 'Acciones Rápidas',
                        isDark: isDark,
                      ),
                      const SizedBox(height: 14),
                      _QuickActionsGrid(isDark: isDark, t: t, context: context),

                      const SizedBox(height: 36),

                      // FAQ
                      _SectionLabel(
                        label: t['client_support_faq'] ?? 'Preguntas Frecuentes',
                        isDark: isDark,
                      ),
                      const SizedBox(height: 14),
                      _FAQSection(isDark: isDark),

                      const SizedBox(height: 36),

                      // Legal
                      _LegalLinks(isDark: isDark, context: context),

                      const SizedBox(height: 32),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Hero Banner
// ─────────────────────────────────────────────────────────────────────────────

class _HeroBanner extends StatelessWidget {
  final Map<String, String> t;
  const _HeroBanner({required this.t});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            CkColors.neutral900,
            CkColors.primary800,
            CkColors.info900,
          ],
        ),
      ),
      child: Stack(
        children: [
          // Círculos decorativos de fondo
          Positioned(
            top: -40,
            right: -40,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: CkColors.neutral0.withValues(alpha: 0.04),
              ),
            ),
          ),
          Positioned(
            bottom: -20,
            left: -30,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: CkColors.neutral0.withValues(alpha: 0.04),
              ),
            ),
          ),

          // Contenido
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 60, 24, 36),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Back button
                  Align(
                    alignment: Alignment.centerLeft,
                    child: GestureDetector(
                      onTap: () => context.go('/profile'),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: CkColors.neutral0.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.arrow_back_ios_new_rounded, color: CkColors.neutral0, size: 18),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  // Logo blanco
                  Center(
                    child: Image.asset(
                      'assets/images/conneck_logo_white.png',
                      height: 36,
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Título
                  Text(
                    t['client_support_title'] ?? 'Soporte y Ayuda',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: CkColors.neutral0,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    t['client_support_subtitle'] ?? '¿Cómo podemos ayudarte hoy?',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 14,
                      color: CkColors.neutral0.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Section Label
// ─────────────────────────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final String label;
  final bool isDark;
  const _SectionLabel({required this.label, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 3,
          height: 18,
          decoration: BoxDecoration(
            color: CkColors.primary800,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: isDark ? CkColors.neutral0 : CkColors.neutral900,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Quick Actions Grid
// ─────────────────────────────────────────────────────────────────────────────

class _QuickActionsGrid extends StatelessWidget {
  final bool isDark;
  final Map<String, String> t;
  final BuildContext context;

  const _QuickActionsGrid({
    required this.isDark,
    required this.t,
    required this.context,
  });

  @override
  Widget build(BuildContext context) {
    final actions = [
      _ActionData(
        icon: HugeIcons.strokeRoundedMessage01,
        label: 'Chat de Soporte',
        subtitle: 'Respuesta inmediata',
        gradient: const LinearGradient(
          colors: [CkColors.info500, CkColors.info700],
        ),
        onTap: () {
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            backgroundColor: Colors.transparent,
            builder: (_) => Container(
              height: MediaQuery.of(context).size.height * 0.92,
              decoration: const BoxDecoration(
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              clipBehavior: Clip.antiAlias,
              child: const SupportChatPage(),
            ),
          );
        },
      ),
      _ActionData(
        icon: HugeIcons.strokeRoundedCall,
        label: 'Llámanos',
        subtitle: 'Lun–Vie 9am–6pm',
        gradient: const LinearGradient(
          colors: [CkColors.success500, CkColors.success600],
        ),
        onTap: () async {
          final uri = Uri(scheme: 'tel', path: '+1234567890');
          if (await canLaunchUrl(uri)) await launchUrl(uri);
        },
      ),
      _ActionData(
        icon: HugeIcons.strokeRoundedMail01,
        label: 'Correo',
        subtitle: 'support@connek.com',
        gradient: const LinearGradient(
          colors: [CkColors.error500, CkColors.error700],
        ),
        onTap: () async {
          final uri = Uri(
            scheme: 'mailto',
            path: 'support@connek.com',
            query: 'subject=Consulta de Soporte',
          );
          if (await canLaunchUrl(uri)) await launchUrl(uri);
        },
      ),
      _ActionData(
        icon: HugeIcons.strokeRoundedFlag01,
        label: 'Reportar',
        subtitle: 'Reportar un problema',
        gradient: const LinearGradient(
          colors: [CkColors.warning500, CkColors.warning600],
        ),
        onTap: () => _showReportDialog(context),
      ),
    ];

    return LayoutBuilder(builder: (context, constraints) {
      final isWide = constraints.maxWidth >= AppBreakpoints.laptop;
      final crossAxis = isWide ? 4 : 2;
      final itemWidth = (constraints.maxWidth - (crossAxis - 1) * 14) / crossAxis;
      final itemHeight = itemWidth * 0.9;

      return Wrap(
        spacing: 14,
        runSpacing: 14,
        children: actions.map((a) {
          return SizedBox(
            width: itemWidth,
            height: itemHeight,
            child: _ActionCard(data: a, isDark: isDark),
          );
        }).toList(),
      );
    });
  }

  void _showReportDialog(BuildContext ctx) {
    final controller = TextEditingController();
    showDialog(
      context: ctx,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Reportar un Problema',
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.bold),
        ),
        content: TextField(
          controller: controller,
          maxLines: 4,
          decoration: InputDecoration(
            hintText: 'Describe el problema que estás experimentando...',
            hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(ctx).showSnackBar(
                SnackBar(
                  content: Text(
                    'Reporte enviado. ¡Gracias!',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', ),
                  ),
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              );
            },
            child: const Text('Enviar'),
          ),
        ],
      ),
    );
  }
}

class _ActionData {
  final IconData icon;
  final String label;
  final String subtitle;
  final Gradient gradient;
  final VoidCallback onTap;

  const _ActionData({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.gradient,
    required this.onTap,
  });
}

class _ActionCard extends StatelessWidget {
  final _ActionData data;
  final bool isDark;

  const _ActionCard({required this.data, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: data.onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: CkColors.neutral1000.withValues(alpha: isDark ? 0.3 : 0.07),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Icono con gradiente
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: data.gradient,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(data.icon, color: CkColors.neutral0, size: 20),
              ),
              // Textos abajo
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    data.label,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral900,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    data.subtitle,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 11,
                      color: isDark ? CkColors.neutral400 : CkColors.neutral500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FAQ Section
// ─────────────────────────────────────────────────────────────────────────────

class _FAQSection extends StatelessWidget {
  final bool isDark;
  const _FAQSection({required this.isDark});

  static const _faqs = [
    (
      q: '¿Cómo solicito un reembolso?',
      a: 'Puedes solicitar un reembolso desde la sección de historial de pedidos, seleccionando la orden y tocando "Solicitar Reembolso".',
    ),
    (
      q: '¿Cuáles son los métodos de pago aceptados?',
      a: 'Aceptamos tarjetas de crédito/débito, transferencias bancarias y pagos en efectivo a través de nuestros socios.',
    ),
    (
      q: '¿Cómo cambio mi contraseña?',
      a: 'Ve a tu Perfil → Configuración → Seguridad para actualizar tu contraseña.',
    ),
    (
      q: '¿Cómo cancelo un pedido?',
      a: 'Puedes cancelar un pedido desde el historial de pedidos siempre que el proveedor no lo haya aceptado aún.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: isDark ? 0.3 : 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Column(
          children: List.generate(_faqs.length, (i) {
            final faq = _faqs[i];
            return Column(
              children: [
                ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  title: Text(
                    faq.q,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral900,
                    ),
                  ),
                  iconColor: CkColors.primary800,
                  collapsedIconColor:
                      isDark ? CkColors.neutral400 : CkColors.neutral500,
                  children: [
                    Text(
                      faq.a,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 13,
                        height: 1.6,
                        color: isDark ? CkColors.neutral400 : CkColors.neutral600,
                      ),
                    ),
                  ],
                ),
                if (i < _faqs.length - 1)
                  Divider(
                    height: 1,
                    indent: 20,
                    endIndent: 20,
                    color: isDark ? CkColors.neutral700 : CkColors.neutral200,
                  ),
              ],
            );
          }),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Legal Links
// ─────────────────────────────────────────────────────────────────────────────

class _LegalLinks extends StatelessWidget {
  final bool isDark;
  final BuildContext context;
  const _LegalLinks({required this.isDark, required this.context});

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontFamily: 'GoogleSansFlex', 
      fontSize: 13,
      color: isDark ? CkColors.neutral400 : CkColors.neutral500,
    );

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        TextButton(
          onPressed: () => context.push('/legal/terms'),
          child: Text('Términos de Servicio', style: style),
        ),
        Text('·', style: style),
        TextButton(
          onPressed: () => context.push('/legal/privacy'),
          child: Text('Política de Privacidad', style: style),
        ),
      ],
    );
  }
}
