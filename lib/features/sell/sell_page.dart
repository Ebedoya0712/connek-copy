import 'dart:math';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/models/accounts_model.dart';
import '../../features/auth/providers/accounts_provider.dart';
import '../../core/theme/locale_provider.dart';
import '../../core/ui/componentes/widgets/pill_menu_widget.dart';
import '../../core/ui/componentes/widgets/empty_space.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';
import 'package:connek_frontend/core/ui/animations/ck_animated_switcher.dart';

class SellPage extends ConsumerStatefulWidget {
  const SellPage({super.key});

  @override
  ConsumerState<SellPage> createState() => _SellPageState();
}

class _SellPageState extends ConsumerState<SellPage>
    with TickerProviderStateMixin {
  late AnimationController _bgAnim;
  late AnimationController _enterAnim;
  late Animation<double> _fade;
  late Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();

    _bgAnim = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 9),
    )..repeat(reverse: true);

    _enterAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );

    _fade = CurvedAnimation(parent: _enterAnim, curve: Curves.easeOut);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.10),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _enterAnim, curve: Curves.easeOutCubic));

    _enterAnim.forward();
  }

  @override
  void dispose() {
    _bgAnim.dispose();
    _enterAnim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final businesses = ref.watch(userBusinessesProvider);
    final t = ref.watch(translationProvider).value ?? {};

    final allBusinesses = businesses;

    final hasBusiness = allBusinesses.isNotEmpty;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Sell page comparte la paleta brand-neutral del resto del app:
    // dark = `CkBnk.bnk1` (#26262B), light = `neutral100`. Antes usaba
    // `neutral1000` (negro puro) y se veía desconectada del scaffold.
    final surfaceColor = isDark ? CkBnk.bnk1 : CkColors.neutral100;

    return Scaffold(
      backgroundColor: surfaceColor,
      body: AnimatedBuilder(
        animation: _bgAnim,
        builder: (context, child) => Stack(
          children: [
            // ── Subtle theme-aware backdrop ──────────────────────────────
            // Radial gradient con la paleta CkBnk en dark (bnk0 → bnk1) y
            // neutral en light. Mantiene un hint de movimiento sin tirar
            // a negro puro (que rompía el lenguaje visual del resto).
            Container(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(
                    0.35 * sin(_bgAnim.value * 2 * pi),
                    -0.20 + 0.18 * cos(_bgAnim.value * 2 * pi),
                  ),
                  radius: 1.55,
                  colors: isDark
                      ? const [CkBnk.bnk1, CkBnk.bnk0]
                      : const [CkColors.neutral0, CkColors.neutral100],
                ),
              ),
            ),
            child!,
          ],
        ),
        child: FadeTransition(
          opacity: _fade,
          child: SlideTransition(
            position: _slide,
            child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const EmptySpace(),

                      // ── Icon chip (decoración inicial — siempre visible) ──
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: (isDark ? CkColors.neutral0 : CkColors.neutral1000)
                              .withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: (isDark ? CkColors.neutral0 : CkColors.neutral1000)
                                .withValues(alpha: 0.10),
                          ),
                        ),
                        child: Icon(
                          HugeIcons.strokeRoundedStore01,
                          color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                          size: 28,
                        ),
                      ),
                      const SizedBox(height: 28),

                      // ── Headline ───────────────────────────────────────────
                      Text(
                        hasBusiness ? 'Welcome\nback.' : 'Sell &\nScale.',
                        style: TextStyle(
                          color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                          fontSize: 54,
                          fontWeight: FontWeight.w800,
                          height: 1.04,
                          letterSpacing: -2.2,
                        ),
                      ),

                      const SizedBox(height: 20),

                      // ── Subtitle ───────────────────────────────────────────
                      Text(
                        hasBusiness
                            ? 'Entra a tu negocio y maneja\nleads, agenda, ventas y más.'
                            : 'Vista rápida del módulo Business con\n'
                                'la misma estructura de la app real.',
                        style: TextStyle(
                          color: (isDark ? CkColors.neutral0 : CkColors.neutral1000)
                              .withValues(alpha: 0.55),
                          fontSize: 16,
                          height: 1.65,
                          fontWeight: FontWeight.w400,
                        ),
                      ),

                      const SizedBox(height: 28),

                      // ── Sección que cambia según hasBusiness ──────────────
                      //   No tiene negocio  → demo phone + CTA "Create"
                      //   Sí tiene negocio  → hero cards de cada negocio
                      //                       (header image + avatar + nombre +
                      //                       "Abrir negocio") + CTA "Crear otro"
                      Text(
                        hasBusiness
                            ? (t['sell_your_businesses'] ?? 'Tus negocios')
                            : 'Demo interactiva estilo app real',
                        style: TextStyle(
                          color: (isDark ? CkColors.neutral0 : CkColors.neutral1000)
                              .withValues(alpha: 0.88),
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                        ),
                      ),

                      const SizedBox(height: 14),

                      if (hasBusiness) ...[
                        ...allBusinesses.map(
                          (biz) => Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: _BusinessHeroCard(
                              business: biz,
                              onTap: () {
                                ref
                                    .read(activeAccountProvider.notifier)
                                    .selectBusiness(biz);
                                context.go('/business');
                              },
                            ),
                          ),
                        ),
                      ] else
                        const _BusinessInterfaceMicroDemo(),

                      // ── Create business CTA ─────────────────────────────────
                      const SizedBox(height: 20),
                      _PrimaryButton(
                        label: hasBusiness
                            ? (t['sell_create_another'] ?? 'Crear otro negocio')
                            : (t['sell_create_business'] ?? 'Create a business'),
                        onTap: () => context.go('/business/create/step1'),
                      ),

                      // Bottom nav clearance (SafeArea already handles the safe-area inset)
                      const SizedBox(height: 88),
                    ],
                  ),
                ),
              ),
          ),
        ),
      ),
    );
  }
}

