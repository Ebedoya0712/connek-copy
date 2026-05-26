import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/ui/componentes/widgets/app_dialog.dart';
import '../../../../features/payments/widgets/payment_dialog.dart';
import 'package:connek_frontend/features/buy/providers/wallet_provider.dart';
import '../../providers/greg_provider.dart';
import '../../providers/office_assets_provider.dart';
import '../../../../core/models/greg_model.dart';
import '../../../../core/theme/locale_provider.dart';
import 'greg_components.dart';
import 'greg_integrations_tab.dart';
import 'greg_interactive_ui_tab.dart';
import 'greg_notifications_tab.dart';
import 'greg_subscription_tab.dart';
import 'greg_training_tab.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─── Brand palette ────────────────────────────────────────────────────────────
const kGregCyan = CkColors.info500;
const kGregBlue = CkColors.info500;
const kGregDeep = CkColors.info700;
const kGregGradient = LinearGradient(
  colors: [kGregDeep, kGregBlue, kGregCyan],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);
const kGregBg = CkColors.neutral900;

// ─────────────────────────────────────────────────────────────────────────────
// GregSaveBar — reusable gradient save button bar
// ─────────────────────────────────────────────────────────────────────────────

class GregSaveBar extends StatelessWidget {
  final bool isSaving;
  final VoidCallback? onSave;
  final String label;
  final String savingLabel;
  final IconData icon;

