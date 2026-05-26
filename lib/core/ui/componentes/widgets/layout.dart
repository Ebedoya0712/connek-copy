import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:cached_network_image/cached_network_image.dart';

import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:connek_frontend/core/theme/theme_provider.dart';
import 'package:connek_frontend/features/settings/providers/profile_provider.dart';
import 'package:connek_frontend/routes/app_router.dart';
import 'package:connek_frontend/features/notifications/presentation/providers/notification_provider.dart';

import 'package:connek_frontend/features/auth/providers/auth_provider.dart';
import 'package:connek_frontend/features/auth/providers/user_mode_provider.dart';
import 'package:connek_frontend/features/auth/providers/accounts_provider.dart';
import 'package:connek_frontend/features/sell/providers/business_employees_provider.dart';
import 'package:connek_frontend/core/models/accounts_model.dart';
import 'package:connek_frontend/features/office/providers/office_provider.dart';
import 'package:connek_frontend/features/employee/providers/employee_session_provider.dart';
import 'package:connek_frontend/features/sell/presentation/sheets/business_service_sheet.dart';
import 'package:connek_frontend/features/sell/presentation/sheets/business_proposal_sheet.dart';
import 'package:connek_frontend/features/sell/presentation/views/finances/business_invoice_sheet.dart';
import 'package:connek_frontend/features/sell/presentation/sheets/business_sheet_create_lead.dart';
import 'package:connek_frontend/features/sell/presentation/sheets/business_sheet_create_booking.dart';
import 'package:connek_frontend/features/sell/presentation/views/clients/business_client_sheet.dart';
import 'quick_actions_sheet.dart';

import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/core/theme/app_tokens.dart';

import 'package:connek_frontend/core/ui/componentes/widgets/layout_provider.dart';
import 'package:connek_frontend/features/assistant/providers/assistant_context_provider.dart';
// (stripe banner removed)
import 'package:connek_frontend/features/assistant/models/assistant_context.dart';
import 'header_builder.dart';
import 'side_menu.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';
import 'package:connek_frontend/core/ui/componentes/moleculas/ds_option_row.dart';
import 'package:connek_frontend/features/buy/providers/wallet_provider.dart';

bool _isUsableNetworkImageUrl(String? url) {
  if (url == null || url.trim().isEmpty) return false;
  final value = url.trim().toLowerCase();
  if (!(value.startsWith('https://') || value.startsWith('http://'))) {
    return false;
  }
  if (value.contains('dummyprofile.jpg')) return false;
  return true;
}

// ==============================================================================
// 1. MODERN GLASS IMPLEMENTATION
// ==============================================================================

/// Efecto moderno de glass con blur limpio y sin distorsión.
/// Usa BackdropFilter para un efecto frosted glass real y performante.
class ModernGlass extends StatelessWidget {
  final Widget child;
  final double? height;
  final double? width;
  final double borderRadius;
  final double blur;
  final double opacity;
  final EdgeInsetsGeometry? padding;
  final Color? tintColor;
  final bool border;

  const ModernGlass({
    super.key,
    required this.child,
    this.height,
    this.width,
    this.borderRadius = 16.0,
    this.blur = 15.0,
    this.opacity = 0.08,
    this.padding,
    this.tintColor,
    this.border = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          height: height,
          width: width,
          padding: padding,
          decoration: BoxDecoration(
            color: (tintColor ?? (isDark ? CkColors.neutral1000 : CkColors.neutral0))
                .withValues(alpha: opacity),
            borderRadius: BorderRadius.circular(borderRadius),
            border: border
                ? Border.all(
                    color: CkColors.neutral0.withValues(
                      alpha: 0.2,
                    ), // Distinct white border
                    width: 0.5,
                  )
                : null,
          ),
          child: child,
        ),
      ),
    );
  }
}

// ==============================================================================
// 2.5 LAYOUT METRICS — Inherited widget for child pages
// ==============================================================================

class AppLayoutMetrics extends InheritedWidget {
  final double bottomNavHeight;

  const AppLayoutMetrics({
    super.key,
    required this.bottomNavHeight,
    required super.child,
  });

  static double bottomNavOf(BuildContext context) {
    final metrics = context
        .dependOnInheritedWidgetOfExactType<AppLayoutMetrics>();
    return metrics?.bottomNavHeight ?? 0.0;
  }

  @override
  bool updateShouldNotify(AppLayoutMetrics oldWidget) =>
      bottomNavHeight != oldWidget.bottomNavHeight;
}

// ==============================================================================
// 3. HEADER CONFIGURATION — now in header_builder.dart
// ==============================================================================

// ==============================================================================
// 4. MAIN LAYOUT - SIMPLIFICADO
// ==============================================================================

class AppLayout extends ConsumerStatefulWidget {
  final Widget child;
  final String currentPath; // Added

  const AppLayout({
    required this.child,
    required this.currentPath, // Added
    super.key,
  });

  @override
  ConsumerState<AppLayout> createState() => _AppLayoutState();
}

class _AppLayoutState extends ConsumerState<AppLayout> {
  // ══════════════════════════════════════════════════════════════════
  // FIELDS
  // ══════════════════════════════════════════════════════════════════

  // -- Call service --
  int? _myDbId;

  // -- Quick actions --
  bool _isQuickActionsSheetOpen = false;

  // ══════════════════════════════════════════════════════════════════
  // LIFECYCLE
  // ══════════════════════════════════════════════════════════════════

  String _cleanLocation(String location) => location.split('?').first;

  // ── Horizontal swipe between tabs ────────────────────────────────────────
  // Each top-level pill menu has a fixed tab order. We mirror it here so a
  // left/right fling on the page navigates between sibling tabs.
  static const List<String> _clientTabs = [
    '/client/overview',
    '/client/requests',
    '/client/booking',
    '/client/invoices',
    '/client/bookmarks',
  ];

  static const List<String> _businessTabs = [
    '/business',
    '/business/clients',
    '/business/agenda',
    '/business/sales',
    '/business/services',
    '/business/social',
  ];

  List<String>? _tabRoutesForLocation(String cleanLocation) {
    if (_matchesAny(cleanLocation, _clientTabs)) return _clientTabs;
    if (_matchesAny(cleanLocation, _businessTabs)) return _businessTabs;
    return null;
  }

  bool _matchesAny(String location, List<String> routes) {
    for (final r in routes) {
      if (location == r || location.startsWith('$r/')) return true;
    }
    return false;
  }

  int _currentTabIndex(String cleanLocation, List<String> tabs) {
    int idx = -1;
    int bestLen = -1;
    for (int i = 0; i < tabs.length; i++) {
      final r = tabs[i];
      final isMatch = cleanLocation == r || cleanLocation.startsWith('$r/');
      if (isMatch && r.length > bestLen) {
        idx = i;
        bestLen = r.length;
      }
    }
    return idx;
  }

  void _handleTabSwipe(
    DragEndDetails details,
    String cleanLocation,
    List<String> tabs,
  ) {
    final v = details.primaryVelocity ?? 0;
    if (v.abs() < 300) return; // ignore slow drags / unintentional taps
    final idx = _currentTabIndex(cleanLocation, tabs);
    if (idx < 0) return;
    final next = v < 0 ? idx + 1 : idx - 1;
    if (next < 0 || next >= tabs.length) return;
    HapticFeedback.selectionClick();
    context.go(tabs[next]);
  }

  @override
  void initState() {
    super.initState();
    _initOnlineStatus();
  }

  void _initOnlineStatus() {
    // Minimal implementation to fix compilation.
    // In a full implementation, this would handle Supabase Presence.
    debugPrint('🔔 [Layout] Online status monitoring initialized');
  }

  @override
  void didUpdateWidget(covariant AppLayout oldWidget) {
    super.didUpdateWidget(oldWidget);

    final oldClean = _cleanLocation(oldWidget.currentPath);
    final newClean = _cleanLocation(widget.currentPath);

    if (oldClean == newClean) return;

    // On any route change to a non-search page, always restore header visibility.
    // This prevents the header staying hidden when a bottom sheet (e.g. booking)
    // set navbarVisibilityProvider = false and the dispose restore was missed.
    if (newClean != '/search') {
      Future.microtask(() {
        if (mounted) ref.read(navbarVisibilityProvider.notifier).state = true;
      });
    }

    // When leaving Search, we no longer invalidate the results because the user 
    // wants the query and results to persist during navigation (e.g. visiting a profile).

    // Update assistant context with current route
    Future.microtask(() {
      if (mounted) {
        final isBusinessMode = ref.read(userModeProvider) == true;
        ref.read(assistantContextProvider.notifier).state = AssistantContext(
          currentPath: newClean,
          userMode: isBusinessMode ? 'business' : 'client',
        );
      }
    });
  }

  // ══════════════════════════════════════════════════════════════════
  // CALL SERVICE
  // ══════════════════════════════════════════════════════════════════

  @override
  void dispose() {
    super.dispose();
  }

  // ══════════════════════════════════════════════════════════════════
  // SCROLL
  // ══════════════════════════════════════════════════════════════════