// ── Shared widgets ────────────────────────────────────────────────────────────

class _BusinessInterfaceMicroDemo extends StatefulWidget {
  const _BusinessInterfaceMicroDemo();

  @override
  State<_BusinessInterfaceMicroDemo> createState() =>
      _BusinessInterfaceMicroDemoState();
}

class _BusinessInterfaceMicroDemoState
    extends State<_BusinessInterfaceMicroDemo> {
  int _selectedTab = 0;
  int _direction = 1;

  List<Map<String, dynamic>> get _pillItems => _phoneDemoTabs
      .map(
        (tab) => {
          'icon': tab.icon,
          'label': tab.shortLabel,
          'route': '/demo/${tab.shortLabel.toLowerCase()}',
        },
      )
      .toList();

  @override
  Widget build(BuildContext context) {
    final tab = _phoneDemoTabs[_selectedTab];
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Wrapper around the iPhone mockup: a card with theme-aware surface and
    // border so it doesn't sit on a purple haze anymore. The phone screen
    // itself stays dark — that's the in-app look, identical regardless of
    // the host theme, which is more realistic.
    final wrapperBg = isDark
        ? CkColors.neutral0.withValues(alpha: 0.05)
        : CkColors.neutral1000.withValues(alpha: 0.03);
    final wrapperBorder = isDark
        ? CkColors.white10
        : CkColors.neutral1000.withValues(alpha: 0.08);
    // iPhone-style chassis: thin metallic frame around the screen. In light
    // mode we use a soft titanium tone, in dark we use a near-black bezel
    // with a hairline highlight on top.
    final phoneChassis = isDark
        ? CkBnk.bnk1
        : CkColors.neutral900;
    final phoneFrameHighlight = isDark
        ? CkColors.neutral0.withValues(alpha: 0.08)
        : CkColors.neutral0.withValues(alpha: 0.18);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: wrapperBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: wrapperBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Prueba esta vista tipo teléfono (datos demo)',
            style: TextStyle(
              color: (isDark ? CkColors.neutral0 : CkColors.neutral1000)
                  .withValues(alpha: 0.9),
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 290),
              child: AspectRatio(
                // iPhone 15 Pro aspect ratio (W:H = 19.5:9 inverted) — slightly
                // taller than the previous 9/19.5 generic mockup so the device
                // reads as an iPhone instead of a generic Android slab.
                aspectRatio: 9 / 19.5,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: phoneChassis,
                    // iPhone 15+ corner radius is roughly 55px on a real
                    // device; scaled here to look correct at this mockup
                    // size. The inner ClipRRect uses a slightly smaller
                    // radius so there's a visible bezel ring.
                    borderRadius: BorderRadius.circular(36),
                    border: Border.all(
                      color: phoneFrameHighlight,
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: CkColors.neutral1000.withValues(alpha: isDark ? 0.50 : 0.20),
                        blurRadius: 24,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(32),
                    child: Stack(
                      children: [
                        // Screen content — refleja el dark surface real
                        // de la app (CkBnk.bnk1, #26262B). Gradient sutil
                        // bnk1 → bnk0 para un toque de profundidad sin
                        // saltar a negro puro.
                        Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [CkBnk.bnk1, CkBnk.bnk0],
                        ),
                      ),
                      child: Column(
                        children: [
                          // Reserve space for the Dynamic Island so the
                          // app's top bar doesn't render under the
                          // pill-shaped cutout.
                          const SizedBox(height: 28),
                          const Padding(
                            padding: EdgeInsets.fromLTRB(8, 4, 8, 6),
                            child: _MiniGlobalTopBar(),
                          ),
                          const SizedBox(height: 2),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Container(
                              height: 44,
                              margin: const EdgeInsets.only(top: 2),
                              decoration: BoxDecoration(
                                color: CkColors.neutral0.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(100),
                                border: Border.all(
                                  color: CkColors.white10,
                                ),
                              ),
                              child: Center(
                                child: PillMenuWidget(
                                  items: _pillItems,
                                  selectedIndex: _selectedTab,
                                  asAppBarExtension: true,
                                  onTabSelected: (index) {
                                    setState(() {
                                      _direction = index >= _selectedTab ? 1 : -1;
                                      _selectedTab = index;
                                    });
                                  },
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 10),
                            child: _MiniBusinessUpsellBanner(),
                          ),
                          const SizedBox(height: 8),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: CkAnimatedTabSwitcher(
                              direction: _direction,
                              child: KeyedSubtree(
                                key: ValueKey('mini-${tab.shortLabel}'),
                                child: _buildRealMiniComponents(tab),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              child: CkAnimatedTabSwitcher(
                                direction: _direction,
                                duration: const Duration(milliseconds: 320),
                                child: Container(
                                key: ValueKey('panel-${tab.shortLabel}'),
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: CkColors.neutral0.withValues(alpha: 0.04),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: CkColors.neutral0.withValues(alpha: 0.09),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (tab.shortLabel != 'Resumen' &&
                                        tab.shortLabel != 'Facturas') ...[
                                      Text(
                                        tab.panelTitle,
                                        style: TextStyle(
                                          color: CkColors.neutral0.withValues(
                                            alpha: 0.88,
                                          ),
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                    ],
                                    Expanded(
                                      child: SingleChildScrollView(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            if (tab.shortLabel ==
                                                'Bookings') ...[
                                              const _MiniBookingsSearchBar(),
                                              const SizedBox(height: 8),
                                              const _MiniBookingsFilters(),
                                              const SizedBox(height: 8),
                                              ..._miniBookings.map(
                                                (booking) => Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        bottom: 7,
                                                      ),
                                                  child: _MiniBookingCard(
                                                    booking: booking,
                                                  ),
                                                ),
                                              ),
                                            ] else if (tab.shortLabel ==
                                                'Resumen') ...[
                                              const _MiniResumenPanel(),
                                            ] else if (tab.shortLabel ==
                                                'Facturas') ...[
                                              const _MiniFacturasPanel(),
                                            ] else ...[
                                              Wrap(
                                                spacing: 6,
                                                runSpacing: 6,
                                                children: tab.chips
                                                    .map(
                                                      (chip) =>
                                                          _MiniActivityChip(
                                                            text: chip,
                                                            accent: tab.accent,
                                                          ),
                                                    )
                                                    .toList(),
                                              ),
                                              const SizedBox(height: 8),
                                              ...tab.items.map(
                                                (item) => Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        bottom: 7,
                                                      ),
                                                  child: _MiniFeedRow(
                                                    item: item,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    const SizedBox(height: 2),
                                  ],
                                ),
                              ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Padding(
                            padding: EdgeInsets.fromLTRB(8, 0, 8, 8),
                            child: _MiniGlobalBottomNav(),
                          ),
                        ],
                      ),
                    ),
                        // Dynamic Island — pill cutout centered at the top.
                        // Sits over the screen, mimicking the iPhone 15 Pro
                        // sensor cluster. Slightly offset down so it doesn't
                        // touch the bezel and reads as a real island.
                        Positioned(
                          top: 8,
                          left: 0,
                          right: 0,
                          child: Center(
                            child: Container(
                              width: 84,
                              height: 22,
                              decoration: BoxDecoration(
                                color: CkColors.neutral1000,
                                borderRadius: BorderRadius.circular(20),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRealMiniComponents(_PhoneDemoTabData tab) {
    if (tab.shortLabel == 'Resumen' || tab.shortLabel == 'Facturas') {
      return const SizedBox.shrink();
    }

    return Row(
      children: [
        Expanded(
          child: _MiniBusinessMetricCard(
            label: tab.metricLeftLabel,
            value: tab.metricLeftValue,
            accent: tab.accent,
            icon: tab.icon,
            trendText: '+12%',
            sinceText: 'vs semana anterior',
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _MiniBusinessMetricCard(
            label: tab.metricRightLabel,
            value: tab.metricRightValue,
            accent: CkColors.info400,
            icon: HugeIcons.strokeRoundedChartHistogram,
            trendText: '+8%',
            sinceText: 'últimos 7 días',
          ),
        ),
      ],
    );
  }
}

class _PhoneDemoTabData {
  final String shortLabel;
  final String title;
  final IconData icon;
  final Color accent;
  final String metricLeftLabel;
  final String metricLeftValue;
  final String metricRightLabel;
  final String metricRightValue;
  final String panelTitle;
  final List<String> chips;
  final List<_PhoneDemoFeedItem> items;
  final String actionLabel;

  const _PhoneDemoTabData({
    required this.shortLabel,
    required this.title,
    required this.icon,
    required this.accent,
    required this.metricLeftLabel,
    required this.metricLeftValue,
    required this.metricRightLabel,
    required this.metricRightValue,
    required this.panelTitle,
    required this.chips,
    required this.items,
    required this.actionLabel,
  });
}

class _PhoneDemoFeedItem {
  final String title;
  final String subtitle;
  final String status;

  const _PhoneDemoFeedItem({
    required this.title,
    required this.subtitle,
    required this.status,
  });
}

class _MiniBookingDemo {
  final String title;
  final String status;
  final String type;
  final String id;
  final String location;
  final String date;
  final String timeRange;
  final String clientName;
  final String agentName;

  const _MiniBookingDemo({
    required this.title,
    required this.status,
    required this.type,
    required this.id,
    required this.location,
    required this.date,
    required this.timeRange,
    required this.clientName,
    required this.agentName,
  });
}

class _MiniInvoiceDemo {
  final String code;
  final String clientName;
  final String title;
  final String date;
  final String amount;
  final String status;
  final bool showQuickAdd;

  const _MiniInvoiceDemo({
    required this.code,
    required this.clientName,
    required this.title,
    required this.date,
    required this.amount,
    required this.status,
    this.showQuickAdd = false,
  });
}

class _MiniResumenLead {
  final String name;
  final String subtitle;
  final String budget;
  final String status;

  const _MiniResumenLead({
    required this.name,
    required this.subtitle,
    required this.budget,
    required this.status,
  });
}

const _miniBookings = [
  _MiniBookingDemo(
    title: 'Lash Refill',
    status: 'Confirmada',
    type: 'Servicio',
    id: 'BK-204',
    location: 'Studio Norte',
    date: '1 Mar 2026',
    timeRange: '10:30 - 11:30',
    clientName: 'Ana P.',
    agentName: 'Diana M.',
  ),
  _MiniBookingDemo(
    title: 'Haircut + Beard',
    status: 'Pendiente',
    type: 'Servicio',
    id: 'BK-205',
    location: 'Sucursal Centro',
    date: '1 Mar 2026',
    timeRange: '11:15 - 12:00',
    clientName: 'Diego R.',
    agentName: 'Luis G.',
  ),
  _MiniBookingDemo(
    title: 'Nail Retouch',
    status: 'Completada',
    type: 'Servicio',
    id: 'BK-198',
    location: 'Studio Norte',
    date: '28 Feb 2026',
    timeRange: '16:00 - 16:40',
    clientName: 'Carla M.',
    agentName: 'Paola V.',
  ),
];

const _miniInvoices = [
  _MiniInvoiceDemo(
    code: '#INV-00931',
    clientName: 'Cliente Demo',
    title: 'Sesión bienestar premium · 2h',
    date: '27 Feb 2026',
    amount: '\$120.00',
    status: 'Pending',
  ),
  _MiniInvoiceDemo(
    code: '#INV-00922',
    clientName: 'User Ficticio',
    title: 'Paquete relax completo · 90 min',
    date: '12 Feb 2026',
    amount: '\$95.00',
    status: 'Pending',
    showQuickAdd: true,
  ),
];

const _miniResumenLeads = [
  _MiniResumenLead(
    name: 'User Super',
    subtitle: 'Sin descripción',
    budget: '',
    status: 'Pendiente',
  ),
  _MiniResumenLead(
    name: 'WilsonBBBBBBiiiiii Manyomaiiiii',
    subtitle: 'xdf',
    budget: 'Presupuesto: \$2',
    status: 'Pendiente',
  ),
  _MiniResumenLead(
    name: 'WilsonBBBBBBiiiiii Manyomaiiiii',
    subtitle: 'uuwa',
    budget: 'Presupuesto: \$2',
    status: 'Pendiente',
  ),
];

const _phoneDemoTabs = [
  _PhoneDemoTabData(
    shortLabel: 'Resumen',
    title: 'Resumen',
    icon: HugeIcons.strokeRoundedDashboardSquare01,
    accent: CkColors.success400,
    metricLeftLabel: 'Solicitudes',
    metricLeftValue: '18',
    metricRightLabel: 'Este mes',
    metricRightValue: '\$2.4K',
    panelTitle: 'Actividad de hoy',
    chips: ['Ganancias', 'Tráfico', 'Pagos'],
    items: [
      _PhoneDemoFeedItem(
        title: 'Leads nuevos',
        subtitle: '3 en las últimas 2 horas',
        status: 'Nuevo',
      ),
      _PhoneDemoFeedItem(
        title: 'Reservas confirmadas',
        subtitle: '2 para esta tarde',
        status: 'Ok',
      ),
      _PhoneDemoFeedItem(
        title: 'Factura #204',
        subtitle: 'Marcada como pagada',
        status: 'Pago',
      ),
    ],
    actionLabel: 'Ver resumen completo',
  ),
  _PhoneDemoTabData(
    shortLabel: 'Bookings',
    title: 'Bookings',
    icon: HugeIcons.strokeRoundedCalendar01,
    accent: CkColors.success500,
    metricLeftLabel: 'Hoy',
    metricLeftValue: '8 citas',
    metricRightLabel: 'Pendientes',
    metricRightValue: '2 confirmar',
    panelTitle: 'Agenda del día',
    chips: ['Próximas', 'Confirmadas', 'Reagendar'],
    items: [
      _PhoneDemoFeedItem(
        title: '10:30 · Ana P.',
        subtitle: 'Lash Refill · Confirmada',
        status: 'Confirmada',
      ),
      _PhoneDemoFeedItem(
        title: '11:15 · Diego R.',
        subtitle: 'Haircut + Beard · Pendiente',
        status: 'Pendiente',
      ),
      _PhoneDemoFeedItem(
        title: '12:10 · Carla M.',
        subtitle: 'Nail Retouch · Reprogramar',
        status: 'Reagendar',
      ),
    ],
    actionLabel: 'Abrir bookings',
  ),
  _PhoneDemoTabData(
    shortLabel: 'Facturas',
    title: 'Facturas',
    icon: HugeIcons.strokeRoundedReceiptDollar,
    accent: CkColors.warning500,
    metricLeftLabel: 'Emitidas',
    metricLeftValue: '14',
    metricRightLabel: 'Pendiente',
    metricRightValue: '\$340',
    panelTitle: 'Control de facturación',
    chips: ['Pagadas', 'Pendientes', 'Vencidas'],
    items: [
      _PhoneDemoFeedItem(
        title: 'Factura #204',
        subtitle: 'Cliente: Ana P. · Pagada',
        status: 'Paid',
      ),
      _PhoneDemoFeedItem(
        title: 'Factura #205',
        subtitle: 'Cliente: Diego R. · Pendiente',
        status: 'Pendiente',
      ),
      _PhoneDemoFeedItem(
        title: 'Factura #206',
        subtitle: 'Cliente: Carla M. · Vence mañana',
        status: 'Por vencer',
      ),
    ],
    actionLabel: 'Abrir facturas',
  ),
];

class _MiniBusinessUpsellBanner extends StatelessWidget {
  const _MiniBusinessUpsellBanner();

  @override
  Widget build(BuildContext context) {
    // Lives inside the (always-dark) phone screen, so we don't tie its
    // colors to the host theme. We just drop the purple — neutral white
    // tint reads as a serious in-app banner without the marketing-y
    // violet that the rest of the page no longer uses.
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: CkColors.neutral0.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: CkColors.neutral0.withValues(alpha: 0.14),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: CkColors.white12,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(
              HugeIcons.strokeRoundedLock,
              size: 12,
              color: CkColors.neutral0.withValues(alpha: 0.9),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Adquiere el modo Business para descubrir más funciones.',
              style: TextStyle(
                color: CkColors.neutral0.withValues(alpha: 0.9),
                fontSize: 9,
                height: 1.25,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniBusinessMetricCard extends StatelessWidget {
  final String label;
  final String value;
  final Color accent;
  final IconData icon;
  final String trendText;
  final String sinceText;

  const _MiniBusinessMetricCard({
    required this.label,
    required this.value,
    required this.accent,
    required this.icon,
    required this.trendText,
    required this.sinceText,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: CkColors.neutral0.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.09)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: CkColors.neutral0.withValues(alpha: 0.55),
                    fontSize: 8.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: accent.withValues(alpha: 0.24)),
                ),
                child: Icon(icon, size: 11, color: accent),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              color: CkColors.neutral0.withValues(alpha: 0.95),
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: CkColors.success500.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  trendText,
                  style: const TextStyle(
                    color: CkColors.success500,
                    fontSize: 8,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  sinceText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: CkColors.neutral0.withValues(alpha: 0.45),
                    fontSize: 7.8,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniActivityChip extends StatelessWidget {
  final String text;
  final Color accent;

  const _MiniActivityChip({required this.text, required this.accent});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: accent.withValues(alpha: 0.24)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: CkColors.neutral0.withValues(alpha: 0.9),
          fontSize: 8.7,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _MiniBookingsSearchBar extends StatelessWidget {
  const _MiniBookingsSearchBar();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: CkColors.neutral0.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: CkColors.white10),
      ),
      child: Row(
        children: [
          Icon(
            HugeIcons.strokeRoundedSearch01,
            size: 12,
            color: CkColors.neutral0.withValues(alpha: 0.55),
          ),
          const SizedBox(width: 6),
          Text(
            'Buscar reservaciones',
            style: TextStyle(
              color: CkColors.neutral0.withValues(alpha: 0.52),
              fontSize: 9,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniBookingsFilters extends StatelessWidget {
  const _MiniBookingsFilters();

  @override
  Widget build(BuildContext context) {
    const filters = ['Todos', 'Próximas', 'Completadas', 'Canceladas'];
    return SizedBox(
      height: 20,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: filters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 4),
        itemBuilder: (context, index) {
          final isSelected = index == 1;
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: isSelected
                  ? CkColors.primary500
                  : CkColors.neutral0.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: isSelected
                    ? CkColors.primary500
                    : CkColors.white10,
              ),
            ),
            child: Text(
              filters[index],
              style: TextStyle(
                color: isSelected
                    ? CkColors.neutral0
                    : CkColors.neutral0.withValues(alpha: 0.72),
                fontSize: 8,
                fontWeight: FontWeight.w700,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MiniBookingCard extends StatelessWidget {
  final _MiniBookingDemo booking;

  const _MiniBookingCard({required this.booking});

  @override
  Widget build(BuildContext context) {
    final statusColor = switch (booking.status) {
      'Pendiente' => CkColors.warning500,
      'Cancelada' => CkColors.error500,
      'Completada' => CkColors.success500,
      _ => CkColors.success500,
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: CkColors.neutral0.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: CkColors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                HugeIcons.strokeRoundedCalendar01,
                size: 11,
                color: CkColors.neutral0.withValues(alpha: 0.85),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  booking.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: CkColors.neutral0,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  booking.status,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 7.3,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${booking.type} • ${booking.id}  ·  ${booking.location}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: CkColors.info400,
              fontSize: 7.8,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Icon(
                HugeIcons.strokeRoundedCalendar01,
                size: 10,
                color: CkColors.neutral0.withValues(alpha: 0.55),
              ),
              const SizedBox(width: 4),
              Text(
                booking.date,
                style: TextStyle(
                  color: CkColors.neutral0.withValues(alpha: 0.62),
                  fontSize: 7.8,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                HugeIcons.strokeRoundedTime01,
                size: 10,
                color: CkColors.neutral0.withValues(alpha: 0.55),
              ),
              const SizedBox(width: 4),
              Text(
                booking.timeRange,
                style: TextStyle(
                  color: CkColors.neutral0.withValues(alpha: 0.62),
                  fontSize: 7.8,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _MiniBookingPerson(
                  name: booking.clientName,
                  role: 'Cliente',
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _MiniBookingPerson(
                  name: booking.agentName,
                  role: 'Agente',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniBookingPerson extends StatelessWidget {
  final String name;
  final String role;

  const _MiniBookingPerson({required this.name, required this.role});

  @override
  Widget build(BuildContext context) {
    final initial = name.isEmpty ? '?' : name.substring(0, 1).toUpperCase();
    return Row(
      children: [
        CircleAvatar(
          radius: 8,
          backgroundColor: CkColors.primary500.withValues(alpha: 0.28),
          child: Text(
            initial,
            style: const TextStyle(
              color: CkColors.neutral0,
              fontSize: 7,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: CkColors.neutral0,
                  fontSize: 7.8,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                role,
                style: TextStyle(
                  color: CkColors.neutral0.withValues(alpha: 0.5),
                  fontSize: 7,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MiniResumenPanel extends StatelessWidget {
  const _MiniResumenPanel();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'Resumen',
              style: TextStyle(
                color: CkColors.neutral0,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            const Spacer(),
            const Icon(
              HugeIcons.strokeRoundedReceiptDollar,
              size: 10,
              color: CkColors.secondary500,
            ),
            const SizedBox(width: 4),
            const Text(
              'Reportes',
              style: TextStyle(
                color: CkColors.secondary500,
                fontSize: 8.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Row(
          children: [
            Expanded(
              child: _MiniResumenKpiCard(
                title: 'Último mes',
                value: '\$0',
                subtitle: 'Ingresos últ. mes',
                icon: HugeIcons.strokeRoundedMoney01,
                accent: CkColors.success500,
              ),
            ),
            SizedBox(width: 8),
            Expanded(
              child: _MiniResumenKpiCard(
                title: 'Agendadas',
                value: '0',
                subtitle: 'Próximas reservas',
                icon: HugeIcons.strokeRoundedCalendar01,
                // Indigo de la paleta del dashboard real (_v1).
                accent: CkColors.primary600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _miniSectionHeader('Próxima reserva', 'Ver todas'),
        const SizedBox(height: 5),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
          decoration: BoxDecoration(
            color: CkColors.neutral0.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: CkColors.white10),
          ),
          child: Row(
            children: [
              Icon(
                HugeIcons.strokeRoundedCalendar01,
                size: 10,
                color: CkColors.neutral0.withValues(alpha: 0.35),
              ),
              const SizedBox(width: 6),
              Text(
                'No tienes reservas próximas',
                style: TextStyle(
                  color: CkColors.neutral0.withValues(alpha: 0.42),
                  fontSize: 8.4,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _miniSectionHeader('Leads pendientes', 'Ver todos'),
        const SizedBox(height: 2),
        Text(
          'Clientes que esperan tu respuesta',
          style: TextStyle(
            color: CkColors.neutral0.withValues(alpha: 0.45),
            fontSize: 7.8,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        ..._miniResumenLeads.map(
          (lead) => Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: _MiniResumenLeadCard(lead: lead),
          ),
        ),
      ],
    );
  }

  Widget _miniSectionHeader(String title, String action) {
    return Row(
      children: [
        Text(
          title,
          style: const TextStyle(
            color: CkColors.neutral0,
            fontSize: 10,
            fontWeight: FontWeight.w800,
          ),
        ),
        const Spacer(),
        Text(
          action,
          style: const TextStyle(
            color: CkColors.secondary500,
            fontSize: 8,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _MiniResumenKpiCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color accent;

  const _MiniResumenKpiCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 76,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: 0.15),
            CkColors.neutral800.withValues(alpha: 0.65),
          ],
        ),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: CkColors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.20),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 9, color: accent),
              ),
              const Spacer(),
              Text(
                title,
                style: TextStyle(
                  color: accent.withValues(alpha: 0.95),
                  fontSize: 7.8,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const Spacer(),
          Text(
            value,
            style: const TextStyle(
              color: CkColors.neutral0,
              fontSize: 17,
              fontWeight: FontWeight.w800,
              height: 1,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: TextStyle(
              color: CkColors.neutral0.withValues(alpha: 0.58),
              fontSize: 7.6,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniResumenLeadCard extends StatelessWidget {
  final _MiniResumenLead lead;

  const _MiniResumenLeadCard({required this.lead});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: CkColors.neutral0.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: CkColors.white10),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 11,
            backgroundColor: CkColors.primary900,
            child: Text(
              lead.name.substring(0, 1),
              style: const TextStyle(
                color: CkColors.neutral0,
                fontSize: 8,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  lead.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: CkColors.neutral0,
                    fontSize: 8.8,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  lead.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: CkColors.neutral0.withValues(alpha: 0.55),
                    fontSize: 7.6,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (lead.budget.isNotEmpty)
                  Text(
                    lead.budget,
                    style: const TextStyle(
                      color: CkColors.success400,
                      fontSize: 7.6,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 5),
          Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: CkColors.warning500.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  lead.status,
                  style: const TextStyle(
                    color: CkColors.warning400,
                    fontSize: 7.3,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Icon(
                HugeIcons.strokeRoundedCall,
                size: 10,
                color: CkColors.neutral0.withValues(alpha: 0.45),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniFacturasPanel extends StatelessWidget {
  const _MiniFacturasPanel();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Facturas & Cotizaciones',
          style: TextStyle(
            color: CkColors.neutral0,
            fontSize: 12.8,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          'Gestiona tus facturas y cotizaciones.',
          style: TextStyle(
            color: CkColors.neutral0.withValues(alpha: 0.55),
            fontSize: 8.2,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 7),
        const Row(
          children: [
            _MiniFacturasCountChip(
              label: '29 Facturas',
              countColor: CkColors.info500,
              outlined: true,
            ),
            SizedBox(width: 6),
            _MiniFacturasCountChip(
              label: '29 Cotizaciones',
              countColor: CkColors.secondary500,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const Text(
              'Facturas',
              style: TextStyle(
                color: CkColors.neutral0,
                fontSize: 10.8,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(width: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: CkColors.info500,
                borderRadius: BorderRadius.circular(999),
              ),
              child: const Text(
                '29',
                style: TextStyle(
                  color: CkColors.neutral0,
                  fontSize: 7.2,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              decoration: BoxDecoration(
                color: CkColors.info500,
                borderRadius: BorderRadius.circular(999),
                boxShadow: [
                  BoxShadow(
                    color: CkColors.info500.withValues(alpha: 0.34),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: const Row(
                children: [
                  Icon(HugeIcons.strokeRoundedAdd01, size: 10, color: CkColors.neutral0),
                  SizedBox(width: 4),
                  Text(
                    'Agregar',
                    style: TextStyle(
                      color: CkColors.neutral0,
                      fontSize: 8,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          height: 34,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: CkColors.neutral0.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: CkColors.white12),
          ),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [CkColors.primary500, CkColors.primary700],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'Por Cobrar',
                    style: TextStyle(
                      color: CkColors.neutral0,
                      fontSize: 8.7,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  child: Text(
                    'Cobradas',
                    style: TextStyle(
                      color: CkColors.neutral0.withValues(alpha: 0.5),
                      fontSize: 8.7,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        ..._miniInvoices.map(
          (invoice) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _MiniInvoiceCard(invoice: invoice),
          ),
        ),
      ],
    );
  }
}

class _MiniFacturasCountChip extends StatelessWidget {
  final String label;
  final Color countColor;
  final bool outlined;

  const _MiniFacturasCountChip({
    required this.label,
    required this.countColor,
    this.outlined = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: outlined
            ? CkColors.neutral900.withValues(alpha: 0.55)
            : CkColors.primary900.withValues(alpha: 0.48),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: countColor.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: countColor,
          fontSize: 7.8,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _MiniInvoiceCard extends StatelessWidget {
  final _MiniInvoiceDemo invoice;

  const _MiniInvoiceCard({required this.invoice});

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: CkColors.neutral1000.withValues(alpha: 0.95),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: CkColors.white10,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Icon(
                      HugeIcons.strokeRoundedReceiptDollar,
                      size: 11,
                      color: CkColors.neutral0.withValues(alpha: 0.9),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      invoice.clientName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: CkColors.neutral0,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: CkColors.neutral0.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      invoice.status,
                      style: const TextStyle(
                        color: CkColors.neutral0,
                        fontSize: 7,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                invoice.code,
                style: TextStyle(
                  color: CkColors.neutral0.withValues(alpha: 0.72),
                  fontSize: 8,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                invoice.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: CkColors.neutral0,
                  fontSize: 8.7,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 7),
              Container(height: 1, color: CkColors.white10),
              const SizedBox(height: 7),
              Row(
                children: [
                  Icon(
                    HugeIcons.strokeRoundedCalendar01,
                    size: 9,
                    color: CkColors.neutral0.withValues(alpha: 0.55),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    invoice.date,
                    style: TextStyle(
                      color: CkColors.neutral0.withValues(alpha: 0.62),
                      fontSize: 8.2,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    invoice.amount,
                    style: const TextStyle(
                      color: CkColors.info500,
                      fontSize: 9.8,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (invoice.showQuickAdd)
          Positioned(
            right: -4,
            top: 10,
            child: Container(
              width: 46,
              height: 46,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [CkColors.primary500, CkColors.primary700],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: const Icon(HugeIcons.strokeRoundedAdd01, color: CkColors.neutral0, size: 21),
            ),
          ),
      ],
    );
  }
}

class _MiniFeedRow extends StatelessWidget {
  final _PhoneDemoFeedItem item;

  const _MiniFeedRow({required this.item});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
      decoration: BoxDecoration(
        color: CkColors.neutral0.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.07)),
      ),
      child: Row(
        children: [
          Container(
            width: 18,
            height: 18,
            decoration: const BoxDecoration(
              color: CkColors.primary500,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                item.title.substring(0, 1),
                style: const TextStyle(
                  color: CkColors.neutral0,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: CkColors.neutral0.withValues(alpha: 0.9),
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  item.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: CkColors.neutral0.withValues(alpha: 0.58),
                    fontSize: 8.6,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: CkColors.neutral0.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: CkColors.white12),
            ),
            child: Text(
              item.status,
              style: TextStyle(
                color: CkColors.neutral0.withValues(alpha: 0.85),
                fontSize: 7.8,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniGlobalTopBar extends StatelessWidget {
  const _MiniGlobalTopBar();

  @override
  Widget build(BuildContext context) {
    // Mirrors the production header (header_builder.dart) for business mode:
    //   logo  ·  +  ·  message (badge)  ·  notif (badge)  ·  burger
    // No standalone avatar — that lives in the bottom nav as the Profile tab,
    // matching what the user actually sees in the running app.
    return SizedBox(
      height: 34,
      child: Row(
        children: [
          // Brand logo. The phone screen is always dark so we use the white
          // logo, same as the live app on a dark surface.
          SizedBox(
            height: 18,
            child: Image.asset(
              'assets/images/conneck_logo_white.png',
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) => const Text(
                'C',
                style: TextStyle(
                  color: CkColors.neutral0,
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
          const Spacer(),
          // Quick actions (+) — only present in business mode in the real
          // header, and the demo runs in business mode.
          const _MiniTopHeaderIcon(icon: HugeIcons.strokeRoundedAdd01),
          const SizedBox(width: 4),
          // Messages with numeric badge (mimics unread count).
          const _MiniTopHeaderIcon(
            icon: HugeIcons.strokeRoundedMessage01,
            badge: '3',
          ),
          const SizedBox(width: 4),
          // Notifications with numeric badge.
          const _MiniTopHeaderIcon(
            icon: HugeIcons.strokeRoundedNotification01,
            badge: '15',
          ),
          const SizedBox(width: 4),
          // Hamburger / sub-app-bar toggle.
          const _MiniTopHeaderIcon(icon: HugeIcons.strokeRoundedMenu01),
        ],
      ),
    );
  }
}

class _MiniTopHeaderIcon extends StatelessWidget {
  final IconData icon;
  /// When non-null, renders a small blue numeric pill at the top-right
  /// corner — same style as the production header's unread badge.
  final String? badge;

  const _MiniTopHeaderIcon({required this.icon, this.badge});

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: CkColors.neutral0.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.11)),
          ),
          child: Icon(
            icon,
            size: 12.5,
            color: CkColors.neutral0.withValues(alpha: 0.86),
          ),
        ),
        if (badge != null)
          Positioned(
            right: -3,
            top: -3,
            child: Container(
              constraints: const BoxConstraints(minWidth: 12, minHeight: 12),
              padding: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: CkColors.info500,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: CkBnk.bnk1,
                  width: 0.8,
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                badge!,
                style: const TextStyle(
                  color: CkColors.neutral0,
                  fontSize: 7,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _MiniGlobalBottomNav extends StatelessWidget {
  const _MiniGlobalBottomNav();

  @override
  Widget build(BuildContext context) {
    // Production bottom nav (layout.dart business branch) is FIVE items:
    //   Comprar · Vender · Buscar · Oficina · Perfil
    // Mirroring it makes the demo recognizable as the real app instead of
    // a generic mockup with English labels.
    return Container(
      height: 46,
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
      decoration: BoxDecoration(
        color: CkColors.neutral1000.withValues(alpha: 0.55),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
        border: Border(
          top: BorderSide(
            color: CkColors.white10,
            width: .5,
          ),
        ),
      ),
      child: const Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _MiniNavItem(
            icon: HugeIcons.strokeRoundedShoppingBag01,
            label: 'Comprar',
            active: false,
          ),
          _MiniNavItem(
            icon: HugeIcons.strokeRoundedStore01,
            label: 'Vender',
            active: true,
          ),
          _MiniNavItem(
            icon: HugeIcons.strokeRoundedSearch01,
            label: 'Buscar',
            active: false,
          ),
          _MiniNavItem(
            icon: HugeIcons.strokeRoundedBriefcase01,
            label: 'Oficina',
            active: false,
          ),
          _MiniNavItem(
            icon: HugeIcons.strokeRoundedUser,
            label: 'Perfil',
            active: false,
          ),
        ],
      ),
    );
  }
}

class _MiniNavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;

  const _MiniNavItem({
    required this.icon,
    required this.label,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: active
                ? CkColors.neutral0.withValues(alpha: 0.18)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Icon(
            icon,
            size: 12,
            color: active ? CkColors.neutral0 : CkColors.neutral0.withValues(alpha: 0.62),
          ),
        ),
        const SizedBox(height: 1),
        Text(
          label,
          style: TextStyle(
            color: active ? CkColors.neutral0 : CkColors.neutral0.withValues(alpha: 0.58),
            fontSize: 7.5,
            fontWeight: active ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _PrimaryButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          // Invert per theme: white pill on dark, black pill on light. The
          // previous always-white button vanished against the new neutral
          // light-mode background.
          backgroundColor: isDark ? CkColors.neutral0 : CkColors.neutral1000,
          foregroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
          ),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
          ),
        ),
      ),
    );
  }
}


// ─────────────────────────────────────────────────────────────────────────────
// _BusinessHeroCard — card de mi negocio estilo "search result business tile":
// banner (profile image como fallback) + avatar circular + nombre + CTA azul
// "Abrir negocio". Tap → cambia a modo business y va a `/business`.
// ─────────────────────────────────────────────────────────────────────────────

class _BusinessHeroCard extends StatelessWidget {
  final BusinessDataMini business;
  final VoidCallback onTap;

  const _BusinessHeroCard({required this.business, required this.onTap});

  String? _resolveImageUrl() {
    final raw = business.profileImage;
    if (raw == null || raw.trim().isEmpty) return null;
    if (raw.startsWith('http')) return raw;
    final path = raw.contains('/') ? raw : '${business.id}/$raw';
    return Supabase.instance.client.storage
        .from('business')
        .getPublicUrl(path);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final imageUrl = _resolveImageUrl();
    final cardBg = isDark ? CkBnk.bnk2 : CkColors.neutral0;
    final borderColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.08)
        : CkColors.neutral1000.withValues(alpha: 0.06);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: borderColor),
          boxShadow: isDark
              ? null
              : [
                  BoxShadow(
                    color: CkColors.neutral1000.withValues(alpha: 0.04),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Banner area (header image) ────────────────────────────
              // Usa profileImage como fallback porque `BusinessDataMini`
              // no expone banner; misma estrategia que el search tile.
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (imageUrl != null)
                      CachedNetworkImage(
                        imageUrl: imageUrl,
                        fit: BoxFit.cover,
                        placeholder: (_, _) => _purpleGradient(),
                        errorWidget: (_, _, _) => _purpleGradient(),
                      )
                    else
                      _purpleGradient(),
                    // Velo oscuro para legibilidad del avatar
                    Container(
                      color: CkColors.neutral1000.withValues(alpha: 0.20),
                    ),
                    // Avatar circular centrado
                    Center(
                      child: Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: CkColors.neutral0.withValues(alpha: 0.22),
                          border: Border.all(
                            color: CkColors.neutral0.withValues(alpha: 0.40),
                            width: 2,
                          ),
                        ),
                        child: ClipOval(
                          child: imageUrl != null
                              ? CachedNetworkImage(
                                  imageUrl: imageUrl,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, _, _) =>
                                      _initialFallback(business.name),
                                )
                              : _initialFallback(business.name),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // ── Body: nombre + CTA ────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      business.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isDark
                            ? CkColors.neutral0
                            : CkColors.neutral1000,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 12),
                    // CTA "Abrir negocio" pill azul
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: CkColors.info500,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            HugeIcons.strokeRoundedStore01,
                            color: CkColors.neutral0,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Abrir negocio',
                            style: TextStyle(
                              color: CkColors.neutral0,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _purpleGradient() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [CkColors.primary500, CkColors.primary700],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
    );
  }

  Widget _initialFallback(String name) {
    final initial = name.trim().isEmpty
        ? '?'
        : name.trim().substring(0, 1).toUpperCase();
    return Container(
      color: CkColors.neutral0.withValues(alpha: 0.22),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          color: CkColors.neutral0,
          fontSize: 32,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
