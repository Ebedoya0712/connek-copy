import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:connek_frontend/core/constants/connek_icons.dart';


import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../../core/theme/locale_provider.dart';
import '../../../../../core/ui/ui.dart';
import '../../../services/business_analytics_service.dart';
import 'add_manual_transaction_dialog.dart';
import 'business_financial_chart.dart';
import 'business_wallet_widget.dart';
import '../../providers/business_provider.dart';
import '../../../services/accounting_service.dart';
import 'chart_of_accounts_sheet.dart';
import 'business_bank_reconciliation_sheet.dart';
import 'add_manual_journal_entry_dialog.dart';
import 'business_invoice_sheet.dart';
import 'business_journal_view.dart';
import 'business_ledger_view.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';


// Filter Provider
final accountingPeriodProvider = StateProvider<String>((ref) => 'Ano');
final accountingTabProvider = StateProvider<int>((ref) => 0);

// Stats Future Provider
final businessFinancialStatsProvider =
    FutureProvider.family<FinancialStats, String>((
  ref,
  period,
) async {
  final businessAsync = ref.watch(businessProvider);
  final businessProfile = businessAsync.value?.businessProfile;
  final businessId =
      businessProfile != null ? businessProfile['id'] as int? : null;

  if (businessId == null) {
    return FinancialStats(
      incomeSpots: [],
      expenseSpots: [],
      stats: StatsSummary(
        totalIncome: 0,
        totalExpense: 0,
        profit: 0,
        margin: 0,
      ),
      labels: [],
      incomeByCategory: {},
    );
  }

  final service = ref.read(businessAnalyticsServiceProvider);
  return service.getFinancialStats(businessId, period);
});

class BusinessAccountingWidget extends ConsumerStatefulWidget {
  const BusinessAccountingWidget({super.key});

  @override
  ConsumerState<BusinessAccountingWidget> createState() =>
      _BusinessAccountingWidgetState();
}