  bool _onGlobalScrollNotification(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;

    // Publica el offset al provider para que el header glass progresivo
    // se intensifique conforme el usuario scrollea.
    final offset = notification.metrics.pixels.clamp(0.0, double.infinity);
    final current = ref.read(scrollOffsetProvider);
    if ((current - offset).abs() > 1.0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(scrollOffsetProvider.notifier).state = offset;
      });
    }

    return false;
  }

  // ══════════════════════════════════════════════════════════════════
  // QUICK ACTIONS
  // ══════════════════════════════════════════════════════════════════

  Widget _buildQuickActionSection({
    required String title,
    required String subtitle,
    required List<Widget> actions,
    required bool isDark,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.px20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section header — minimal
          Row(
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: AppTypography.textSm,
                  fontWeight: AppTypography.bold,
                  letterSpacing: 0.6,
                  color: isDark
                      ? CkColors.neutral0.withValues(alpha: 0.5)
                      : CkColors.black38,
                ),
              ),
              const SizedBox(width: AppSpacing.px6),
              Expanded(
                child: Container(
                  height: 1,
                  color: isDark
                      ? CkColors.neutral0.withValues(alpha: 0.08)
                      : CkColors.neutral1000.withValues(alpha: 0.06),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.px14),
          // Full-width grid — 4 columns, iOS home-screen style
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 4,
            mainAxisSpacing: 16,
            crossAxisSpacing: 8,
            childAspectRatio: 0.74,
            children: actions,
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionChip({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
    required bool isDark,
    List<Color>? ringColors,
  }) {
    final colors = ringColors ?? AppColors.businessGradient;
    final iconBg = colors.first;

    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // iOS app icon: rounded square, gradient fill, white icon
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: colors,
                ),
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: iconBg.withValues(alpha: isDark ? 0.38 : 0.26),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(icon, size: 24, color: CkColors.neutral0),
            ),
          ),
          const SizedBox(height: AppSpacing.px6),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: AppTypography.textXs,
              height: AppTypography.leadingSnug,
              fontWeight: AppTypography.semibold,
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.85)
                  : CkColors.neutral700,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showBusinessGlobalQuickActions() async {
    if (!mounted || _isQuickActionsSheetOpen) return;
    _isQuickActionsSheetOpen = true;

    final isEs = Localizations.localeOf(
      context,
    ).languageCode.toLowerCase().startsWith('es');
    String tr(String es, String en) => isEs ? es : en;

    Future<void> openSheet(Widget sheet) async {
      if (!mounted) return;
      Navigator.of(context).pop(); // close quick actions sheet first
      if (!mounted) return;
      await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        useRootNavigator: true,
        backgroundColor: Colors.transparent,
        builder: (_) => sheet,
      );
    }

    void closeAndGo(String route) {
      Navigator.of(context).pop();
      context.go(route);
    }

    void closeAndPush(String route) {
      Navigator.of(context).pop();
      context.push(route);
    }

    void openOfficeTab(int tabIndex) {
      Navigator.of(context).pop();
      ref.read(officeSelectedIndexProvider.notifier).updateIndex(tabIndex);
      context.go('/office');
    }

    try {
      await QuickActionsSheet.show(
        context,
        heading: tr('Accesos Rápidos', 'Quick Actions'),
        sections: [
          QuickSection(
            title: tr('Business', 'Business'),
            actions: [
              QuickAction(
                label: tr('Reserva', 'Booking'),
                icon: HugeIcons.strokeRoundedCalendar01,
                colors: AppColors.businessGradient,
                onTap: () => openSheet(const BusinessSheetCreateBooking()),
              ),
              QuickAction(
                label: tr('Servicio', 'Service'),
                icon: HugeIcons.strokeRoundedPenTool01,
                colors: AppColors.businessGradient,
                onTap: () =>
                    openSheet(const BusinessServiceSheet(type: 'service')),
              ),
              QuickAction(
                label: tr('Cliente', 'Client'),
                icon: HugeIcons.strokeRoundedUser,
                colors: AppColors.businessGradient,
                onTap: () => openSheet(const BusinessClientSheet()),
              ),
              QuickAction(
                label: tr('Lead', 'Lead'),
                icon: HugeIcons.strokeRoundedUserAdd01,
                colors: AppColors.businessGradient,
                onTap: () => openSheet(const BusinessSheetCreateLead()),
              ),
              QuickAction(
                label: tr('Factura', 'Invoice'),
                icon: HugeIcons.strokeRoundedReceiptDollar,
                colors: AppColors.businessGradient,
                onTap: () => openSheet(const BusinessInvoiceSheet()),
              ),
              QuickAction(
                label: tr('Cotización', 'Quote'),
                icon: HugeIcons.strokeRoundedReceiptDollar,
                colors: AppColors.businessGradient,
                onTap: () => openSheet(const BusinessProposalSheet()),
              ),
              QuickAction(
                label: tr('Evento', 'Event'),
                icon: HugeIcons.strokeRoundedCalendar01,
                colors: AppColors.businessGradient,
                onTap: () =>
                    openSheet(const BusinessServiceSheet(type: 'event')),
              ),
              QuickAction(
                label: tr('Portafolio', 'Portfolio'),
                icon: HugeIcons.strokeRoundedImageAdd01,
                colors: AppColors.businessGradient,
                onTap: () => closeAndPush('/business/create-portfolio'),
              ),
              QuickAction(
                label: tr('Publicación', 'Post'),
                icon: HugeIcons.strokeRoundedImage02,
                colors: AppColors.businessGradient,
                onTap: () => closeAndPush('/business/posts'),
              ),
              QuickAction(
                label: tr('Archivos', 'Files'),
                icon: HugeIcons.strokeRoundedFolder01,
                colors: AppColors.businessGradient,
                onTap: () => closeAndPush('/business/files'),
              ),
            ],
          ),
          QuickSection(
            title: tr('Ops', 'Ops'),
            actions: [
              QuickAction(
                label: tr('Crear Empleado', 'New Employee'),
                icon: HugeIcons.strokeRoundedUserAdd01,
                colors: AppColors.clientGradient,
                onTap: () => openOfficeTab(1),
              ),
              QuickAction(
                label: tr('Crear Tarea', 'New Task'),
                icon: HugeIcons.strokeRoundedTaskAdd01,
                colors: AppColors.clientGradient,
                onTap: () => openOfficeTab(3),
              ),
              QuickAction(
                label: tr('Crear Recurso', 'New Resource'),
                icon: HugeIcons.strokeRoundedPackage,
                colors: AppColors.clientGradient,
                onTap: () => openOfficeTab(4),
              ),
              QuickAction(
                label: tr('Empleados', 'Employees'),
                icon: HugeIcons.strokeRoundedIdentityCard,
                colors: AppColors.clientGradient,
                onTap: () => openOfficeTab(1),
              ),
              QuickAction(
                label: tr('Tareas', 'Tasks'),
                icon: HugeIcons.strokeRoundedTask01,
                colors: AppColors.clientGradient,
                onTap: () => openOfficeTab(3),
              ),
              QuickAction(
                label: tr('Backoffice', 'Backoffice'),
                icon: HugeIcons.strokeRoundedGrid,
                colors: AppColors.clientGradient,
                onTap: () => openOfficeTab(0),
              ),
              QuickAction(
                label: tr('Entrenar Greg', 'Train Greg'),
                icon: HugeIcons.strokeRoundedGraduationScroll,
                colors: AppColors.clientGradient,
                onTap: () => closeAndPush('/office/train-greg'),
              ),
              QuickAction(
                label: tr('Ajustes Greg', 'Greg Settings'),
                icon: HugeIcons.strokeRoundedSettings01,
                colors: AppColors.clientGradient,
                onTap: () => closeAndPush('/office/settings-greg'),
              ),
            ],
          ),
          QuickSection(
            title: tr('Clientes', 'Clients'),
            actions: [
              QuickAction(
                label: tr('Leads', 'Leads'),
                icon: HugeIcons.strokeRoundedUserSearch01,
                colors: const [CkColors.warning500, CkColors.error500],
                onTap: () => closeAndGo('/business/leads'),
              ),
              QuickAction(
                label: tr('Clientes', 'Clients'),
                icon: HugeIcons.strokeRoundedUserGroup,
                colors: const [CkColors.warning500, CkColors.error500],
                onTap: () => closeAndGo('/business/clients'),
              ),
              QuickAction(
                label: tr('Ventas', 'Sales'),
                icon: HugeIcons.strokeRoundedSaleTag01,
                colors: const [CkColors.warning500, CkColors.error500],
                onTap: () => closeAndGo('/business/sales'),
              ),
              QuickAction(
                label: tr('Servicios', 'Services'),
                icon: HugeIcons.strokeRoundedPenTool01,
                colors: const [CkColors.warning500, CkColors.error500],
                onTap: () => closeAndGo('/business/services'),
              ),
              QuickAction(
                label: tr('Reservas', 'Bookings'),
                icon: HugeIcons.strokeRoundedCalendar01,
                colors: const [CkColors.warning500, CkColors.error500],
                onTap: () => closeAndGo('/business/bookings'),
              ),
            ],
          ),
          QuickSection(
            title: tr('Buy', 'Buy'),
            actions: [
              QuickAction(
                label: tr('Resumen', 'Overview'),
                icon: HugeIcons.strokeRoundedShoppingBag01,
                colors: AppColors.clientGradient,
                onTap: () => closeAndGo('/client/overview'),
              ),
              QuickAction(
                label: tr('Oportunidades', 'Opportunities'),
                icon: HugeIcons.strokeRoundedTask01,
                colors: AppColors.clientGradient,
                onTap: () => closeAndGo('/client/requests'),
              ),
              QuickAction(
                label: tr('Reservas', 'Bookings'),
                icon: HugeIcons.strokeRoundedCalendar01,
                colors: AppColors.clientGradient,
                onTap: () => closeAndGo('/client/booking'),
              ),
              QuickAction(
                label: tr('Explorar', 'Explore'),
                icon: HugeIcons.strokeRoundedSearch01,
                colors: AppColors.clientGradient,
                onTap: () => closeAndGo('/search'),
              ),
              QuickAction(
                label: tr('Nueva Solicitud', 'New Request'),
                icon: HugeIcons.strokeRoundedTaskAdd01,
                colors: AppColors.clientGradient,
                onTap: () => closeAndGo('/client/request'),
              ),
              QuickAction(
                label: tr('Billetera', 'Wallet'),
                icon: HugeIcons.strokeRoundedWallet01,
                colors: AppColors.clientGradient,
                onTap: () => closeAndPush('/client/wallet'),
              ),
              QuickAction(
                label: tr('Guardados', 'Saved'),
                icon: HugeIcons.strokeRoundedBookmark01,
                colors: AppColors.clientGradient,
                onTap: () => closeAndGo('/client/bookmarks'),
              ),
            ],
          ),
        ],
      );
    } finally {
      _isQuickActionsSheetOpen = false;
    }
  }

  // ══════════════════════════════════════════════════════════════════
  // BUILD
  // ══════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    // ── IDENTITY LISTENERS (Premium Communication) ───────────────────────────
    final isBusinessMode = ref.watch(userModeProvider) == true;

    // Auto-restart call service when identity changes
    // We ALWAYS listen on the Client ID because callers resolve the owner's Client ID
    // even when calling a business. This ensures the person receives the call
    // regardless of their current UI mode (Business/Client).

    // Listen for quick actions trigger from header "+" icon
    ref.listen(quickActionsTriggerProvider, (prev, next) {
      if (prev != next) _showBusinessGlobalQuickActions();
    });

    final location = widget.currentPath;
    final isLoggedIn = Supabase.instance.client.auth.currentSession != null;

    // Listen for profile changes to handle identity-specific logic
    ref.listen(profileProvider, (previous, next) {
      // Identity-linked listeners can be triggered here if needed
    });

    final cleanLocation = location.split('?').first;

    // If not logged in and not on Home or Search, skip all chrome.
    final bool showMinimalHeader =
        !isLoggedIn && (cleanLocation == '/' || cleanLocation == '/search');
    if (!isLoggedIn && !showMinimalHeader) {
      return Padding(
        padding: const EdgeInsets.only(top: 40.0),
        child: widget.child,
      );
    }

    final media = MediaQuery.of(context);
    final isMobile = media.size.width < 900;
    final bool isInnerModalOpen = ref.watch(isInnerModalOpenProvider);

    // ── Route groups (only those still needed for showBottomNav) ──
    final isSearchView = cleanLocation == '/search';
    final isClientView = cleanLocation.startsWith('/client');
    final isChatView = cleanLocation.startsWith('/chats');
    // Booking detail + tracking — both run full-screen on the root navigator
    // and must NOT have the app header / bottom nav drawn over them.
    // Tracking lives at /client/booking/tracking/:id and /business/tracking/:id
    // (root-navigator routes, declared in router.dart). Keep these regexes
    // aligned with the route definitions or the chrome will leak through.
    final isBookingDetail =
        RegExp(r'^/business/bookings/[^/]+$').hasMatch(cleanLocation) ||
        RegExp(r'^/client/booking/[^/]+$').hasMatch(cleanLocation) ||
        RegExp(r'^/client/booking/tracking/[^/]+$').hasMatch(cleanLocation) ||
        RegExp(r'^/business/tracking/[^/]+$').hasMatch(cleanLocation);

    // ── Bottom nav visibility ─────────────────────────────────
    final bool isHomePage = cleanLocation == '/';
    final bool isDiscoverMode = isHomePage && ref.watch(discoverModeProvider);
    final menuStyle = ref.watch(menuStyleProvider);
    final isBurgerMenu = menuStyle == 'burger';
    final subAppBarCollapsed = ref.watch(subAppBarCollapsedProvider);
    bool showBottomNav = isMobile && isLoggedIn && !isInnerModalOpen;

    // Cuando el sub-AppBar (menú hamburguesa) está colapsado, también
    // ocultamos el navbar inferior para máximo espacio de contenido.
    if (subAppBarCollapsed) {
      showBottomNav = false;
    }

    // Chat list (/chats) shows the nav, individual chat (/chats/:id) hides it.
    final bool isIndividualChatRoute =
        isChatView && cleanLocation != '/chats' && cleanLocation != '/chats/';

    // Solo ocultamos el navbar en vistas que son verdaderamente
    // "modales full-screen" (detalle de booking, chat individual, search
    // mode, llamada, etc.). Para todo el resto — incluso vistas
    // secundarias tipo notifications, wallet, settings — el navbar
    // queda anclado para que el usuario nunca quede "atrapado" sin
    // poder cambiar de modulo.
    if (isBookingDetail) {
      showBottomNav = false;
    } else if (isSearchView) {
      showBottomNav = false;
    } else if (isIndividualChatRoute) {
      showBottomNav = false;
    } else if (cleanLocation == '/office/staff/pending') {
      showBottomNav = false;
    } else if (isClientView) {
      if (cleanLocation.startsWith('/client/support')) {
        showBottomNav = false;
      }
    }

    // ── Derived values ─────────────────────────────────────────
    final double safeBottomArea = MediaQuery.paddingOf(context).bottom;
    final double actualNavHeight =
        AppComponents.bottomNavBarHeight +
        (safeBottomArea > 0 ? safeBottomArea - 10 : 0);
    final double bottomNavHeight = showBottomNav ? actualNavHeight : 0.0;

    final tabRoutes = _tabRoutesForLocation(cleanLocation);

    Widget bodyContent = AppLayoutMetrics(
      bottomNavHeight: bottomNavHeight,
      // No global top padding: each page reserves its own space
      // under the floating glass header (e.g. home via adaptiveTop,
      // chats via its own header row). Adding a shared 25px left a
      // visible black band above every screen.
      child: widget.child,
    );

    if (tabRoutes != null) {
      // Translucent so vertical scrolls inside the page still receive
      // events; only horizontal flings get promoted to a tab change.
      // The drag-arena rules let an inner horizontal scroller (carousel)
      // claim the gesture before us when present.
      bodyContent = GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragEnd: (details) =>
            _handleTabSwipe(details, cleanLocation, tabRoutes),
        child: bodyContent,
      );
    }

    return Stack(
      children: [
        // 1. MAIN CONTENT AREA (Positioned debe ser hijo directo del Stack)
        Positioned(
          left: (!isMobile && isLoggedIn) ? 220.0 : 0,
          top: 0,
          right: 0,
          bottom: isDiscoverMode ? bottomNavHeight : 0,
          child: SafeArea(
            child: NotificationListener<ScrollNotification>(
              onNotification: _onGlobalScrollNotification,
              child: bodyContent,
            ),
          ),
        ),

        // 2a. SIDEBAR NAVIGATION (Large screens only)
        if (!isMobile && isLoggedIn)
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 220,
            child: _SideNavBar(currentPath: location),
          ),

        // 2b. BOTTOM NAVIGATION BAR FIJO (Mobile only)
        if (isMobile && isLoggedIn)
          AnimatedPositioned(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut,
            left: 0,
            right: 0,
            bottom: showBottomNav ? 0 : -actualNavHeight,
            height: actualNavHeight,
            child: _ModernGlassNavBar(currentPath: location),
          ),

        // SIDE MENU (Mobile, burger mode, pill-menu routes only)
        if (isMobile && isLoggedIn && isBurgerMenu && HeaderConfig.of(context).showPillMenu)
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            child: ClipRect(
              child: SafeArea(bottom: false, child: SideMenu()),
            ),
          ),

        // HEADER FLOTANTE (AppBar) — oculto en booking details
        if (!isBookingDetail) const AppHeaderWidget(),

        // MiniCallBar (floating call bubble) is now mounted globally in
        // main.dart's MaterialApp builder so it appears on every route, not
        // only shell routes.

        // Stripe verification banner removed from global — now in business dashboard

        // Global scroll-to-top FAB removed by request — it overlapped page
        // FABs (e.g. "Nueva Cifra" in Financial HQ) without enough value to
        // justify the conflict.

        // UI logic for incoming call moved to global IncomingCallOverlay wrapper in main.dart
      ],
    );
  }
}