  const GregSaveBar({
    super.key,
    required this.isSaving,
    required this.onSave,
    this.label = 'Guardar cambios',
    this.savingLabel = 'Guardando...',
    this.icon = HugeIcons.strokeRoundedFloppyDisk,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          color: kGregBg,
          border: Border(
            top: BorderSide(color: CkColors.neutral0.withValues(alpha: 0.08)),
          ),
        ),
        child: GestureDetector(
          onTap: isSaving ? null : onSave,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 52,
            decoration: BoxDecoration(
              gradient: isSaving ? null : kGregGradient,
              color: isSaving ? CkColors.white12 : null,
              borderRadius: BorderRadius.circular(16),
              boxShadow: isSaving
                  ? null
                  : [
                      BoxShadow(
                        color: kGregCyan.withValues(alpha: 0.35),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
            ),
            child: Center(
              child: isSaving
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: CkColors.white60,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          savingLabel,
                          style: const TextStyle(
                            color: CkColors.white60,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(icon, color: CkColors.neutral0, size: 18),
                        const SizedBox(width: 8),
                        Text(
                          label,
                          style: const TextStyle(
                            color: CkColors.neutral0,
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// GregPageHeader — SliverAppBar with avatar (play overlay) + name
// ─────────────────────────────────────────────────────────────────────────────

class GregPageHeader extends StatelessWidget {
  final String name;
  final String avatarAsset;
  final String videoAsset;
  final bool isSaving;
  final VoidCallback? onSave;
  final List<Widget> extraActions;

  const GregPageHeader({
    super.key,
    required this.name,
    required this.avatarAsset,
    this.videoAsset = 'assets/videos/greg-bot.mp4',
    this.isSaving = false,
    this.onSave,
    this.extraActions = const [],
  });

  @override
  Widget build(BuildContext context) {
    return SliverAppBar(
      expandedHeight: 160,
      pinned: true,
      backgroundColor: kGregBg,
      leading: IconButton(
        icon: const Icon(
          HugeIcons.strokeRoundedArrowLeft01,
          color: CkColors.neutral0,
        ),
        onPressed: () => Navigator.of(context).pop(),
      ),
      actions: [
        if (onSave != null)
          Container(
            margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: kGregCyan,
                foregroundColor: CkColors.neutral0,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                minimumSize: const Size(0, 36),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              onPressed: isSaving ? null : onSave,
              icon: isSaving
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: CkColors.neutral0,
                      ),
                    )
                  : const Icon(HugeIcons.strokeRoundedFloppyDisk, size: 16),
              label: const Text(
                'Guardar',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ...extraActions,
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [CkColors.neutral900, CkColors.neutral900, CkColors.neutral800],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 56, 20, 0),
              child: Row(
                children: [
                  // Avatar with play button overlay
                  GestureDetector(
                    onTap: () =>
                        showGregVideoDialog(context, assetPath: videoAsset),
                    child: SizedBox(
                      width: 72,
                      height: 72,
                      child: Stack(
                        children: [
                          Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: kGregGradient,
                              boxShadow: [
                                BoxShadow(
                                  color: kGregCyan.withValues(alpha: 0.4),
                                  blurRadius: 20,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                            child: Container(
                              margin: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                image: DecorationImage(
                                  image: AssetImage(avatarAsset),
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                          ),
                          // Play button overlay
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: kGregGradient,
                                border: Border.all(color: kGregBg, width: 2),
                                boxShadow: [
                                  BoxShadow(
                                    color: kGregCyan.withValues(alpha: 0.5),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                              child: const Icon(
                                HugeIcons.strokeRoundedPlay,
                                size: 10,
                                color: CkColors.neutral0,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  // Name only — Inter font
                  ShaderMask(
                    shaderCallback: (b) => kGregGradient.createShader(b),
                    child: Text(
                      name,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.neutral0,
                        fontWeight: FontWeight.w800,
                        fontSize: 32,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// GregPageLayout — reusable dark scaffold with NestedScrollView + tabs
// ─────────────────────────────────────────────────────────────────────────────

class GregPageLayout extends StatelessWidget {
  final Widget header;
  final List<String> tabLabels;
  final List<Widget> tabViews;
  final TabController tabController;
  final Widget? bottomNavigationBar;

  const GregPageLayout({
    super.key,
    required this.header,
    required this.tabLabels,
    required this.tabViews,
    required this.tabController,
    this.bottomNavigationBar,
  });

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(
        tabBarTheme: TabBarThemeData(
          labelColor: kGregCyan,
          unselectedLabelColor: CkColors.white60,
          indicatorColor: kGregCyan,
          indicatorSize: TabBarIndicatorSize.tab,
          dividerColor: CkColors.white12,
        ),
        sliderTheme: SliderThemeData(
          activeTrackColor: kGregCyan,
          thumbColor: kGregCyan,
          overlayColor: kGregCyan.withValues(alpha: 0.15),
          inactiveTrackColor: CkColors.white24,
        ),
        switchTheme: SwitchThemeData(
          thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? kGregCyan : CkColors.neutral500,
          ),
          trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? kGregCyan.withValues(alpha: 0.4)
                : CkColors.neutral500.withValues(alpha: 0.3),
          ),
        ),
      ),
      child: Scaffold(
        backgroundColor: kGregBg,
        body: NestedScrollView(
          headerSliverBuilder: (_, __) => [header],
          body: Column(
            children: [
              Container(
                color: kGregBg,
                child: TabBar(
                  controller: tabController,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  padding: const EdgeInsets.only(left: 8),
                  tabs: tabLabels.map((l) => Tab(text: l)).toList(),
                ),
              ),
              Expanded(
                child: TabBarView(
                  controller: tabController,
                  children: tabViews,
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: bottomNavigationBar,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// OfficeSettingsGregPage — main settings page
// ─────────────────────────────────────────────────────────────────────────────

class OfficeSettingsGregPage extends ConsumerStatefulWidget {
  final GregModel greg;

  const OfficeSettingsGregPage({super.key, required this.greg});

  @override
  ConsumerState<OfficeSettingsGregPage> createState() =>
      _OfficeSettingsGregPageState();
}

class _OfficeSettingsGregPageState extends ConsumerState<OfficeSettingsGregPage>
    with TickerProviderStateMixin {
  late TabController _tabController;
  late TextEditingController _instructionsController;

  bool _isSaving = false;
  bool _isSubscriptionLoading = false;
  bool _isSwitchLoading = false;

  // State — initialized from widget.greg
  late bool _isActive;
  late String _conversationTone;
  late List<String> _blacklist;
  late bool _notifications;
  // 'aggressive' | 'balanced' | 'text_only'. Drives how often Greg uses
  // chat_action chips vs plain text. The interpretation lives in the
  // connek-agents prompt — this UI is just the toggle.
  late String _interactiveUiMode;
  // Per-workflow toggles. When false, build_messages omits the workflow
  // block entirely. PURCHASES is always on (no toggle).
  late bool _enableBookingsFlow;
  late bool _enableInvoicesFlow;
  late bool _enableQualifyingFlow;
  // Per-business string overrides for workflow copy (confirm buttons,
  // intent question, intent labels). Edited inside GregInteractiveUiTab.
  late Map<String, dynamic> _workflowCopy;
  late bool _isSubscriptionActive;
  late bool _cancelAtPeriodEnd;
  late String? _nextBillingDate;
  late String? _subscriptionCancelsOn;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _instructionsController = TextEditingController(
      text: widget.greg.instructions ?? '',
    );
    _populateFields(widget.greg);

    // Ensure provider is in sync
    final providerState = ref.read(gregProvider);
    if (providerState is! GregLoaded) {
      ref.read(gregProvider.notifier).loadGreg(widget.greg.businessId);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _instructionsController.dispose();
    super.dispose();
  }

  void _populateFields(GregModel greg) {
    _isActive = greg.active;
    _conversationTone = greg.conversationTone;
    _blacklist = List<String>.from(greg.blacklist);
    _notifications = greg.notifications;
    _interactiveUiMode = greg.interactiveUiMode;
    _enableBookingsFlow = greg.enableBookingsFlow;
    _enableInvoicesFlow = greg.enableInvoicesFlow;
    _enableQualifyingFlow = greg.enableQualifyingFlow;
    _workflowCopy = Map<String, dynamic>.from(greg.workflowCopy);
    _isSubscriptionActive = greg.subscriptionActive;
    _cancelAtPeriodEnd = greg.cancelAtPeriodEnd;
    _nextBillingDate = greg.nextBillingDate;
    _subscriptionCancelsOn = greg.subscriptionCancelsOn;
    _instructionsController.text = greg.instructions ?? '';
  }

  GregModel get _currentGreg {
    final providerState = ref.read(gregProvider);
    if (providerState is GregLoaded) return providerState.greg;
    return widget.greg;
  }

  Future<void> _save() async {
    setState(() => _isSaving = true);
    try {
      final updatedGreg = _currentGreg.copyWith(
        active: _isActive,
        conversationTone: _conversationTone,
        blacklist: _blacklist,
        notifications: _notifications,
        instructions: _instructionsController.text,
        interactiveUiMode: _interactiveUiMode,
        enableBookingsFlow: _enableBookingsFlow,
        enableInvoicesFlow: _enableInvoicesFlow,
        enableQualifyingFlow: _enableQualifyingFlow,
        workflowCopy: _workflowCopy,
      );
      await ref.read(gregProvider.notifier).updateGreg(updatedGreg);
      if (mounted) {
        showAppDialog(
          context: context,
          title: 'Saved',
          description: 'Settings saved successfully.',
          icon: HugeIcons.strokeRoundedCheckmarkCircle01,
        );
      }
    } catch (e) {
      if (mounted) {
        showAppDialog(
          context: context,
          title: 'Error',
          description: 'Could not save: $e',
          icon: HugeIcons.strokeRoundedAlert02,
          destructive: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _toggleNotifications(bool value) async {
    setState(() {
      _notifications = value;
      _isSwitchLoading = true;
    });
    try {
      await ref
          .read(gregProvider.notifier)
          .updateGreg(_currentGreg.copyWith(notifications: value));
    } catch (e) {
      if (mounted) setState(() => _notifications = !value);
    } finally {
      if (mounted) setState(() => _isSwitchLoading = false);
    }
  }

  Future<void> _activateSubscription([String planType = 'monthly']) async {
    setState(() => _isSubscriptionLoading = true);

    try {
      ref.invalidate(walletProvider);
      final walletState = await ref.read(walletProvider.future);
      if (!mounted) return;

      final amountCents = planType == 'yearly' ? 60000 : 10000;
      final planLabel = planType == 'yearly' ? 'Plan Anual' : 'Plan Mensual';

      final payload = ChargePayload(
        bookingId: '',
        businessId: _currentGreg.businessId,
        amountCents: amountCents,
        description: 'Greg $planLabel',
        serviceName: 'Greg $planLabel',
        date: DateTime.now(),
        durationMinutes: 0,
      );

      await showPaymentDialog(
        context: context,
        ref: ref,
        payload: payload,
        paymentMethods: walletState.paymentMethods,
        variant: 'subscription_greg',
        onCharge: (paymentMethodId) async {
          final res = await ref
              .read(gregServiceProvider)
              .subscribeGreg(
                businessId: _currentGreg.businessId,
                planType: planType,
                paymentMethodId: paymentMethodId,
              );
          if (res['success'] != true) {
            throw Exception(res['error'] ?? 'Subscription failed');
          }
          if (!mounted) return true;
          final bId = _currentGreg.businessId;
          await showAppAsyncDialog(
            context: context,
            loadingTitle: 'Activating Greg...',
            future: () => ref
                .read(gregProvider.notifier)
                .pollGregUntil(bId, (g) => g.subscriptionActive),
            successTitle: 'Greg Activated!',
            failTitle: 'Activation pending',
            failDescription: 'It may take a moment. Pull to refresh.',
          );
          final s = ref.read(gregProvider);
          if (s is GregLoaded && mounted)
            setState(() => _populateFields(s.greg));
          return true;
        },
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al iniciar suscripcion: $e'),
            backgroundColor: CkColors.error500,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubscriptionLoading = false);
    }
  }

  Future<void> _confirmCancelSubscription() async {
    showAppDialog(
      context: context,
      title: 'Suspender suscripcion?',
      description:
          'Tu suscripcion permanecera activa hasta el final del periodo. No se te volvera a cobrar.',
      icon: HugeIcons.strokeRoundedAlert02,
      destructive: true,
      okText: 'Suspender',
      cancelText: 'Cancelar',
      okCallback: _handleCancelSubscription,
    );
  }

  Future<void> _handleCancelSubscription() async {
    final businessId = _currentGreg.businessId;
    setState(() => _isSubscriptionLoading = true);
    try {
      final res = await ref
          .read(gregServiceProvider)
          .cancelSubscription(businessId: businessId);
      if (!mounted) return;

      if (res['success'] == true) {
        await showAppAsyncDialog(
          context: context,
          loadingTitle: 'Cancelling subscription...',
          future: () => ref
              .read(gregProvider.notifier)
              .pollGregUntil(
                businessId,
                (g) => g.subscriptionCancelsOn != null,
              ),
          successTitle: 'Subscription cancelled',
          failTitle: 'Cancellation pending',
          failDescription: 'It may take a moment. Pull to refresh.',
        );
        final newState = ref.read(gregProvider);
        if (newState is GregLoaded && mounted) {
          setState(() => _populateFields(newState.greg));
        }
      } else {
        showAppDialog(
          context: context,
          title: 'Error',
          description:
              res['error']?.toString() ?? 'No se pudo cancelar la suscripcion.',
          icon: HugeIcons.strokeRoundedAlert02,
          destructive: true,
        );
      }
    } catch (e) {
      if (mounted) {
        showAppDialog(
          context: context,
          title: 'Error',
          description: e.toString(),
          icon: HugeIcons.strokeRoundedAlert02,
          destructive: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isSubscriptionLoading = false);
    }
  }

  Future<void> _handleResumeSubscription() async {
    final businessId = _currentGreg.businessId;
    setState(() => _isSubscriptionLoading = true);
    try {
      final res = await ref
          .read(gregServiceProvider)
          .resumeSubscription(businessId: businessId);
      if (!mounted) return;

      if (res['success'] == true) {
        await showAppAsyncDialog(
          context: context,
          loadingTitle: 'Resuming subscription...',
          future: () => ref
              .read(gregProvider.notifier)
              .pollGregUntil(
                businessId,
                (g) => g.subscriptionCancelsOn == null && g.subscriptionActive,
              ),
          successTitle: 'Subscription resumed',
          failTitle: 'Resume pending',
          failDescription: 'It may take a moment. Pull to refresh.',
        );
        final newState = ref.read(gregProvider);
        if (newState is GregLoaded && mounted) {
          setState(() => _populateFields(newState.greg));
        }
      } else {
        showAppDialog(
          context: context,
          title: 'Error',
          description:
              res['error']?.toString() ?? 'No se pudo reanudar la suscripcion.',
          icon: HugeIcons.strokeRoundedAlert02,
          destructive: true,
        );
      }
    } catch (e) {
      if (mounted) {
        showAppDialog(
          context: context,
          title: 'Error',
          description: e.toString(),
          icon: HugeIcons.strokeRoundedAlert02,
          destructive: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isSubscriptionLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translationProvider).value ?? {};

    return GregPageLayout(
      tabController: _tabController,
      header: GregPageHeader(
        name: 'Greg',
        avatarAsset: 'assets/images/Greg_Top_Bot_CArd.png',
      ),
      tabLabels: [
        t['greg_tab_training'] ?? 'Training',
        t['greg_tab_integrations'] ?? 'Integrations',
        t['greg_tab_notifications'] ?? 'Notifications',
        t['greg_tab_interactive_ui'] ?? 'Selects automáticos',
        t['greg_tab_subscription'] ?? 'Subscription',
      ],
      tabViews: [
        GregTrainingTab(instructionsController: _instructionsController),
        Builder(builder: (context) {
          final assets = ref.watch(officeAssetsProvider).valueOrNull ?? {};
          final socials = assets['social'] ?? [];
          final igAccounts = socials
              .where((s) => (s['platform'] ?? '') == 'instagram')
              .map((s) => (s['handle'] ?? '').toString())
              .where((h) => h.isNotEmpty)
              .toList();
          final waAccounts = socials
              .where((s) => (s['platform'] ?? '') == 'whatsapp')
              .map((s) => (s['handle'] ?? '').toString())
              .where((h) => h.isNotEmpty)
              .toList();
          return GregIntegrationsTab(
            phoneNumbers: waAccounts,
            selectedPhone: null,
            onPhoneChanged: (v) {},
            instagramAccounts: igAccounts,
            selectedInstagram: null,
            onInstagramChanged: (v) {},
          );
        }),
        GregNotificationsTab(
          notifications: _notifications,
          isSwitchLoading: _isSwitchLoading,
          onChanged: _toggleNotifications,
        ),
        GregInteractiveUiTab(
          mode: _interactiveUiMode,
          // Local-only update — the GregSaveBar at the bottom hits
          // updateGreg with the new mode when the user taps Save. Kept
          // intentionally NOT auto-save so flipping accidentally between
          // modes while exploring doesn't ping the backend on every tap.
          onChanged: (m) => setState(() => _interactiveUiMode = m),
          bookingsEnabled: _enableBookingsFlow,
          invoicesEnabled: _enableInvoicesFlow,
          qualifyingEnabled: _enableQualifyingFlow,
          onBookingsChanged: (v) => setState(() => _enableBookingsFlow = v),
          onInvoicesChanged: (v) => setState(() => _enableInvoicesFlow = v),
          onQualifyingChanged: (v) => setState(() => _enableQualifyingFlow = v),
          workflowCopy: _workflowCopy,
          onWorkflowCopyChanged: (m) => setState(() => _workflowCopy = m),
        ),
        GregSubscriptionTab(
          isSubscriptionActive: _isSubscriptionActive,
          cancelAtPeriodEnd: _cancelAtPeriodEnd,
          nextBillingDate: _nextBillingDate,
          subscriptionCancelsOn: _subscriptionCancelsOn,
          subscriptionPlan: _currentGreg.subscriptionPlan,
          subscriptionPrice: _currentGreg.subscriptionPrice,
          subscriptionCurrency: _currentGreg.subscriptionCurrency,
          isSubscriptionLoading: _isSubscriptionLoading,
          onConfirmCancel: _confirmCancelSubscription,
          onActivateSubscription: (planType) => _activateSubscription(planType),
          onResumeSubscription: _handleResumeSubscription,
        ),
      ],
      bottomNavigationBar: GregSaveBar(isSaving: _isSaving, onSave: _save),
    );
  }
}