class _BusinessAccountingWidgetState
    extends ConsumerState<BusinessAccountingWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _entranceController;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1200));
    _entranceController.forward();
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Lift the FAB above AppLayout's bottom navbar so the "Nueva Cifra"
    // button isn't half-hidden behind the Comprar/Vender/Buscar/... pill,
    // but leave a clear ~16px gap so the FAB and the nav pill don't visually
    // collide.
    final navHeight = AppLayoutMetrics.bottomNavOf(context);
    final fabBottomPad = navHeight > 0 ? navHeight + 16 : 16.0;
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: Padding(
        padding: EdgeInsets.only(bottom: fabBottomPad),
        child: _QuickActionFAB(
          businessId: ref.watch(businessProvider).value?.businessProfile?['id'] as int?,
        ),
      ),
      body: Stack(
        children: [
          // Ambient Ambient Glows (Ultra Premium)
          if (isDark) ...[
            _AmbientGlow(
              color: CkColors.success500.withValues(alpha: 0.1),
              top: -120,
              left: -120,
              size: 350,
            ),
            _AmbientGlow(
              color: CkColors.info500.withValues(alpha: 0.1),
              top: 300,
              right: -150,
              size: 450,
            ),
          ],
          
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                // 1. FIXED HEADER
                Padding(
                  // Top = 200 (was 150) so "Financial HQ" clears the floating
                  // pill menu (Resumen / Clientes / Agenda) above it.
                  // Bottom = 28 (was 10) so the tabs aren't glued to the
                  // "Control contable avanzado" subtitle.
                  padding: const EdgeInsets.only(top: 200, left: 20, right: 20, bottom: 28),
                  child: _HeaderSection(entranceAnimation: _entranceController),
                ),

                // 2. NAV TABS (The Engine Selector)
                _TabSelector(entranceAnimation: _entranceController),
                
                // 3. SCROLLABLE CONTENT
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: BusinessAccountingContent(
                      entranceAnimation: _entranceController,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class BusinessAccountingContent extends ConsumerWidget {
  const BusinessAccountingContent({
    super.key,
    this.entranceAnimation,
  });

  final Animation<double>? entranceAnimation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeTab = ref.watch(accountingTabProvider);
    final selectedPeriod = ref.watch(accountingPeriodProvider);
    final statsAsyncValue = ref.watch(businessFinancialStatsProvider(selectedPeriod));
    
    final businessAsync = ref.watch(businessProvider);
    final businessId = businessAsync.value?.businessProfile?['id'] as int?;

    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};

    if (businessId == null) return const Center(child: CircularProgressIndicator());

    return statsAsyncValue.when(
      data: (stats) {
        switch (activeTab) {
          case 0:
            return _DashboardView(stats: stats, period: selectedPeriod, animation: entranceAnimation ?? kAlwaysCompleteAnimation, t: t);
          case 1:
            return _BalanceSheetView(
              businessId: businessId,
              stats: stats,
              animation: entranceAnimation ?? kAlwaysCompleteAnimation,
              t: t
            );
          case 2:
            return _AccountingCoreView(
              businessId: businessId,
              stats: stats,
              animation: entranceAnimation ?? kAlwaysCompleteAnimation,
              t: t
            );
          case 3:
            return _GrowthView(stats: stats, animation: entranceAnimation ?? kAlwaysCompleteAnimation, t: t);
          default:
            return const SizedBox();
        }
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error: $err')),
    );

  }
}

// ------------------------------------------------------------------------
// VIEWS (TABS)
// ------------------------------------------------------------------------

class _DashboardView extends StatelessWidget {
  final FinancialStats stats;
  final String period;
  final Animation<double> animation;
  final Map<String, dynamic> t;

  const _DashboardView({required this.stats, required this.period, required this.animation, required this.t});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FadeInSlide(
          animation: animation,
          delay: 0.1,
          child: _HeroProfitCard(stats: stats, t: t),
        ),
        const SizedBox(height: 16),
        _FadeInSlide(
          animation: animation,
          delay: 0.2,
          child: Row(
            children: [
              Expanded(
                child: _QuickStatCard(
                  title: t['business_stats_total_income'] ?? 'Ingresos',
                  value: stats.stats.totalIncome,
                  icon: HugeIcons.strokeRoundedAddCircle,
                  color: CkColors.info500,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _QuickStatCard(
                  title: t['business_stats_expenses'] ?? 'Gastos',
                  value: stats.stats.totalExpense,
                  icon: HugeIcons.strokeRoundedRemoveCircle,
                  color: CkColors.error400,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 32),
        _FadeInSlide(
          animation: animation,
          delay: 0.3,
          child: DsSectionHeader(text:t['business_chart_title'] ?? 'Flujo de Caja'),
        ),
        const SizedBox(height: 16),
        _FadeInSlide(
          animation: animation,
          delay: 0.4,
          child: _GlassCard(
            height: 280,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: BusinessFinancialChart(
                period: period,
                incomeSpots: stats.incomeSpots,
                expenseSpots: stats.expenseSpots,
                labels: stats.labels,
              ),
            ),
          ),
        ),
        const SizedBox(height: 32),
        _FadeInSlide(
          animation: animation,
          delay: 0.5,
          child: const BusinessWalletWidget(),
        ),
        const SizedBox(height: 100),
      ],
    );
  }
}

class _BalanceSheetView extends ConsumerWidget {
  final int businessId;
  final FinancialStats stats;
  final Animation<double> animation;
  final Map<String, dynamic> t;

  const _BalanceSheetView({required this.businessId, required this.stats, required this.animation, required this.t});

  @override
   Widget build(BuildContext context, WidgetRef ref) {
    final balanceSheetAsync = ref.watch(balanceSheetProvider(businessId));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FadeInSlide(
          animation: animation,
          delay: 0.1,
          child: DsSectionHeader(text:'Situación Financiera (Balance General)'),
        ),
        const SizedBox(height: 4),
        _FadeInSlide(
          animation: animation,
          delay: 0.2,
          child: Text('Activos = Pasivos + Patrimonio', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500)),
        ),
        const SizedBox(height: 24),
        
        balanceSheetAsync.when(
          data: (balances) => Column(
            children: [
              _BalanceGroupCard(
                title: 'Activos (Lo que tienes)',
                total: balances['total_assets'] ?? stats.stats.totalIncome * 1.5,
                icon: HugeIcons.strokeRoundedBank,
                color: CkColors.success500,
                items: [
                  _BalanceItem(label: 'Caja y Bancos', value: balances['cash'] ?? stats.stats.walletInjections),
                  _BalanceItem(label: 'Cuentas por Cobrar', value: balances['receivables'] ?? stats.stats.potentialRevenue),
                  _BalanceItem(label: 'Inventarios', value: balances['inventory'] ?? stats.stats.totalIncome * 0.2),
                ],
              ),
              const SizedBox(height: 16),
              _BalanceGroupCard(
                title: 'Pasivos (Lo que debes)',
                total: balances['total_liabilities'] ?? stats.stats.totalExpense * 1.2,
                icon: HugeIcons.strokeRoundedCreditCard,
                color: CkColors.error400,
                items: [
                  _BalanceItem(label: 'Cuentas por Pagar', value: balances['payables'] ?? stats.stats.totalExpense * 0.4),
                  _BalanceItem(label: 'Impuestos', value: balances['taxes'] ?? stats.stats.taxEstimation),
                ],
              ),
              const SizedBox(height: 16),
              _BalanceGroupCard(
                title: 'Patrimonio',
                total: balances['equity'] ?? (stats.stats.profit * 2),
                icon: HugeIcons.strokeRoundedStar,
                color: CkColors.info500,
                items: [
                  _BalanceItem(label: 'Capital Social', value: balances['capital'] ?? stats.stats.totalIncome * 0.5),
                  _BalanceItem(label: 'Utilidad del Periodo', value: stats.stats.profit),
                ],
              ),
            ],
          ),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(child: Text('Error: $err')),
        ),
        const SizedBox(height: 100),
      ],
    );
  }
}


