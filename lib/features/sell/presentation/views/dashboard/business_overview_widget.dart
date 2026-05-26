import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/empty_space.dart';
import 'sections/business_metrics_section.dart';
import 'sections/business_activity_summary_section.dart';
import 'sections/business_leads_section.dart';
import 'sections/business_events_section.dart';
import 'sections/business_employees_section.dart';
import 'sections/business_services_section.dart';
import '../finances/business_accounting_page.dart';
import 'business_dashboard_kpis.dart';
import 'business_dashboard_financial_chart.dart';
import 'package:connek_frontend/features/posts/widgets/metrics_donut_chart.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessOverviewWidget extends ConsumerWidget {
  const BusinessOverviewWidget({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final businessData = ref.watch(businessProvider);
    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};

    return businessData.when(
      data: (data) => LayoutBuilder(
        builder: (context, constraints) {
          final isDesktop = constraints.maxWidth > 900;
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: Column(
              children: [
                const EmptySpace(height: 20),

                // --- Stripe Verification Card ---
                _StripeVerificationCard(businessProfile: data.businessProfile),

                // --- Metric Blocks ---
                BusinessMetricsSection(
                  totalRequests: data.totalRequests,
                  monthEarnings: data.monthEarnings,
                  t: t,
                ),
                const SizedBox(height: 20),

                if (data.businessProfile?['id'] != null)
                  BusinessDashboardKpis(
                    businessId: data.businessProfile!['id'] as int,
                  ),

                const SizedBox(height: 16),

                // --- Financial chart (mini) ---
                if (data.businessProfile?['id'] != null)
                  BusinessDashboardFinancialChart(
                    businessId: data.businessProfile!['id'] as int,
                  ),

                const SizedBox(height: 16),

                // --- Performance donut (mini chart) ---
                MetricsDonutChart(
                  title: 'Rendimiento del mes',
                  subtitle: 'Distribución por canal',
                  centerLabel: 'Total',
                  segments: [
                    DonutSegment(
                      label: 'Leads',
                      value: (data.recentLeads.length).toDouble(),
                      color: CkColors.primary500,
                    ),
                    DonutSegment(
                      label: 'Cotizaciones',
                      value: (data.quotes.length).toDouble(),
                      color: CkColors.warning500,
                    ),
                    DonutSegment(
                      label: 'Servicios',
                      value: (data.services.length).toDouble(),
                      color: CkColors.success500,
                    ),
                    DonutSegment(
                      label: 'Eventos',
                      value: (data.events.length).toDouble(),
                      color: CkColors.secondary500,
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                BusinessActivitySummarySection(
                  leads: data.recentLeads,
                  quotes: data.quotes,
                  t: t,
                ),
                const SizedBox(height: 20),

                if (isDesktop) ...[
                  // Desktop Grid Layout
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Column 1: Leads (60%)
                      Expanded(
                        flex: 3,
                        child: BusinessLeadsSection(
                          leads: data.recentLeads,
                          t: t,
                        ),
                      ),
                      const SizedBox(width: 20),
                      // Column 2: Events (40%)
                      Expanded(
                        flex: 2,
                        child: BusinessEventsSection(events: data.events, t: t),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Column 1: Employees
                      Expanded(
                        child: BusinessEmployeesSection(
                          employees: data.employees,
                          t: t,
                        ),
                      ),
                      const SizedBox(width: 20),
                      // Column 2: Services
                      Expanded(
                        child: BusinessServicesSection(
                          services: data.services,
                          t: t,
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  // Mobile Vertical Layout
                  BusinessLeadsSection(leads: data.recentLeads, t: t),
                  const SizedBox(height: 20),
                  BusinessEventsSection(events: data.events, t: t),
                  const SizedBox(height: 20),
                  BusinessEmployeesSection(employees: data.employees, t: t),
                  const SizedBox(height: 20),
                  BusinessServicesSection(services: data.services, t: t),
                ],

                const SizedBox(height: 24),
                const BusinessAccountingContent(),

                const SizedBox(height: 20),
              ],
            ),
          );
        },
      ),
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, stack) => Center(child: Text('Error: $err')),
    );
  }
}

class _StripeVerificationCard extends StatelessWidget {
  final Map<String, dynamic>? businessProfile;
  const _StripeVerificationCard({required this.businessProfile});

  @override
  Widget build(BuildContext context) {
    if (businessProfile == null) return const SizedBox.shrink();

    final stripeId = businessProfile!['stripe_id'];
    final validated = businessProfile!['validated'] == true;
    if (stripeId != null && validated) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasStripe = stripeId != null;
    final accent = hasStripe ? CkColors.warning500 : CkColors.primary500;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? CkColors.neutral0.withOpacity(0.04) : CkColors.neutral0,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? CkColors.neutral0.withOpacity(0.08) : CkColors.neutral1000.withOpacity(0.06),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: accent.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  hasStripe
                      ? HugeIcons.strokeRoundedAlert02
                      : HugeIcons.strokeRoundedCreditCard,
                  size: 20,
                  color: accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasStripe ? 'Verificación pendiente' : 'Configurar pagos',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isDark ? CkColors.neutral0 : CkColors.black87,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasStripe
                          ? 'Completa tu verificación para recibir pagos'
                          : 'Conecta Stripe para aceptar pagos de tus clientes',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 12,
                        color: isDark ? CkColors.white54 : CkColors.black45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              onPressed: () {
                // TODO: Navigate to Stripe setup
              },
              style: TextButton.styleFrom(
                backgroundColor: accent.withOpacity(0.1),
                foregroundColor: accent,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                hasStripe ? 'Completar verificación' : 'Configurar Stripe',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