// ==============================================================================
// 6. NAVIGATION BAR MODERNO
// ==============================================================================

// ─── SIDEBAR NAVIGATION (Large screens ≥ 900px) ──────────────────────────────

class _SideNavBar extends ConsumerWidget {
  final String currentPath;

  // Height that visually aligns the brand zone with the floating appbar.
  // AppBar = SafeArea(0 on desktop) + vertical padding(6+6) + row height(44) = 56.
  static const double _kBrandZoneHeight = 56.0;

  const _SideNavBar({required this.currentPath});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isBusinessMode = ref.watch(userModeProvider);
    final t = ref.watch(translationProvider).value ?? <String, String>{};
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final cleanPath = currentPath.split('?').first;
    final safeTop = MediaQuery.paddingOf(context).top;

    bool isActive(String route) {
      if (route == '/') return cleanPath == '/' || cleanPath == '/search';
      if (route == '/business') {
        return cleanPath == '/business' ||
            (cleanPath.startsWith('/business') &&
                !cleanPath.startsWith('/business/create'));
      }
      if (route == '/office') return cleanPath.startsWith('/office');
      if (route == '/sell')
        return cleanPath == '/sell' || cleanPath.startsWith('/sell');
      return cleanPath == route || cleanPath.startsWith('$route/');
    }

    final bgBase = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final borderColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.07)
        : CkColors.neutral1000.withValues(alpha: 0.07);
    final dividerColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.06)
        : CkColors.neutral1000.withValues(alpha: 0.05);

    final profile = ref.watch(profileProvider).value;

    // Show business identity when in business mode, client identity otherwise
    final activeBiz = ref.watch(activeBusinessProvider);
    final String? avatarUrl = isBusinessMode
        ? (activeBiz?.profileImage ?? profile?.photoId)
        : profile?.photoId;
    final String displayName = isBusinessMode
        ? (activeBiz?.name ??
              '${profile?.firstName ?? ''} ${profile?.lastName ?? ''}'.trim())
        : '${profile?.firstName ?? ''} ${profile?.lastName ?? ''}'.trim();
    final bool isEmployeePath = cleanPath.startsWith('/employee');
    final String displaySubtitle = isEmployeePath
        ? 'Modo Empleado'
        : (isBusinessMode ? 'Modo Business' : 'Modo Cliente');

    List<_SideNavItem> items;
    if (isEmployeePath) {
      items = const [];
    } else if (!isBusinessMode) {
      items = [
        _SideNavItem(
          icon: HugeIcons.strokeRoundedShoppingBag01,
          label: t['header_buy'] ?? 'Compras',
          route: '/client/overview',
        ),
        _SideNavItem(
          icon: HugeIcons.strokeRoundedStore01,
          label: t['header_sell'] ?? 'Vender',
          route: '/sell',
        ),
        _SideNavItem(
          icon: HugeIcons.strokeRoundedSearch01,
          label: t['header_search'] ?? 'Buscar',
          route: '/',
        ),
        _SideNavItem(
          icon: HugeIcons.strokeRoundedUser,
          label: t['header_profile'] ?? 'Perfil',
          route: '/profile',
        ),
      ];
    } else {
      items = [
        _SideNavItem(
          icon: HugeIcons.strokeRoundedShoppingBag01,
          label: t['header_buy'] ?? 'Compras',
          route: '/client/overview',
        ),
        _SideNavItem(
          icon: HugeIcons.strokeRoundedStore01,
          label: t['header_sell'] ?? 'Business',
          route: '/business',
        ),
        _SideNavItem(
          icon: HugeIcons.strokeRoundedSearch01,
          label: t['header_search'] ?? 'Buscar',
          route: '/',
        ),
        _SideNavItem(
          icon: HugeIcons.strokeRoundedSettings01,
          label: t['header_office'] ?? 'Oficina',
          route: '/office',
        ),
        _SideNavItem(
          icon: HugeIcons.strokeRoundedUser,
          label: t['nav_profile'] ?? 'Perfil',
          route: '/profile',
        ),
      ];
    }

    return Container(
      decoration: BoxDecoration(
        color: bgBase,
        border: Border(right: BorderSide(color: borderColor, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Brand zone — same visual height as the floating appbar ──────────
          SizedBox(
            height: safeTop + _kBrandZoneHeight,
            child: Padding(
              padding: EdgeInsets.only(top: safeTop),
              child: _BrandZone(isDark: isDark),
            ),
          ),

          // Thin divider that mirrors the appbar bottom edge
          Container(height: 1, color: dividerColor),

          const SizedBox(height: 10),

          // ── Navigation items ──────────────────────────────────────────────
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...items.map((item) {
                    final active = isActive(item.route);
                    return _SideNavTile(
                      icon: item.icon,
                      label: item.label,
                      active: active,
                      isDark: isDark,
                      scheme: scheme,
                      onTap: () => context.go(item.route),
                    );
                  }),
                ],
              ),
            ),
          ),

          // ── User card at bottom ───────────────────────────────────────────
          Container(height: 1, color: dividerColor),
          _SideUserCard(
            displayName: displayName,
            subtitle: displaySubtitle,
            avatarUrl: avatarUrl,
            isDark: isDark,
            isBusinessMode: isBusinessMode,
            onTap: () => context.go('/profile'),
          ),
        ],
      ),
    );
  }
}