class _AccountingCoreView extends ConsumerWidget {
  final int businessId;
  final FinancialStats stats;
  final Animation<double> animation;
  final Map<String, dynamic> t;

  const _AccountingCoreView({required this.businessId, required this.stats, required this.animation, required this.t});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FadeInSlide(
          animation: animation,
          delay: 0.1,
          child: DsSectionHeader(text:'Núcleo Contable Robusto'),
        ),
        const SizedBox(height: 16),
        
        _FadeInSlide(
          animation: animation,
          delay: 0.2,
          child: _ActionListTile(
            title: 'Plan de Cuentas Flexible',
            subtitle: 'Jerarquía de activos, pasivos y gastos',
            icon: HugeIcons.strokeRoundedWorkflowCircle01,
            onTap: () {
              showChartOfAccounts(context, businessId);
            },

          ),
        ),
        _FadeInSlide(
          animation: animation,
          delay: 0.3,
          child: _ActionListTile(
            title: 'Asientos Contables',
            subtitle: 'Registrar pólizas y ver asientos automáticos',
            icon: HugeIcons.strokeRoundedSparkles,
            onTap: () {
               showDialog(
                 context: context,
                 builder: (context) => const AddManualJournalEntryDialog(),
               );
            },
          ),
        ),
        _FadeInSlide(
          animation: animation,
          delay: 0.4,
          child: _ActionListTile(
            title: 'Libro Mayor y Diario',
            subtitle: 'Generación de reportes obligatorios',
            icon: HugeIcons.strokeRoundedBook01,
            onTap: () {
              _showJournalLedgerChoice(context, businessId);
            },
          ),
        ),
        _FadeInSlide(
          animation: animation,
          delay: 0.5,
          child: _ActionListTile(
            title: 'Conciliación Bancaria',
            subtitle: 'Cruzar extractos con registros internos',
            icon: HugeIcons.strokeRoundedRefresh,
            onTap: () {
              showBankReconciliation(context, businessId);
            },
          ),
        ),
        _FadeInSlide(
          animation: animation,
          delay: 0.6,
          child: _ActionListTile(
            title: 'Cierre Mensual Programado',
            subtitle: 'Bloqueo de periodos fiscales',
            icon: HugeIcons.strokeRoundedLock,
            color: CkColors.warning500,
            onTap: () {
              _showClosingDialog(context);
            },
          ),
        ),
        const SizedBox(height: 100),
      ],
    );
  }

  void _showJournalLedgerChoice(BuildContext context, int businessId) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Reportes Contables', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            ListTile(
              leading: const Icon(HugeIcons.strokeRoundedBook01, color: CkColors.info500),
              title: const Text('Libro Diario'),
              subtitle: const Text('Registro cronológico de todos los asientos'),
              onTap: () {
                Navigator.pop(context);
                showJournalView(context, businessId);
              },
            ),
            ListTile(
              leading: const Icon(HugeIcons.strokeRoundedWorkflowCircle01, color: CkColors.success500),
              title: const Text('Libro Mayor'),
              subtitle: const Text('Movimientos agrupados por cuenta contable'),
              onTap: () {
                Navigator.pop(context);
                showLedgerView(context, businessId);
              },
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  void _showClosingDialog(BuildContext context) {
    final messenger = ScaffoldMessenger.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showGeneralDialog(
      context: context,
      useRootNavigator: true,
      barrierDismissible: true,
      barrierLabel: 'Cierre Mensual',
      barrierColor: CkColors.neutral1000.withValues(alpha: 0.7),
      transitionDuration: const Duration(milliseconds: 220),
      // Plain easeOut — no overshoot — so the dialog never overflows above
      // the viewport during the in-animation.
      transitionBuilder: (ctx, anim, secAnim, child) => FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween(begin: 0.96, end: 1.0).animate(
            CurvedAnimation(parent: anim, curve: Curves.easeOut),
          ),
          child: child,
        ),
      ),
      pageBuilder: (dialogCtx, anim, secAnim) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Material(
              color: Colors.transparent,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 420),
                decoration: BoxDecoration(
                  color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: CkColors.neutral1000.withValues(alpha: 0.4),
                      blurRadius: 30,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: CkColors.warning500.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            HugeIcons.strokeRoundedLock,
                            color: CkColors.warning500,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            'Cierre Mensual',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: isDark ? CkColors.neutral0 : CkColors.black87,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '¿Desea realizar el cierre contable del periodo actual? Esto bloqueará las modificaciones de asientos pasados.',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 14,
                        height: 1.45,
                        color: isDark ? CkColors.white70 : CkColors.black87,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.of(dialogCtx).pop(),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              side: BorderSide(
                                color: isDark ? CkColors.white24 : CkColors.black26,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: Text(
                              'Cancelar',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontWeight: FontWeight.w600,
                                color: isDark ? CkColors.neutral0 : CkColors.black87,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: CkColors.success500,
                              foregroundColor: CkColors.neutral0,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () {
                              Navigator.of(dialogCtx).pop();
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text('Simulación: Periodo cerrado con éxito'),
                                ),
                              );
                            },
                            child: Text(
                              'Confirmar',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}


class _GrowthView extends ConsumerWidget {
  final FinancialStats stats;
  final Animation<double> animation;
  final Map<String, dynamic> t;

  const _GrowthView({required this.stats, required this.animation, required this.t});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FadeInSlide(
          animation: animation,
          delay: 0.1,
          child: DsSectionHeader(text:'Ventas y Diversificación'),
        ),
        const SizedBox(height: 16),
        
        _FadeInSlide(
          animation: animation,
          delay: 0.2,
          child: _GridMenu(
            items: [
              _MenuItem(title: 'Nómina', icon: HugeIcons.strokeRoundedUserGroup, color: Colors.blueAccent),
              _MenuItem(title: 'Inventario', icon: HugeIcons.strokeRoundedPackage, color: Colors.orangeAccent),
              _MenuItem(title: 'POS Móvil', icon: HugeIcons.strokeRoundedCreditCard, color: Colors.purpleAccent),
              _MenuItem(title: 'Suscripciones', icon: HugeIcons.strokeRoundedRefresh, color: Colors.tealAccent),
              _MenuItem(title: 'Links Pago', icon: HugeIcons.strokeRoundedSent, color: Colors.greenAccent),
              _MenuItem(title: 'ROI Proyectos', icon: HugeIcons.strokeRoundedChartHistogram, color: Colors.deepOrangeAccent),
            ],
          ),
        ),
        const SizedBox(height: 32),
        
        _FadeInSlide(
          animation: animation,
          delay: 0.3,
          child: DsSectionHeader(text:'Estrategia ROI'),
        ),
        const SizedBox(height: 16),
        _FadeInSlide(
          animation: animation,
          delay: 0.4,
          child: _GlassCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Consumer(
                builder: (context, ref, _) {
                  final businessId = ref.watch(businessProvider).value?.businessProfile?['id'] as int?;
                  if (businessId == null) return const SizedBox();
                  final roiData = ref.watch(roiReportProvider(businessId));

                  return roiData.when(
                    data: (report) => Column(
                      children: report.entries.map((e) {
                        final isLast = e.key == report.keys.last;
                        return Column(
                          children: [
                            _ROIItem(label: e.key, value: e.value),
                            if (!isLast) const Divider(height: 24, color: CkColors.white10),
                          ],
                        );
                      }).toList(),
                    ),
                    loading: () => const Center(child: CircularProgressIndicator()),
                    error: (_, __) => const Text('Error cargando ROI'),
                  );
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 100),
      ],
    );
  }
}

// ------------------------------------------------------------------------
// UI COMPONENTS
// ------------------------------------------------------------------------

class _HeaderSection extends ConsumerWidget {
  final Animation<double> entranceAnimation;
  const _HeaderSection({required this.entranceAnimation});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedPeriod = ref.watch(accountingPeriodProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};

    return _FadeInSlide(
      animation: entranceAnimation,
      delay: 0.0,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Financial HQ',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1,
                  color: isDark ? CkColors.neutral0 : CkColors.black87,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Control contable avanzado',
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500),
              ),
            ],
          ),
          
          // Small Period Bubble
          PopupMenuButton<String>(
            onSelected: (val) => ref.read(accountingPeriodProvider.notifier).state = val,
            offset: const Offset(0, 40),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: isDark ? CkColors.neutral0.withValues(alpha: 0.05) : CkColors.neutral0,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.05)),
              ),
              child: Row(
                children: [
                  Text(
                    const {
                      'Dia': 'Diario',
                      'Sem': 'Semanal',
                      'Men': 'Mensual',
                      'Ano': 'Anual',
                    }[selectedPeriod] ??
                        selectedPeriod,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 8),
                  const Icon(HugeIcons.strokeRoundedArrowDown01, size: 16),
                ],
              ),
            ),
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'Dia', child: Text('Diario')),
              const PopupMenuItem(value: 'Sem', child: Text('Semanal')),
              const PopupMenuItem(value: 'Men', child: Text('Mensual')),
              const PopupMenuItem(value: 'Ano', child: Text('Anual')),
            ],
          ),
        ],
      ),
    );
  }
}

class _TabSelector extends ConsumerWidget {
  final Animation<double> entranceAnimation;
  const _TabSelector({required this.entranceAnimation});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(accountingTabProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final List<String> tabs = ['Dashboard', 'Balance', 'Núcleo', 'Más'];

    return _FadeInSlide(
      animation: entranceAnimation,
      delay: 0.1,
      child: Container(
        height: 60,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: List.generate(tabs.length, (index) {
            final isSelected = current == index;
            return GestureDetector(
              onTap: () => ref.read(accountingTabProvider.notifier).state = index,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: isSelected ? Theme.of(context).primaryColor : Colors.transparent,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Text(
                  tabs[index],
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? CkColors.neutral0 : (isDark ? CkColors.neutral400 : CkColors.neutral600),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

class _HeroProfitCard extends StatelessWidget {
  final FinancialStats stats;
  final Map<String, dynamic> t;

  const _HeroProfitCard({required this.stats, required this.t});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return _GlassCard(
      glowColor: CkColors.success500,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  t['business_stats_net_profit'] ?? 'Utilidad Neta',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, fontWeight: FontWeight.w500, color: CkColors.neutral500),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: CkColors.success500.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${stats.stats.margin.toStringAsFixed(1)}% Margen',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.success500, fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _AnimatedNumber(
              value: stats.stats.profit,
              prefix: '\$',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 48,
                fontWeight: FontWeight.w900,
                letterSpacing: -2,
                color: isDark ? CkColors.neutral0 : CkColors.black87,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                _MiniTrend(label: 'Ingresos', value: stats.stats.incomeGrowth, isPositive: true),
                const SizedBox(width: 20),
                _MiniTrend(label: 'Gastos', value: stats.stats.expenseGrowth, isPositive: false),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickStatCard extends StatelessWidget {
  final String title;
  final double value;
  final IconData icon;
  final Color color;

  const _QuickStatCard({required this.title, required this.value, required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return _GlassCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 12),
            Text(title, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500)),
            const SizedBox(height: 4),
            _AnimatedNumber(
              value: value,
              prefix: '\$',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 22, fontWeight: FontWeight.w800, color: isDark ? CkColors.neutral0 : CkColors.black87),
            ),
          ],
        ),
      ),
    );
  }
}

class _BalanceItem extends StatelessWidget {
  final String label;
  final double value;
  const _BalanceItem({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: CkColors.neutral400)),
          Text('\$${value.toStringAsFixed(0)}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, fontWeight: FontWeight.bold, color: isDark ? CkColors.neutral0 : CkColors.black87)),
        ],
      ),
    );
  }
}