// ── Brand zone widget — logo + wordmark, same height as the appbar ────────────
class _BrandZone extends StatelessWidget {
  final bool isDark;
  const _BrandZone({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => context.go('/'),
      child: SizedBox(
        height: _SideNavBar._kBrandZoneHeight,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Logo image — same asset as the floating appbar uses
              SizedBox(
                height: 26,
                child: Image.asset(
                  isDark
                      ? 'assets/images/conneck_logo_white.png'
                      : 'assets/images/conneck_logo_dark.png',
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => _FallbackLogo(isDark: isDark),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FallbackLogo extends StatelessWidget {
  final bool isDark;
  const _FallbackLogo({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [CkColors.primary500, CkColors.primary700],
            ),
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Center(
            child: Text(
              'C',
              style: TextStyle(
                color: CkColors.neutral0,
                fontWeight: FontWeight.w900,
                fontSize: 15,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          'Connek',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: isDark ? CkColors.neutral0 : CkColors.neutral800,
          ),
        ),
      ],
    );
  }
}

// ── User card at the bottom of the sidebar ────────────────────────────────────
class _SideUserCard extends StatelessWidget {
  final String displayName;
  final String subtitle;
  final String? avatarUrl;
  final bool isDark;
  final bool isBusinessMode;
  final VoidCallback onTap;

  const _SideUserCard({
    required this.displayName,
    required this.subtitle,
    required this.avatarUrl,
    required this.isDark,
    required this.isBusinessMode,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final modeColor = isBusinessMode
        ? CkColors.primary500
        : CkColors.success500;
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, 10, 12, 12 + safeBottom),
        child: Row(
          children: [
            // Avatar with mode indicator ring
            Stack(
              children: [
                _SideAvatar(
                  name: displayName,
                  url: avatarUrl,
                  size: 34,
                  isDark: isDark,
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: modeColor,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    displayName.isNotEmpty ? displayName : 'Mi perfil',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral800,
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 5,
                        height: 5,
                        margin: const EdgeInsets.only(right: 4),
                        decoration: BoxDecoration(
                          color: modeColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                          color: modeColor,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Icon(
              HugeIcons.strokeRoundedArrowRight01,
              size: 13,
              color: isDark ? CkColors.white30 : CkColors.black26,
            ),
          ],
        ),
      ),
    );
  }
}

class _SideAvatar extends StatelessWidget {
  final String name;
  final String? url;
  final double size;
  final bool isDark;

  const _SideAvatar({
    required this.name,
    required this.url,
    required this.size,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'U';
    final hasUrl = url != null && _isUsableNetworkImageUrl(url!);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: !hasUrl
            ? const LinearGradient(
                colors: [CkColors.primary500, CkColors.primary700],
              )
            : null,
        color: hasUrl
            ? (isDark ? CkBnk.bnk3 : CkColors.neutral100)
            : null,
      ),
      child: hasUrl
          ? ClipOval(
              child: CachedNetworkImage(
                imageUrl: url!,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorWidget: (_, _, _) => Center(
                  child: Text(
                    initial,
                    style: TextStyle(
                      color: CkColors.neutral0,
                      fontWeight: FontWeight.w700,
                      fontSize: size * 0.4,
                    ),
                  ),
                ),
              ),
            )
          : Center(
              child: Text(
                initial,
                style: TextStyle(
                  color: CkColors.neutral0,
                  fontWeight: FontWeight.w700,
                  fontSize: size * 0.4,
                ),
              ),
            ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _SideNavItem {
  final IconData icon;
  final String label;
  final String route;
  const _SideNavItem({
    required this.icon,
    required this.label,
    required this.route,
  });
}

class _SideNavTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final bool isDark;
  final ColorScheme scheme;
  final VoidCallback onTap;

  const _SideNavTile({
    required this.icon,
    required this.label,
    required this.active,
    required this.isDark,
    required this.scheme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              gradient: active
                  ? LinearGradient(
                      colors: [
                        scheme.primary.withValues(alpha: isDark ? 0.25 : 0.12),
                        scheme.primary.withValues(alpha: isDark ? 0.15 : 0.06),
                      ],
                    )
                  : null,
              borderRadius: BorderRadius.circular(12),
              border: active
                  ? Border.all(
                      color: scheme.primary.withValues(
                        alpha: isDark ? 0.35 : 0.20,
                      ),
                    )
                  : null,
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: active
                      ? scheme.primary
                      : (isDark ? CkColors.white54 : CkColors.black45),
                ),
                const SizedBox(width: 12),
                Text(
                  label,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color: active
                        ? scheme.primary
                        : (isDark ? CkColors.white70 : CkColors.neutral700),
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

class _ModernGlassNavBar extends ConsumerWidget {
  final String currentPath;

  const _ModernGlassNavBar({required this.currentPath});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isBusinessMode = ref.watch(userModeProvider);
    final scheme = Theme.of(context).colorScheme;
    final cleanPath = currentPath.split('?').first;

    bool isActive(String route) {
      if (route == '/') return cleanPath == '/';
      return cleanPath == route || cleanPath.startsWith(route);
    }

    Widget navItem({
      required Widget iconWidget,
      required String route,
      required bool active,
      String? label,
      VoidCallback? onTap,
      VoidCallback? onLongPress,
    }) {
      final isDarkTheme = Theme.of(context).brightness == Brightness.dark;
      final inactiveColor = isDarkTheme
          ? CkColors.neutral0.withValues(alpha: 0.6)
          : CkColors.neutral500;
      final activeIconColor = CkColors.info500;

      final activeBgColor = isDarkTheme
          ? CkColors.info500.withValues(alpha: 0.15)
          : CkColors.primary50;

      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap ?? () => context.go(route),
          onLongPress: onLongPress,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              padding: EdgeInsets.symmetric(
                horizontal: label != null ? 10 : 14,
                // 2 en lugar de 4 — con icon 20 + spacing 2 + texto, el
                // total con padding 4 se pasaba 2px de los 36 disponibles
                // y disparaba un RenderFlex overflow.
                vertical: 2,
              ),
              decoration: BoxDecoration(
                color: active ? activeBgColor : Colors.transparent,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconTheme(
                    data: IconThemeData(
                      color: active ? activeIconColor : inactiveColor,
                      size: 20,
                    ),
                    child: iconWidget,
                  ),
                  if (label != null) ...[
                    const SizedBox(height: 2),
                    // FittedBox keeps the full word visible — it shrinks the
                    // text if it can't fit at the design size instead of
                    // ellipsizing. Six items on a 360dp screen leaves only
                    // ~40dp per label, so words like "Scanner" / "Oficina"
                    // would otherwise be clipped.
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 9.5,
                          height: 1.0,
                          fontWeight:
                              active ? FontWeight.w700 : FontWeight.w500,
                          color: active ? activeIconColor : inactiveColor,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget bar({required List<Widget> children}) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final safeBottom = MediaQuery.of(context).padding.bottom;

      // Padding horizontal adapta a ancho: 12 en móviles muy chicos, 20 default,
      // 32 en tablet+ para que el pill no quede pegado a los bordes.
      // Background TRANSPARENTE — la página fluye debajo del pill flotante.
      final hPad = CkResponsive.value(context, base: 20, xs: 12, md: 32, lg: 48);
      return Padding(
        padding: EdgeInsets.only(
          left: hPad,
          right: hPad,
          top: 8,
          bottom: safeBottom > 0 ? safeBottom : 16,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: isDark ? CkBnk.bnk2 : CkColors.neutral0,
            borderRadius: BorderRadius.circular(36),
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: CkColors.neutral1000.withValues(alpha: 0.04),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
            border: isDark
                ? Border.all(color: CkColors.neutral0.withValues(alpha: 0.08))
                : Border.all(color: CkColors.neutral100),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: children,
            ),
          ),
        ),
      );
    }

    final isEmployeeMode = cleanPath.startsWith('/employee');
    if (isEmployeeMode) {
      return const SizedBox.shrink();
    }

    final comprasActive =
        isActive('/client/overview') ||
        isActive('/client/requests') ||
        (isActive('/client') && !isActive('/client/wallet'));
    final businessActive =
        isActive('/business') && !isActive('/business/profile');
    final searchActive =
        cleanPath == '/' || cleanPath == '/search' || cleanPath == '/discover';
    final officeActive = isActive('/office');
    final perfilActive =
        isActive('/profile') ||
        isActive('/settings') ||
        isActive('/business/profile') ||
        isActive('/client/wallet');

    final profile = ref.watch(profileProvider).value;
    final activeBiz = ref.watch(activeBusinessProvider);
    
    final photoUrl = isBusinessMode
        ? (activeBiz?.profileImage ?? profile?.photoId)
        : profile?.photoId;
    final initials = (profile?.firstName ?? '')
        .characters.firstOrNull?.toUpperCase() ?? '';

    final t = ref.watch(translationProvider).value ?? const {};

    if (!isBusinessMode) {
      return bar(
        children: [
          navItem(
            iconWidget: const Icon(HugeIcons.strokeRoundedShoppingBag01),
            label: t['nav_buy'] ?? 'Buy',
            route: '/client/overview',
            active: comprasActive,
          ),
          navItem(
            iconWidget: const Icon(HugeIcons.strokeRoundedStore01),
            label: t['nav_sell'] ?? 'Sell',
            route: '/sell',
            active: isActive('/sell'),
          ),
          navItem(
            iconWidget: const Icon(HugeIcons.strokeRoundedSearch01),
            label: t['nav_search'] ?? 'Search',
            route: '/',
            active: searchActive,
          ),
          navItem(
            // size 22 = match el icon footprint (20) sin que el avatar se
            // vea pequeño. Con size 26 desbordaba 2px el bottom nav.
            iconWidget:
                _NavAvatar(photoUrl: photoUrl, initials: initials, size: 22),
            label: t['nav_profile'] ?? 'Perfil',
            route: '/profile',
            active: perfilActive,
            onTap: () => context.push('/profile'),
            // onLongPress removido — el sheet de Options ya no existe,
            // las opciones viven inline en el /profile page.
          ),
        ],
      );
    }

    return bar(
      children: [
        navItem(
          iconWidget: const Icon(HugeIcons.strokeRoundedShoppingBag01),
          label: t['nav_buy'] ?? 'Buy',
          route: '/client/overview',
          active: comprasActive,
        ),
        navItem(
          iconWidget: const Icon(HugeIcons.strokeRoundedStore01),
          label: t['nav_sell'] ?? 'Sell',
          route: '/business',
          active: businessActive,
        ),
        navItem(
          iconWidget: const Icon(HugeIcons.strokeRoundedSearch01),
          label: t['nav_search'] ?? 'Search',
          route: '/',
          active: searchActive,
        ),
        navItem(
          iconWidget: const Icon(HugeIcons.strokeRoundedBriefcase01),
          label: t['nav_office'] ?? 'Office',
          route: '/office',
          active: officeActive,
        ),
        navItem(
          iconWidget:
              _NavAvatar(photoUrl: photoUrl, initials: initials, size: 22),
          label: t['nav_profile'] ?? 'Perfil',
          route: '/profile',
          active: perfilActive,
          onTap: () {
            if (isBusinessMode) {
              context.push('/business/profile');
            } else {
              context.push('/profile');
            }
          },
          onLongPress: () => showProfileBottomSheet(context, cleanPath),
        ),
      ],
    );
  }
}

/// Circular avatar for the navbar — shows profile photo or initials fallback.
/// Ignores [IconTheme] color so the image always renders naturally.
class _NavAvatar extends StatelessWidget {
  final String? photoUrl;
  final String initials;
  final double size;
  const _NavAvatar({this.photoUrl, required this.initials, required this.size});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasPhoto = _isUsableNetworkImageUrl(photoUrl);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isDark ? CkBnk.bnk3 : CkColors.neutral100,
        border: Border.all(
          color: isDark
              ? CkColors.white12
              : CkColors.neutral1000.withValues(alpha: 0.08),
          width: 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: hasPhoto
          ? CachedNetworkImage(
              imageUrl: photoUrl!,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.medium,
              fadeInDuration: const Duration(milliseconds: 120),
              errorWidget: (_, __, ___) => _fallback(),
              placeholder: (_, __) => _fallback(),
            )
          : _fallback(),
    );
  }

  Widget _fallback() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [CkColors.primary500, CkColors.primary700],
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        initials.isNotEmpty ? initials : '?',
        style: TextStyle(
          fontSize: size * 0.42,
          fontWeight: FontWeight.w700,
          color: CkColors.neutral0,
          height: 1,
        ),
      ),
    );
  }
}

class ModernGlassCard extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final double blur;
  final double opacity;
  final EdgeInsetsGeometry padding;
  final Color? tintColor;
  final bool border;

  const ModernGlassCard({
    super.key,
    required this.child,
    this.borderRadius = 16.0,
    this.blur = 15.0,
    this.opacity = 0.08,
    this.padding = const EdgeInsets.all(16),
    this.tintColor,
    this.border = true,
  });

  @override
  Widget build(BuildContext context) {
    return ModernGlass(
      borderRadius: borderRadius,
      blur: blur,
      opacity: opacity,
      tintColor: tintColor,
      padding: padding,
      border: border,
      child: child,
    );
  }
}

class GlassContainer extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final double blur;
  final double opacity;
  final Color? tintColor;
  final bool border;
  final double? height;
  final double? width;

  const GlassContainer({
    super.key,
    required this.child,
    this.borderRadius = 16.0,
    this.padding,
    this.blur = 15.0,
    this.opacity = 0.08,
    this.tintColor,
    this.border = true,
    this.height,
    this.width,
  });

  @override
  Widget build(BuildContext context) {
    return ModernGlass(
      height: height,
      width: width,
      borderRadius: borderRadius,
      opacity: opacity,
      blur: blur,
      padding: padding,
      tintColor: tintColor,
      border: border,
      child: child,
    );
  }
}

/// Botón moderno con glass effect
class ModernGlassButton extends StatelessWidget {
  final VoidCallback onPressed;
  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final Color? tintColor;

  const ModernGlassButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.borderRadius = 12,
    this.padding = const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
    this.tintColor,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPressed,
      child: ModernGlass(
        borderRadius: borderRadius,
        opacity: 0.1,
        tintColor: tintColor,
        padding: padding,
        child: Center(child: child),
      ),
    );
  }
}

// ==============================================================================
// 8. PROFILE & AUTH COMPONENTS (MIGRATED FROM FEATURES)
// ==============================================================================

class LoginDropdownButton extends ConsumerWidget {
  final double size;
  const LoginDropdownButton({super.key, this.size = 40});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return StreamBuilder<AuthState>(
      // Filter out `tokenRefreshed` events — they fire ~every hour
      // during a healthy session and during the SDK's internal
      // session swap `snapshot.data?.session` can briefly be null,
      // which used to flash the avatar to "Guest" mid-call. Reading
      // `currentSession` straight from the SDK below is the
      // authoritative source; the stream is only here to trigger
      // rebuilds on real identity changes.
      stream: Supabase.instance.client.auth.onAuthStateChange.where((s) {
        final e = s.event;
        return e == AuthChangeEvent.initialSession ||
            e == AuthChangeEvent.signedIn ||
            e == AuthChangeEvent.signedOut ||
            e == AuthChangeEvent.userUpdated ||
            e == AuthChangeEvent.passwordRecovery;
      }),
      builder: (context, snapshot) {
        final session =
            snapshot.data?.session ??
            Supabase.instance.client.auth.currentSession;
        final bool isLoggedIn = session != null;

        final isBusinessMode = ref.watch(userModeProvider);
        final profileState = ref.watch(profileProvider);
        final user = profileState.value;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final currentRoute = GoRouterState.of(context).uri.path;
        final isEmployeeView = currentRoute.startsWith('/employee');

        final notificationState = ref.watch(notificationProvider);
        final notificationList = notificationState.value ?? const [];
        final unreadNotifications = notificationList
            .where((n) => !n.isRead)
            .length;

        // Employee mode: get employee session data
        String? employeeInitial;
        String? employeeImage;
        if (isEmployeeView) {
          final empSession = ref.watch(employeeSessionProvider).value;
          if (empSession != null) {
            employeeInitial = empSession.employeeName.isNotEmpty
                ? empSession.employeeName[0].toUpperCase()
                : null;
            employeeImage = empSession.employeeImageUrl;
          }
        }

        // Resolve Image Source
        final activeBiz = ref.watch(activeBusinessProvider);
        String? displayImage;
        if (isEmployeeView &&
            employeeImage != null &&
            _isUsableNetworkImageUrl(employeeImage)) {
          displayImage = employeeImage;
        } else if (isLoggedIn && user != null) {
          if (isBusinessMode) {
            displayImage = activeBiz?.profileImage ?? user.photoId;
          } else {
            displayImage = user.photoId;
          }
        }

        final bool hasValidImageUrl =
            isLoggedIn &&
            displayImage != null &&
            _isUsableNetworkImageUrl(displayImage);

        return Material(
          // Added Material widget to allow InkWell to work properly
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              // Antes abria el sheet de Options; ahora navega directo al
              // profile page (donde las opciones viven inline).
              context.push('/profile');
            },
            borderRadius: BorderRadius.circular(50),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  padding: const EdgeInsets.all(2), // Border width
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: isLoggedIn
                        ? LinearGradient(
                            colors: isEmployeeView
                                ? [
                                    CkColors.success500,
                                    CkColors.success600,
                                  ] // Green gradient for Employee
                                : isBusinessMode
                                ? [
                                    Colors.purpleAccent,
                                    Colors.deepPurple,
                                  ] // Differentiate Business Border
                                : [
                                    CkColors.info500,
                                    CkColors.info300,
                                  ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : LinearGradient(
                            colors: isDark
                                ? [
                                    CkColors.neutral800,
                                    CkColors.neutral800,
                                  ]
                                : [
                                    CkColors.neutral200,
                                    CkColors.neutral100,
                                  ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                  ),
                  child: Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: CkColors.neutral1000.withValues(alpha: 0.4), // Inner bg
                      image: (hasValidImageUrl)
                          ? DecorationImage(
                              image: CachedNetworkImageProvider(displayImage),
                              fit: BoxFit.cover,
                            )
                          : null,
                    ),
                    child: (hasValidImageUrl)
                        ? null // Image is in decoration
                        : Center(
                            child: isEmployeeView && employeeInitial != null
                                ? Text(
                                    employeeInitial,
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: CkColors.neutral0,
                                    ),
                                  )
                                : Icon(
                                    isLoggedIn
                                        ? (isBusinessMode
                                              ? HugeIcons.strokeRoundedStore01
                                              : HugeIcons.strokeRoundedUser)
                                        : HugeIcons.strokeRoundedUser,
                                    color: CkColors.neutral0,
                                    size: 20,
                                  ),
                          ),
                  ),
                ),
                if (isLoggedIn && unreadNotifications > 0)
                  Positioned(
                    top: -1,
                    right: -1,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: CkColors.error500,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Theme.of(context).scaffoldBackgroundColor,
                          width: 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

void showProfileBottomSheet(BuildContext context, String currentRoute) {
  showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (context) => ProfileBottomSheet(currentRoute: currentRoute),
  );
}

class ProfileBottomSheet extends ConsumerStatefulWidget {
  final String currentRoute;
  // Altura del navbar inferior que el caller (navbar widget) nos pasa, para
  // sumar al padding bottom y que el footer no quede tapado.
  final double navbarInset;
  const ProfileBottomSheet({
    super.key,
    required this.currentRoute,
    this.navbarInset = 0,
  });

  @override
  ConsumerState<ProfileBottomSheet> createState() => _ProfileBottomSheetState();
}

class _ProfileBottomSheetState extends ConsumerState<ProfileBottomSheet>
    with SingleTickerProviderStateMixin {
  late AnimationController _animCtrl;
  late Animation<double> _fadeIn;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(vsync: this, duration: AppDurations.medium);
    _fadeIn = CurvedAnimation(parent: _animCtrl, curve: AppCurves.entrance);
    _animCtrl.forward();
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final profileState = ref.watch(profileProvider);

    // Error state
    if (profileState.hasError) {
      return ClipRRect(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.panel),
        ),
        child: Container(
          color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
          padding: const EdgeInsets.all(AppSpacing.px24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                HugeIcons.strokeRoundedAlert01,
                color: CkColors.error500,
                size: 28,
              ),
              const SizedBox(height: AppSpacing.px12),
              Text(
                'Error loading profile',
                style: TextStyle(fontFamily: 'GoogleSansFlex',
                  color: CkColors.error500,
                  fontWeight: AppTypography.semibold,
                  fontSize: AppTypography.textMd,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final isLoggedIn = ref.watch(isLoggedInProvider);

    return FadeTransition(
      opacity: _fadeIn,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.panel),
        ),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 50, sigmaY: 50),
          child: Container(
            decoration: BoxDecoration(
              color: isDark
                  ? CkBnk.bnk1.withValues(alpha: 0.92)
                  : CkColors.neutral0.withValues(alpha: 0.94),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppRadius.panel),
              ),
              border: Border(
                top: BorderSide(
                  color: isDark
                      ? CkColors.neutral0.withValues(alpha: 0.06)
                      : CkColors.neutral1000.withValues(alpha: 0.04),
                ),
              ),
            ),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.px16,
                  0,
                  AppSpacing.px16,
                  AppSpacing.px16 + widget.navbarInset,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ── Drag handle ──
                    _buildDragHandle(isDark),

                    // ── Title "Options" ──
                    _buildOptionsTitle(isDark),
                    const SizedBox(height: AppSpacing.px12),

                    if (isLoggedIn) ...[
                      // ── Lista de opciones ──
                      _buildOptionsList(context, ref, isDark),
                      const SizedBox(height: AppSpacing.px16),
                      // ── Logout ──
                      _buildLogoutTile(context, ref),
                      const SizedBox(height: AppSpacing.px16),
                      // ── Footer con version ──
                      _buildVersionFooter(isDark),
                    ] else
                      _buildGuestView(context, isDark),

                    // ── Office menu (preserved cuando estamos en /office) ──
                    if (widget.currentRoute.startsWith('/office')) ...[
                      const SizedBox(height: AppSpacing.px12),
                      _buildOfficeMenu(context, isDark),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // DRAG HANDLE
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildDragHandle(bool isDark) {
    return Center(
      child: Container(
        width: 36,
        height: 4,
        margin: const EdgeInsets.only(
          top: AppSpacing.px12,
          bottom: AppSpacing.px16,
        ),
        decoration: BoxDecoration(
          color: isDark
              ? CkColors.white12
              : CkColors.neutral1000.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(AppRadius.full),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // OPTIONS — nueva UI estilo "lista limpia" del mockup My Account/Options.
  // Cada fila usa el componente reusable DsOptionRow para que se vea igual
  // en light/dark mode y respete los tokens.
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildOptionsTitle(bool isDark) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(
        'Options',
        style: TextStyle(
          fontFamily: 'GoogleSansFlex',
          fontSize: 22,
          fontWeight: FontWeight.w800,
          color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
        ),
      ),
    );
  }

  Widget _buildOptionsList(BuildContext context, WidgetRef ref, bool isDark) {
    final walletAsync = ref.watch(walletProvider);
    final balance = walletAsync.valueOrNull?.balance ?? 0.0;
    final balanceLabel = NumberFormat.currency(
      symbol: '\$ ',
      decimalDigits: 2,
    ).format(balance);

    void closeAndGo(String route) {
      Navigator.of(context).pop();
      context.push(route);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DsOptionRow(
          icon: HugeIcons.strokeRoundedSettings01,
          label: 'Settings',
          iconColor: CkColors.info500,
          onTap: () => closeAndGo('/settings'),
        ),
        const SizedBox(height: AppSpacing.px8),
        DsOptionRow(
          icon: HugeIcons.strokeRoundedWallet01,
          label: 'Wallet',
          iconColor: CkColors.info500,
          trailing: Text(
            balanceLabel,
            style: TextStyle(
              fontFamily: 'GoogleSansFlex',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
            ),
          ),
          onTap: () => closeAndGo('/client/wallet'),
        ),
        const SizedBox(height: AppSpacing.px8),
        DsOptionRow(
          icon: HugeIcons.strokeRoundedFavourite,
          label: 'Favorites',
          iconColor: CkColors.error500,
          onTap: () => closeAndGo('/client/bookmarks'),
        ),
        const SizedBox(height: AppSpacing.px8),
        DsOptionRow(
          icon: HugeIcons.strokeRoundedUserMultiple,
          label: 'Connektions',
          iconColor: CkColors.secondary500,
          onTap: () => closeAndGo('/chats'),
        ),
        const SizedBox(height: AppSpacing.px8),
        DsOptionRow(
          icon: HugeIcons.strokeRoundedHelpCircle,
          label: 'Help & Support',
          iconColor: isDark ? CkColors.neutral400 : CkColors.neutral500,
          onTap: () => closeAndGo('/client/support'),
        ),
      ],
    );
  }

  Widget _buildLogoutTile(BuildContext context, WidgetRef ref) {
    return DsOptionRow(
      icon: HugeIcons.strokeRoundedLogout01,
      label: 'Logout',
      destructive: true,
      showLeading: false,
      showChevron: false,
      onTap: () async {
        Navigator.of(context).pop();
        await Supabase.instance.client.auth.signOut();
        if (context.mounted) context.go('/login');
      },
    );
  }

  Widget _buildVersionFooter(bool isDark) {
    final mutedColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.4)
        : CkColors.neutral500;
    return Center(
      child: Text(
        'v1.0.2  •  Connek Inc.',
        style: TextStyle(
          fontFamily: 'GoogleSansFlex',
          fontSize: 11,
          color: mutedColor,
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // USER HEADER — avatar + name + email
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildUserHeader(
    BuildContext context,
    String name,
    String email,
    String? photoUrl,
    bool isDark,
  ) {
    final isBusinessMode = ref.watch(userModeProvider);
    final gradientColors = isBusinessMode
        ? AppColors.businessGradient
        : AppColors.clientGradient;

    return Row(
      children: [
        // Avatar with gradient ring
        Container(
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: gradientColors,
            ),
          ),
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark ? CkBnk.bnk2 : CkColors.neutral100,
              border: Border.all(
                color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
                width: 2,
              ),
              image: _isUsableNetworkImageUrl(photoUrl)
                  ? DecorationImage(
                      image: CachedNetworkImageProvider(photoUrl!),
                      fit: BoxFit.cover,
                    )
                  : null,
            ),
            child: _isUsableNetworkImageUrl(photoUrl)
                ? null
                : Icon(
                    HugeIcons.strokeRoundedUser,
                    size: 22,
                    color: isDark ? CkColors.white54 : CkColors.neutral500,
                  ),
          ),
        ),
        const SizedBox(width: AppSpacing.px12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name.isNotEmpty ? name : 'User',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: AppTypography.textLg,
                  fontWeight: AppTypography.semibold,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                  height: AppTypography.leadingTight,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: AppSpacing.px2),
              Text(
                email,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: AppTypography.textSm,
                  fontWeight: AppTypography.regular,
                  color: CkColors.neutral500,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // THEME TOGGLE — segmented control with animated pill
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildThemeToggle(
    BuildContext context,
    ThemeMode themeMode,
    bool isDark,
  ) {
    final modes = [
      (ThemeMode.light, HugeIcons.strokeRoundedSun01, 'Light'),
      (ThemeMode.dark, HugeIcons.strokeRoundedMoon01, 'Dark'),
      (ThemeMode.system, HugeIcons.strokeRoundedMoon, 'System'),
    ];

    return Container(
      padding: const EdgeInsets.all(AppSpacing.px4),
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.05)
            : CkColors.neutral1000.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.06)
              : CkColors.neutral1000.withValues(alpha: 0.05),
        ),
      ),
      child: Row(
        children: modes.map((mode) {
          final isActive = mode.$1 == themeMode;
          return Expanded(
            child: GestureDetector(
              onTap: () => ref.read(themeProvider.notifier).setTheme(mode.$1),
              child: AnimatedContainer(
                duration: AppDurations.normal,
                curve: AppCurves.standard,
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.px8),
                decoration: BoxDecoration(
                  color: isActive
                      ? (isDark ? CkBnk.bnk2 : CkColors.neutral0)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  boxShadow: isActive
                      ? [
                          BoxShadow(
                            color: CkColors.neutral1000.withValues(
                              alpha: isDark ? 0.25 : 0.06,
                            ),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      mode.$2,
                      size: 15,
                      color: isActive
                          ? (isDark ? CkColors.neutral0 : CkColors.neutral1000)
                          : CkColors.neutral500,
                    ),
                    const SizedBox(width: AppSpacing.px6),
                    Text(
                      mode.$3,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: AppTypography.textSm,
                        fontWeight: isActive
                            ? AppTypography.semibold
                            : AppTypography.medium,
                        color: isActive
                            ? (isDark ? CkColors.neutral0 : CkColors.neutral1000)
                            : CkColors.neutral500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // ACCOUNTS SECTION
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildAccountsSection(
    BuildContext context,
    WidgetRef ref,
    String name,
    dynamic profile,
    bool isDark,
  ) {
    final isBusinessMode = ref.watch(userModeProvider);
    final activeAccount = ref.watch(activeAccountProvider);
    final isEmployeeMode = activeAccount is EmployeeActiveAccount;
    final isClientMode = activeAccount is ClientActiveAccount;
    final businesses = ref.watch(userBusinessesProvider);
    final staffBusinesses = ref.watch(userStaffBusinessesProvider);

    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section label
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.px8),
          child: Text(
            (t['switch_account'] ?? 'Accounts').toUpperCase(),
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: AppTypography.textXxs,
              fontWeight: AppTypography.bold,
              color: CkColors.neutral500,
              letterSpacing: AppTypography.trackingWidest,
            ),
          ),
        ),

        // Client account
        _buildAccountTile(
          context: context,
          isSelected: isClientMode,
          label: name.isEmpty ? (t['client_account'] ?? 'Personal') : name,
          subtitle: t['client_account'] ?? 'Personal Account',
          photoUrl: profile?.photoId,
          icon: HugeIcons.strokeRoundedUser,
          gradient: AppColors.clientGradient,
          onTap: () {
            final router = GoRouter.of(context);
            ref.read(activeAccountProvider.notifier).selectClient();
            router.pop();
            if (widget.currentRoute != '/client/requests') {
              router.go('/client/requests');
            }
          },
        ),

        const SizedBox(height: AppSpacing.px6),

        // Business accounts + employee mode per business
        if (businesses.isNotEmpty) ...[
          for (final biz in businesses) ...[
            _buildAccountTile(
              context: context,
              isSelected:
                  isBusinessMode &&
                  ref.watch(activeBusinessProvider)?.id == biz.id,
              label: biz.name,
              subtitle: t['business_account'] ?? 'Business Account',
              photoUrl: biz.profileImage,
              icon: HugeIcons.strokeRoundedStore01,
              gradient: AppColors.businessGradient,
              onTap: () {
                final router = GoRouter.of(context);
                ref.read(activeAccountProvider.notifier).selectBusiness(biz);
                router.pop();
                router.go('/business');
              },
            ),

            const SizedBox(height: AppSpacing.px6),
          ],

          // ── Add another business ──
          _buildAccountTile(
            context: context,
            isSelected: false,
            label: t['create_another_business'] ?? 'Crear otro negocio',
            subtitle:
                t['create_business_subtitle'] ?? 'Agrega un nuevo negocio',
            icon: HugeIcons.strokeRoundedAdd01,
            gradient: const [CkColors.primary500, CkColors.primary700],
            isAction: true,
            onTap: () {
              final router = GoRouter.of(context);
              router.pop();
              _showBusinessPreviewDemo(context, t, router);
            },
          ),
        ] else
          _buildAccountTile(
            context: context,
            isSelected: false,
            label: t['create_business_title'] ?? 'Create Business',
            subtitle: t['create_business_subtitle'] ?? 'Start selling services',
            icon: HugeIcons.strokeRoundedBuilding01,
            gradient: AppColors.businessGradient,
            isAction: true,
            onTap: () {
              final router = GoRouter.of(context);
              router.pop();
              _showBusinessPreviewDemo(context, t, router);
            },
          ),

        // Staff accounts — businesses where user works as employee
        if (staffBusinesses.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.px10),
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.px8),
            child: Text(
              'TRABAJAS EN',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: AppTypography.textXxs,
                fontWeight: AppTypography.bold,
                color: CkColors.neutral500,
                letterSpacing: AppTypography.trackingWidest,
              ),
            ),
          ),
          for (final staff in staffBusinesses)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.px6),
              child: _buildAccountTile(
                context: context,
                isSelected:
                    isEmployeeMode &&
                    (activeAccount).businessId ==
                        staff.businessId,
                label: staff.staffName.isNotEmpty ? staff.staffName : name,
                subtitle: 'Empleado de ${staff.businessName} · ${staff.role}',
                // Avatar principal: foto del NEGOCIO. Overlay: TU foto.
                photoUrl: staff.businessImage,
                overlayPhotoUrl: profile?.photoId,
                icon: HugeIcons.strokeRoundedBuilding03,
                gradient: const [CkColors.success500, CkColors.success600],
                onTap: () {
                  ref
                      .read(activeAccountProvider.notifier)
                      .selectEmployee(
                        EmployeeActiveAccount(
                          employeeId: staff.employeeId,
                          businessId: staff.businessId,
                          employeeName: staff.staffName.isNotEmpty
                              ? staff.staffName
                              : name,
                          imageUrl: profile?.photoId,
                        ),
                      );
                  Navigator.of(context).pop();
                  context.go('/employee');
                },
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildEmployeeModeSection({
    required BuildContext context,
    required WidgetRef ref,
    required int businessId,
    required bool isDark,
  }) {
    final employeesAsync = ref.watch(businessEmployeesProvider(businessId));
    final activeAccount = ref.watch(activeAccountProvider);

    return employeesAsync.when(
      loading: () => Padding(
        padding: const EdgeInsets.only(left: 16, top: 4),
        child: Row(
          children: [
            const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(strokeWidth: 1.5),
            ),
            const SizedBox(width: 6),
            Text(
              'Cargando empleados...',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 10,
                color: isDark ? CkColors.white38 : CkColors.black38,
              ),
            ),
          ],
        ),
      ),
      error: (e, __) => Padding(
        padding: const EdgeInsets.only(left: 16, top: 4),
        child: Text(
          'Error: $e',
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, color: CkColors.error500),
        ),
      ),
      data: (employees) {
        return Padding(
          padding: const EdgeInsets.only(left: 16, top: 2, bottom: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Employee tiles — styled like business account tiles
              ...employees.map((emp) {
                final empId = (emp['id'] as num).toInt();
                final empName = (emp['name'] as String?) ?? 'Empleado';
                final empImage = emp['image'] as String?;

                final isEmpActive =
                    activeAccount is EmployeeActiveAccount &&
                    activeAccount.employeeId == empId;

                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.px6),
                  child: _buildAccountTile(
                    context: context,
                    isSelected: isEmpActive,
                    label: empName,
                    subtitle: 'Employee Account',
                    photoUrl: empImage,
                    icon: HugeIcons.strokeRoundedIdentityCard,
                    gradient: const [CkColors.success500, CkColors.success600],
                    onTap: () {
                      final empAccount = EmployeeActiveAccount(
                        employeeId: empId,
                        businessId: businessId,
                        employeeName: empName,
                        imageUrl: empImage,
                      );
                      ref
                          .read(activeAccountProvider.notifier)
                          .selectEmployee(empAccount);
                      final router = GoRouter.of(context);
                      router.pop();
                      router.go('/employee');
                    },
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }

  void _showBusinessPreviewDemo(
    BuildContext context,
    Map<dynamic, dynamic> t,
    GoRouter router,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalContext) {
        return SafeArea(
          child: Container(
            margin: const EdgeInsets.fromLTRB(
              AppSpacing.px12,
              AppSpacing.px8,
              AppSpacing.px12,
              AppSpacing.px12,
            ),
            padding: const EdgeInsets.all(AppSpacing.px16),
            decoration: BoxDecoration(
              color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
              borderRadius: BorderRadius.circular(AppRadius.xl),
              border: Border.all(
                color: isDark
                    ? CkColors.white10
                    : CkColors.neutral1000.withValues(alpha: 0.08),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t['create_business_title'] ?? 'Create Business',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: AppTypography.textLg,
                    fontWeight: AppTypography.bold,
                    color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                  ),
                ),
                const SizedBox(height: AppSpacing.px6),
                Text(
                  'Así se ve tu día como negocio en Connek:',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: AppTypography.textSm,
                    fontWeight: AppTypography.regular,
                    color: CkColors.neutral500,
                  ),
                ),
                const SizedBox(height: AppSpacing.px14),
                _buildBusinessDemoExample(
                  isDark: isDark,
                  icon: HugeIcons.strokeRoundedCalendar01,
                  title: 'Bookings y agenda',
                  example:
                      'Ejemplo real: confirmas una cita, reasignas horario y notificas al cliente en segundos.',
                ),
                const SizedBox(height: AppSpacing.px8),
                _buildBusinessDemoExample(
                  isDark: isDark,
                  icon: HugeIcons.strokeRoundedFile01,
                  title: 'Solicitudes y leads',
                  example:
                      'Ejemplo real: recibes una solicitud, respondes con oferta y conviertes desde el panel de negocio.',
                ),
                const SizedBox(height: AppSpacing.px8),
                _buildBusinessDemoExample(
                  isDark: isDark,
                  icon: HugeIcons.strokeRoundedWallet01,
                  title: 'Finanzas y facturas',
                  example:
                      'Ejemplo real: emites factura, revisas cobros pendientes y sigues tu flujo de ingresos.',
                ),
                const SizedBox(height: AppSpacing.px16),
                SizedBox(
                  width: double.infinity,
                  child: ShadButton(
                    onPressed: () {
                      Navigator.of(modalContext).pop();
                      router.go('/business/create/step1');
                    },
                    child: Text(
                      t['create_business_subtitle'] ?? 'Start selling services',
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBusinessDemoExample({
    required bool isDark,
    required IconData icon,
    required String title,
    required String example,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.px12),
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.03)
            : CkColors.neutral1000.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.08)
              : CkColors.neutral1000.withValues(alpha: 0.08),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: AppColors.businessGradient,
              ),
            ),
            child: const Icon(
              HugeIcons.strokeRoundedStore01,
              size: 18,
              color: CkColors.neutral0,
            ),
          ),
          const SizedBox(width: AppSpacing.px10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      icon,
                      size: 14,
                      color: isDark
                          ? CkColors.neutral300
                          : CkColors.neutral600,
                    ),
                    const SizedBox(width: AppSpacing.px6),
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: AppTypography.textSm,
                          fontWeight: AppTypography.semibold,
                          color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.px4),
                Text(
                  example,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: AppTypography.textXs,
                    fontWeight: AppTypography.regular,
                    color: CkColors.neutral500,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAccountTile({
    required BuildContext context,
    required bool isSelected,
    required String label,
    required String subtitle,
    String? photoUrl,
    String? overlayPhotoUrl,
    required IconData icon,
    required List<Color> gradient,
    required VoidCallback onTap,
    bool isAction = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bgColor = isSelected
        ? (isDark
              ? CkColors.neutral0.withValues(alpha: 0.06)
              : CkColors.neutral1000.withValues(alpha: 0.03))
        : Colors.transparent;

    final borderColor = isSelected
        ? (isDark
              ? CkColors.white10
              : CkColors.neutral1000.withValues(alpha: 0.08))
        : (isDark
              ? CkColors.neutral0.withValues(alpha: 0.05)
              : CkColors.neutral1000.withValues(alpha: 0.06));

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppDurations.normal,
        curve: AppCurves.standard,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.px12,
          vertical: AppSpacing.px10,
        ),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          children: [
            // Avatar with gradient accent + opcional overlay (mini foto)
            SizedBox(
              width: 40,
              height: 40,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: isSelected
                          ? LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: gradient,
                            )
                          : null,
                      color: isSelected
                          ? null
                          : (isDark
                              ? CkBnk.bnk2
                              : CkColors.neutral200),
                      image: _isUsableNetworkImageUrl(photoUrl)
                          ? DecorationImage(
                              image: CachedNetworkImageProvider(photoUrl!),
                              fit: BoxFit.cover,
                            )
                          : null,
                    ),
                    child: _isUsableNetworkImageUrl(photoUrl)
                        ? null
                        : Icon(
                            icon,
                            size: 20,
                            color: isSelected
                                ? CkColors.neutral0
                                : (isDark
                                    ? CkColors.neutral400
                                    : CkColors.neutral600),
                          ),
                  ),
                  if (_isUsableNetworkImageUrl(overlayPhotoUrl))
                    Positioned(
                      bottom: -4,
                      right: -4,
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDark
                                ? CkBnk.bnk1
                                : CkColors.neutral0,
                            width: 2,
                          ),
                          image: DecorationImage(
                            image:
                                CachedNetworkImageProvider(overlayPhotoUrl!),
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.px12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: AppTypography.textMd,
                      fontWeight: isSelected
                          ? AppTypography.semibold
                          : AppTypography.medium,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: AppSpacing.px2),
                  Text(
                    subtitle,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: AppTypography.textXs,
                      color: CkColors.neutral500,
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: gradient,
                  ),
                ),
                child: const Icon(
                  HugeIcons.strokeRoundedCheckmarkCircle01,
                  size: 14,
                  color: CkColors.neutral0,
                ),
              )
            else if (isAction)
              Icon(
                HugeIcons.strokeRoundedArrowRight01,
                size: 14,
                color: CkColors.neutral500,
              )
            else
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDark
                        ? CkColors.white12
                        : CkColors.black12,
                    width: 1.5,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // LANGUAGE SECTION
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildLanguageSection(
    BuildContext context,
    WidgetRef ref,
    bool isDark,
  ) {
    final currentLocale = ref.watch(localeProvider);
    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};

    final langs = [
      ('en', 'EN', '🇺🇸'),
      ('es', 'ES', '🇪🇸'),
      ('fr', 'FR', '🇫🇷'),
      ('ru', 'RU', '🇷🇺'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.px8),
          child: Text(
            (t['menu_language'] ?? 'Language').toUpperCase(),
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: AppTypography.textXxs,
              fontWeight: AppTypography.bold,
              color: CkColors.neutral500,
              letterSpacing: AppTypography.trackingWidest,
            ),
          ),
        ),
        Row(
          children: langs.map((lang) {
            final isActive = currentLocale == lang.$1;
            return Expanded(
              child: GestureDetector(
                onTap: () =>
                    ref.read(localeProvider.notifier).setLocale(lang.$1),
                child: AnimatedContainer(
                  duration: AppDurations.normal,
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.px8),
                  decoration: BoxDecoration(
                    color: isActive
                        ? (isDark
                              ? CkColors.neutral0.withValues(alpha: 0.08)
                              : CkColors.neutral1000.withValues(alpha: 0.04))
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(
                      color: isActive
                          ? (isDark
                                ? CkColors.neutral0.withValues(alpha: 0.14)
                                : CkColors.neutral1000.withValues(alpha: 0.10))
                          : (isDark
                                ? CkColors.neutral0.withValues(alpha: 0.05)
                                : CkColors.neutral1000.withValues(alpha: 0.06)),
                    ),
                  ),
                  child: Column(
                    children: [
                      Text(lang.$3, style: const TextStyle(fontSize: 18)),
                      const SizedBox(height: AppSpacing.px4),
                      Text(
                        lang.$2,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: AppTypography.textXxs,
                          fontWeight: isActive
                              ? AppTypography.bold
                              : AppTypography.medium,
                          color: isActive
                              ? (isDark ? CkColors.neutral0 : CkColors.neutral1000)
                              : CkColors.neutral500,
                          letterSpacing: AppTypography.trackingWide,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // FOOTER ACTIONS — settings, logout
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildFooterActions(BuildContext context, bool isDark) {
    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};

    final dividerColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.06)
        : CkColors.neutral1000.withValues(alpha: 0.06);

    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.03)
            : CkColors.neutral1000.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.05)
              : CkColors.neutral1000.withValues(alpha: 0.05),
        ),
      ),
      child: Column(
        children: [
          _buildActionRow(
            icon: HugeIcons.strokeRoundedSettings01,
            label: t['settings'] ?? 'Settings',
            isDark: isDark,
            onTap: () {
              final router = GoRouter.of(context);
              router.pop();
              router.push('/profile?tab=settings');
            },
          ),
          Divider(
            height: 1,
            thickness: 0.5,
            color: dividerColor,
            indent: AppSpacing.px48,
          ),
          _buildActionRow(
            icon: HugeIcons.strokeRoundedLogout01,
            label: t['logout'] ?? 'Log out',
            isDark: isDark,
            isDestructive: true,
            onTap: () async {
              final router = GoRouter.of(context);
              await Supabase.instance.client.auth.signOut();
              if (context.mounted) {
                router.pop();
                router.go('/');
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildActionRow({
    required IconData icon,
    required String label,
    required bool isDark,
    required VoidCallback onTap,
    bool isDestructive = false,
  }) {
    final color = isDestructive
        ? CkColors.error500
        : (isDark ? CkColors.neutral400 : CkColors.neutral600);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.px12,
            vertical: AppSpacing.px12,
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color:
                      (isDestructive
                              ? CkColors.error500
                              : CkColors.neutral500)
                          .withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(icon, size: 17, color: color),
              ),
              const SizedBox(width: AppSpacing.px12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: AppTypography.textMd,
                    fontWeight: AppTypography.medium,
                    color: isDestructive
                        ? CkColors.error500
                        : (isDark ? CkColors.neutral0 : CkColors.neutral1000),
                  ),
                ),
              ),
              Icon(
                HugeIcons.strokeRoundedArrowRight01,
                size: 20,
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.15)
                    : CkColors.neutral1000.withValues(alpha: 0.15),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // GUEST VIEW
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildGuestView(BuildContext context, bool isDark) {
    final dividerColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.06)
        : CkColors.neutral1000.withValues(alpha: 0.06);

    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.03)
            : CkColors.neutral1000.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.05)
              : CkColors.neutral1000.withValues(alpha: 0.05),
        ),
      ),
      child: Column(
        children: [
          _buildActionRow(
            icon: HugeIcons.strokeRoundedLogin01,
            label: 'Log In',
            isDark: isDark,
            onTap: () {
              context.pop();
              context.push('/login');
            },
          ),
          Divider(
            height: 1,
            thickness: 0.5,
            color: dividerColor,
            indent: AppSpacing.px48,
          ),
          _buildActionRow(
            icon: HugeIcons.strokeRoundedUserAdd01,
            label: 'Register',
            isDark: isDark,
            onTap: () {
              context.pop();
              context.push('/register');
            },
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // OFFICE MENU (contextual)
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildOfficeMenu(BuildContext context, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.03)
            : CkColors.neutral1000.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.05)
              : CkColors.neutral1000.withValues(alpha: 0.05),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.px12,
              AppSpacing.px12,
              AppSpacing.px12,
              AppSpacing.px6,
            ),
            child: Text(
              'OFFICE',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: AppTypography.textXxs,
                fontWeight: AppTypography.bold,
                color: CkColors.neutral500,
                letterSpacing: AppTypography.trackingWidest,
              ),
            ),
          ),
          _buildActionRow(
            icon: HugeIcons.strokeRoundedDashboardSquare01,
            label: 'Overview',
            isDark: isDark,
            onTap: () => context.pop(),
          ),
          Divider(
            height: 1,
            thickness: 0.5,
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.06)
                : CkColors.neutral1000.withValues(alpha: 0.06),
            indent: AppSpacing.px48,
          ),
          _buildActionRow(
            icon: HugeIcons.strokeRoundedChartHistogram,
            label: 'Reports',
            isDark: isDark,
            onTap: () => context.pop(),
          ),
          Divider(
            height: 1,
            thickness: 0.5,
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.06)
                : CkColors.neutral1000.withValues(alpha: 0.06),
            indent: AppSpacing.px48,
          ),
          _buildActionRow(
            icon: HugeIcons.strokeRoundedUserGroup,
            label: 'Team',
            isDark: isDark,
            onTap: () => context.pop(),
          ),
        ],
      ),
    );
  }
}