class _BalanceGroupCard extends StatelessWidget {
  final String title;
  final double total;
  final IconData icon;
  final Color color;
  final List<Widget> items;

  const _BalanceGroupCard({required this.title, required this.total, required this.icon, required this.color, required this.items});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return _GlassCard(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.1), shape: BoxShape.circle),
                  child: Icon(icon, color: color, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 2),
                      Text('Total acumulado', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: CkColors.neutral500)),
                    ],
                  ),
                ),
                _AnimatedNumber(
                  value: total,
                  prefix: '\$',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 18, fontWeight: FontWeight.w900, color: color),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(height: 1, color: CkColors.white10),
            const SizedBox(height: 8),
            ...items,
          ],
        ),
      ),
    );
  }
}

class _ActionListTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;
  final Color? color;

  const _ActionListTile({required this.title, required this.subtitle, required this.icon, required this.onTap, this.color});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: _GlassCard(
        child: ListTile(
          onTap: onTap,
          leading: Icon(icon, color: color ?? Theme.of(context).primaryColor),
          title: Text(title, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, fontWeight: FontWeight.bold)),
          subtitle: Text(subtitle, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500)),
          trailing: const Icon(HugeIcons.strokeRoundedArrowRight01, size: 14, color: CkColors.neutral500),
        ),
      ),
    );
  }
}

class _GridMenu extends StatelessWidget {
  final List<_MenuItem> items;
  const _GridMenu({required this.items});

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3, 
        crossAxisSpacing: 12, 
        mainAxisSpacing: 12,
        childAspectRatio: 0.9,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return _GlassCard(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: item.color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
                child: Icon(item.icon, color: item.color, size: 24),
              ),
              const SizedBox(height: 10),
              Text(item.title, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w600), textAlign: TextAlign.center),
            ],
          ),
        );
      },
    );
  }
}

class _MenuItem {
  final String title;
  final IconData icon;
  final Color color;
  _MenuItem({required this.title, required this.icon, required this.color});
}

class _ROIItem extends StatelessWidget {
  final String label;
  final double value;
  const _ROIItem({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isPositive = value >= 0;
    final color = isPositive ? CkColors.success500 : CkColors.error400;
    
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, fontWeight: FontWeight.bold)),
                Text(
                  isPositive ? 'Rendimiento positivo' : 'Revisión requerida', 
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: CkColors.neutral500),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1), 
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '\$${value.abs().toStringAsFixed(0)} ${isPositive ? "Ganado" : "Perdido"}', 
              style: TextStyle(fontFamily: 'GoogleSansFlex', color: color, fontWeight: FontWeight.w900, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniTrend extends StatelessWidget {
  final String label;
  final double value;
  final bool isPositive;
  const _MiniTrend({required this.label, required this.value, required this.isPositive});

  @override
  Widget build(BuildContext context) {
    final color = isPositive ? CkColors.success500 : CkColors.error400;
    return Row(
      children: [
        Icon(isPositive ? HugeIcons.strokeRoundedArrowUp01 : HugeIcons.strokeRoundedArrowDown01, color: color, size: 14),
        const SizedBox(width: 4),
        Text(
          '${value >= 0 ? "+" : ""}${value.toStringAsFixed(1)}%',
          style: TextStyle(fontFamily: 'GoogleSansFlex', color: color, fontWeight: FontWeight.w700, fontSize: 13),
        ),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500, fontSize: 12)),
      ],
    );
  }
}

// ------------------------------------------------------------------------
// BASE UI ELEMENTS
// ------------------------------------------------------------------------

class _AmbientGlow extends StatelessWidget {
  final Color color;
  final double? top, left, right, bottom, size;
  const _AmbientGlow({required this.color, this.top, this.left, this.right, this.bottom, this.size});

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: top, left: left, right: right, bottom: bottom,
      child: Container(
        width: size, height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        child: BackdropFilter(filter: ImageFilter.blur(sigmaX: 100, sigmaY: 100), child: Container(color: Colors.transparent)),
      ),
    );
  }
}

class _GlassCard extends StatelessWidget {
  final Widget child;
  final double? height;
  final Color? glowColor;
  const _GlassCard({required this.child, this.height, this.glowColor});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          height: height,
          decoration: BoxDecoration(
            color: isDark ? CkColors.neutral0.withValues(alpha: 0.03) : CkColors.neutral0.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: isDark ? CkColors.neutral0.withValues(alpha: 0.05) : CkColors.neutral0.withValues(alpha: 0.4)),
            boxShadow: [if (glowColor != null) BoxShadow(color: glowColor!.withValues(alpha: 0.1), blurRadius: 20, offset: const Offset(0, 4))],
          ),
          child: child,
        ),
      ),
    );
  }
}

class _FadeInSlide extends StatelessWidget {
  final Widget child;
  final Animation<double> animation;
  final double delay;

  const _FadeInSlide({required this.child, required this.animation, required this.delay});

  @override
  Widget build(BuildContext context) {
    final start = (delay * 0.1).clamp(0.0, 1.0);
    final curve = CurvedAnimation(parent: animation, curve: Interval(start, (start + 0.4).clamp(0.0, 1.0), curve: Curves.easeOutCubic));

    return AnimatedBuilder(
      animation: curve,
      builder: (context, child) => Transform.translate(offset: Offset(0, 30 * (1 - curve.value)), child: Opacity(opacity: curve.value, child: child)),
      child: child,
    );
  }
}

class _AnimatedNumber extends StatelessWidget {
  final double value;
  final TextStyle style;
  final String prefix;
  const _AnimatedNumber({required this.value, required this.style, this.prefix = ''});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value),
      duration: const Duration(milliseconds: 1500),
      curve: Curves.easeOutCirc,
      builder: (context, val, _) => Text('$prefix${val.toStringAsFixed(0)}', style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }
}
class _QuickActionFAB extends StatelessWidget {
  final int? businessId;
  const _QuickActionFAB({this.businessId});

  @override
  Widget build(BuildContext context) {
    if (businessId == null) return const SizedBox();
    return FloatingActionButton.extended(
      onPressed: () => _showQuickActions(context),
      label: const Text('Nueva Cifra', style: TextStyle(fontWeight: FontWeight.bold, color: CkColors.neutral0)),
      icon: Icon(HugeIcons.strokeRoundedAdd01, color: CkColors.neutral0),
      backgroundColor: CkColors.success500,
      elevation: 4,
    );
  }

  void _showQuickActions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Agregar Nueva Cifra', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            ListTile(
              leading: Icon(HugeIcons.strokeRoundedReceiptDollar, color: CkColors.info500),
              title: const Text('Nueva Factura o Gasto'),
              subtitle: const Text('Generar documento fiscal y asiento automático'),
              onTap: () {
                Navigator.pop(context);
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  builder: (context) => const BusinessInvoiceSheet(),
                );
              },
            ),
            ListTile(
              leading: Icon(HugeIcons.strokeRoundedEdit01, color: CkColors.warning500),
              title: const Text('Asiento Contable Manual'),
              subtitle: const Text('Registrar póliza de diario directamente'),
              onTap: () {
                Navigator.pop(context);
                showDialog(
                  context: context,
                  builder: (context) => const AddManualJournalEntryDialog(),
                );
              },
            ),
            ListTile(
              leading: const Icon(HugeIcons.strokeRoundedWallet01, color: CkColors.success500),
              title: const Text('Movimiento de Caja'),
              subtitle: const Text('Registrar flujo de efectivo rápido'),
              onTap: () {
                Navigator.pop(context);
                showDialog(
                  context: context,
                  builder: (context) => const AddManualTransactionDialog(),
                );
              },
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
