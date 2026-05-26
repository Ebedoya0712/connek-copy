import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/core/ui/componentes/widgets/layout_provider.dart';
import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/features/auth/providers/user_mode_provider.dart';
import 'package:connek_frontend/routes/app_router.dart'
    show
        isInnerModalOpenProvider,
        quickActionsTriggerProvider,
        subAppBarCollapsedProvider;
import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/features/notifications/presentation/providers/notification_provider.dart';
import 'package:connek_frontend/features/chat/presentation/providers/chat_provider.dart';
import 'package:connek_frontend/features/office/providers/office_provider.dart';
import 'layout.dart' show LoginDropdownButton, ModernGlass;
import 'pill_menu_widget.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ═══════════════════════════════════════════════════════════════════════════════
// HeaderConfig — per-route header configuration
//
// Add entries to [_registry] for routes that deviate from the defaults.
// Access from any widget via `HeaderConfig.of(context)`.
// ═══════════════════════════════════════════════════════════════════════════════

class HeaderConfig {
  final bool showHeader;
  final bool showPillMenu;
  final bool pinHeader;
  final bool forceBackButton;
  /// Esconde la fila superior (logo + acciones) pero mantiene el pill
  /// menu por debajo. Se usa en /business para que la navegación entre
  /// tabs (Resumen, Clientes, Agenda…) siga visible sin la chrome de
  /// arriba.
  final bool hideTopRow;

  const HeaderConfig({
    this.showHeader = true,
    this.showPillMenu = false,
    this.pinHeader = false,
    this.forceBackButton = false,
    this.hideTopRow = false,
  });

  const HeaderConfig.hidden()
    : showHeader = false,
      showPillMenu = false,
      pinHeader = false,
      forceBackButton = false,
      hideTopRow = false;

  bool get showActions => !pinHeader;

  // ── Route tables ──────────────────────────────────────────────────────────

  static const List<String> hiddenRoutes = [
    // Auth
    '/login', '/register', '/forgot-password',
    '/confirm-phone', '/verify-email',
    // Search
    '/search',
    // Notifications
    '/notifications',
    // Chat list + conversations
    '/chats',
    '/chats/:id',
    // Client wallet — has its own header
    '/client/wallet',
    // Client request creation — has its own purple hero/header
    '/client/request',
    // Business profile — banner/hero a pantalla completa, no
    // queremos el appbar global ni el pill menu de /business encima.
    // El usuario lo quiso desvincular del modo sell.
    '/business/profile',
    // Pending invites — has its own header
    '/office/staff/pending',
    // Public business profile
    '/public/business/:id',
    // Legal
    '/legal/privacy',
    // Overlays / calls
    '/call/:id',
    // Business create wizard
    '/business/create',
    // AI bots settings
    '/office/settings-greg', '/office/settings-luci',
    // Client support
    '/client/support',
    // Employee — usa su propio AppBar
    '/employee',
  ];

  static const List<String> pillMenuRoutes = [
    '/client',
    '/office',
    '/business',
  ];

  /// Top-level tabs within each pill-menu group.
  /// These use default back-button behaviour (Navigator.canPop).
  static const Set<String> mainTabRoutes = {
    // Client
    '/client', '/client/overview', '/client/booking',
    '/client/requests', '/client/invoices', '/client/bookmarks',
    // Business
    '/business', '/business/leads', '/business/clients',
    '/business/agenda',
    '/business/sales', '/business/services',
    '/business/add-services', '/business/social',
  };

  static const Set<String> pinnedRoutes = {
    '/profile/business-verification',
    '/profile/business-settings',
  };

  static const List<String> onlyHeaderRoutes = [
    '/',
    '/discover',
    '/chats',
    '/settings',
    '/profile',
    '/user/:id',
    '/legal/terms',
    '/payments',
    '/sell',
  ];

  // ── Lookup ────────────────────────────────────────────────────────────────

  /// Resolve the full header config for the current route.
  /// Returns [HeaderConfig.hidden] if called outside the GoRouter tree
  /// (e.g. pages pushed via Navigator.push).
  static HeaderConfig of(BuildContext context) {
    final String location;
    try {
      location = GoRouterState.of(context).uri.path;
    } catch (_) {
      return const HeaderConfig.hidden();
    }

    // 1. Hidden routes — no header at all.
    // Guard explícito para /public/* — la pantalla pública del business
    // (BusinessPublicProfilePage) ya pinta su propio overlay con back +
    // bookmark, por lo que el AppBar global no debe verse encima.
    if (location.startsWith('/public/')) {
      return const HeaderConfig.hidden();
    }
    for (final pattern in hiddenRoutes) {
      if (_matches(pattern, location)) return const HeaderConfig.hidden();
    }

    // 2. Pinned routes — header stuck, no actions, back button
    if (pinnedRoutes.contains(location)) {
      return const HeaderConfig(pinHeader: true, forceBackButton: true);
    }

    // 3a. Sub-routes that live under pill-menu prefixes but show header only
    const noPillSubRoutes = {
      '/office/safe-storage',
    };
    if (noPillSubRoutes.contains(location)) {
      return const HeaderConfig(forceBackButton: true);
    }

    // 3. Pill-menu groups — show menu; force back on sub-routes
    for (final prefix in pillMenuRoutes) {
      if (_matches(prefix, location)) {
        return HeaderConfig(
          showPillMenu: true,
          forceBackButton: !mainTabRoutes.contains(location),
        );
      }
    }

    // 4. Employee routes (no pill menu, but has main tabs)
    if (location.startsWith('/employee')) {
      return HeaderConfig(forceBackButton: !mainTabRoutes.contains(location));
    }

    // 5. Settings — always show back
    if (location.startsWith('/settings')) {
      return const HeaderConfig(forceBackButton: true);
    }

    // 6. Profile — back on sub-pages only
    if (location.startsWith('/profile')) {
      return const HeaderConfig(forceBackButton: true);
    }

    // 7. Chat list — back button
    if (location == '/chats') {
      return const HeaderConfig(forceBackButton: true);
    }

    // 8. Default — header only
    return const HeaderConfig();
  }

  static bool _matches(String pattern, String path) {
    final regex = pattern.replaceAllMapped(RegExp(r':(\w+)'), (m) => r'[^/]+');
    return RegExp('^$regex(/|\$)').hasMatch(path);
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// AppHeaderWidget — self-contained floating header
//
// Drop this anywhere in a Stack. It reads location, auth state, screen size,
// and all needed providers internally. Zero configuration required.
// ═══════════════════════════════════════════════════════════════════════════════

class AppHeaderWidget extends ConsumerStatefulWidget {
  const AppHeaderWidget({super.key});

  @override
  ConsumerState<AppHeaderWidget> createState() => _AppHeaderWidgetState();
}

class _AppHeaderWidgetState extends ConsumerState<AppHeaderWidget> {
  // ── Derived state ──────────────────────────────────────────────────────────

  String _cleanLocation(BuildContext context) {
    try {
      return GoRouterState.of(context).uri.path;
    } catch (_) {
      return '/';
    }
  }

  bool get _isLoggedIn => Supabase.instance.client.auth.currentSession != null;

  bool _isMobile(BuildContext context) =>
      MediaQuery.of(context).size.width < 900;

  // ── Pill-menu builder ──────────────────────────────────────────────────────

  ({Widget? bottomWidget, int selectedIndex}) _buildMenu(
    String cleanLocation,
    Map<String, String> t,
  ) {
    final isBusinessView = cleanLocation.startsWith('/business');
    final isOfficeView = cleanLocation.startsWith('/office');
    final isClientView = cleanLocation.startsWith('/client');

    if (isClientView) {
      final tabs = <Map<String, dynamic>>[
        {
          'label': t['tab_overview'] ?? 'Overview',
          'route': '/client/overview',
          'icon': HugeIcons.strokeRoundedDashboardSquare01,
        },
        {
          'label': t['tab_requests'] ?? 'Request',
          'route': '/client/requests',
          'icon': HugeIcons.strokeRoundedTask01,
        },
        {
          'label': t['tab_bookings'] ?? 'Bookings',
          'route': '/client/booking',
          'icon': HugeIcons.strokeRoundedCalendar01,
        },
        {
          'label': t['tab_invoices'] ?? 'Invoices',
          'route': '/client/invoices',
          'icon': HugeIcons.strokeRoundedReceiptDollar,
        },
        {
          'label': t['tab_bookmarks'] ?? 'Guardados',
          'route': '/client/bookmarks',
          'icon': HugeIcons.strokeRoundedBookmark02,
        },
      ];
      final selectedIndex = _resolveTabIndex(tabs, cleanLocation);
      return (
        bottomWidget: Builder(
          builder: (context) => PillMenuWidget(
            asAppBarExtension: true,
            selectedIndex: selectedIndex,
            items: tabs,
            onTabSelected: (index) {
              final route = tabs[index]['route'] as String;
              context.go(route);
            },
          ),
        ),
        selectedIndex: selectedIndex,
      );
    }

    if (isBusinessView) {
      final tabs = <Map<String, dynamic>>[
        {
          'icon': HugeIcons.strokeRoundedDashboardSquare01,
          'label': t['biz_menu_overview'] ?? 'Overview',
          'route': '/business',
        },
        {
          'icon': HugeIcons.strokeRoundedUserGroup,
          'label': t['biz_menu_clients'] ?? 'Clients',
          'route': '/business/clients',
        },
        {
          'icon': HugeIcons.strokeRoundedCalendar03,
          'label': t['biz_menu_agenda'] ?? 'Agenda',
          'route': '/business/agenda',
        },
        {
          'icon': HugeIcons.strokeRoundedReceiptDollar,
          'label': t['biz_menu_sales'] ?? 'Sales',
          'route': '/business/sales',
        },
        {
          'icon': HugeIcons.strokeRoundedPenTool01,
          'label': t['biz_menu_services'] ?? 'Services',
          'route': '/business/services',
        },
        // Social tab oculto temporalmente — la ruta `/business/social`
        // sigue activa, sólo no aparece en el pill menu. Descomentar
        // para devolverlo a la nav.
        // {
        //   'icon': HugeIcons.strokeRoundedImage02,
        //   'label': t['biz_menu_social'] ?? 'Social',
        //   'route': '/business/social',
        // },
      ];
      int selectedIndex = 0;
      for (int i = 0; i < tabs.length; i++) {
        final r = tabs[i]['route'] as String;
        if (cleanLocation == r ||
            (r != '/business' && cleanLocation.startsWith(r))) {
          selectedIndex = i;
          break;
        }
      }
      if (cleanLocation.startsWith('/business/add-services')) selectedIndex = 4;

      return (
        bottomWidget: Builder(
          builder: (context) => PillMenuWidget(
            asAppBarExtension: true,
            selectedIndex: selectedIndex,
            items: tabs,
            onTabSelected: (index) {
              final route = tabs[index]['route'] as String;
              context.go(route);
            },
          ),
        ),
        selectedIndex: selectedIndex,
      );
    }

    if (isOfficeView) {
      final selectedIndex = ref.watch(officeSelectedIndexProvider);
      final tabs = <Map<String, dynamic>>[
        {
          'icon': HugeIcons.strokeRoundedBriefcase01,
          'label': t['office_tab_jobs'] ?? 'Jobs',
        },
        {
          'icon': HugeIcons.strokeRoundedFolder01,
          'label': t['office_tab_assets'] ?? 'Assets',
        },
        {
          'icon': HugeIcons.strokeRoundedCloud,
          'label': t['office_tab_storage'] ?? 'Storage',
        },
        {
          'icon': HugeIcons.strokeRoundedRobot01,
          'label': t['office_tab_bots'] ?? 'Staff',
        },
        {
          'icon': HugeIcons.strokeRoundedStore01,
          'label': t['office_tab_marketplace'] ?? 'Marketplace',
        },
      ];
      return (
        bottomWidget: Builder(
          builder: (context) => PillMenuWidget(
            asAppBarExtension: true,
            selectedIndex: selectedIndex,
            items: tabs,
            onTabSelected: (index) {
              ref.read(officeSelectedIndexProvider.notifier).updateIndex(index);
              if (cleanLocation != '/office') {
                context.go('/office');
              }
            },
          ),
        ),
        selectedIndex: selectedIndex,
      );
    }

    return (bottomWidget: null, selectedIndex: 0);
  }

  // ── Back navigation ────────────────────────────────────────────────────────

  void _handleBackNavigation(String cleanLocation) {
    if (Navigator.of(context).canPop()) {
      context.pop();
    } else if (cleanLocation.startsWith('/profile') ||
        cleanLocation.startsWith('/settings') ||
        cleanLocation.startsWith('/client/wallet')) {
      context.go('/profile');
    } else if (cleanLocation.startsWith('/client/support')) {
      context.go('/profile');
    } else if (cleanLocation.startsWith('/client')) {
      context.go('/client/overview');
    } else if (cleanLocation.startsWith('/business')) {
      context.go('/business');
    } else if (cleanLocation.startsWith('/office')) {
      context.go('/office');
    } else {
      context.go('/');
    }
  }

  // ── Tab index resolution ───────────────────────────────────────────────────

  int _resolveTabIndex(List<Map<String, dynamic>> tabs, String location) {
    final cleanLocation = location.split('?').first;
    const aliasToTab = {'/client/checkout': '/client/booking'};
    final effectiveLocation = aliasToTab[cleanLocation] ?? cleanLocation;

    int bestMatchIndex = 0;
    int bestMatchLength = -1;

    for (var i = 0; i < tabs.length; i++) {
      final route = tabs[i]['route'] as String;
      if (effectiveLocation == route) return i;
      if (effectiveLocation.startsWith(route)) {
        if (route == '/' && bestMatchLength > 0) continue;
        if (route.length > bestMatchLength) {
          bestMatchLength = route.length;
          bestMatchIndex = i;
        }
      }
    }
    return bestMatchIndex;
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final cleanLocation = _cleanLocation(context);
    final isLoggedIn = _isLoggedIn;
    final isMobile = _isMobile(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isInnerModalOpen = ref.watch(isInnerModalOpenProvider);
    final isNavbarVisible = ref.watch(navbarVisibilityProvider);
    final scrollOffset = ref.watch(scrollOffsetProvider);
    final t = ref.watch(translationProvider).value ?? <String, String>{};

    // Intensidad del glass según scroll: 0 (top) → 1 (después de 100px).
    final glassIntensity = (scrollOffset / 100.0).clamp(0.0, 1.0);
    debugPrint('🔵 AppHeaderWidget.build location=$cleanLocation hash=$hashCode');

    // Not logged in and not on home/search — no header at all.
    if (!isLoggedIn && cleanLocation != '/' && cleanLocation != '/search') {
      return const SizedBox.shrink();
    }

    final config = HeaderConfig.of(context);
    if (!config.showHeader) return const SizedBox.shrink();

    // Office: hide header on desktop when logged in
    if (cleanLocation.startsWith('/office') && !isMobile && isLoggedIn) {
      return const SizedBox.shrink();
    }

    // /profile (cliente o business) ya tiene su propio hero / banner a
    // pantalla completa. El AppBar global encima estorba — el usuario
    // lo quiere fuera en cualquier modo.
    if (cleanLocation == '/profile') {
      return const SizedBox.shrink();
    }

    final showBackButton =
        config.forceBackButton || Navigator.of(context).canPop();
    final isOfficeView = cleanLocation.startsWith('/office');
    final isHomePage = cleanLocation == '/';
    final isDiscoverMode = isHomePage && ref.watch(discoverModeProvider);
    final subAppBarCollapsed = ref.watch(subAppBarCollapsedProvider);
    final menu = (config.showPillMenu && !subAppBarCollapsed)
        ? _buildMenu(cleanLocation, t)
        : (bottomWidget: null, selectedIndex: 0);

    // Clear the notch / status bar but keep the gap tight. We cap at 24px so
    // wide web/desktop mobile simulations (which report bigger insets) don't
    // leave an obvious black band above the glass pill.
    final statusBarHeight = MediaQuery.paddingOf(context).top;
    final topInset = statusBarHeight.clamp(0.0, 24.0) + 2.0;
    final hiddenOffset = -(statusBarHeight + 200);

    // En discover mode, forzar TOTAL transparencia (sin blur, sin color,
    // sin border). El header solo deja pasar los íconos sobre el contenido.
    final effectiveGlass = isDiscoverMode ? 0.0 : glassIntensity;

    return AnimatedPositioned(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      top: (config.pinHeader || isNavbarVisible) ? 0 : hiddenOffset,
      left: (!isMobile && isLoggedIn) ? 220.0 : 0,
      right: 0,
      // Edge-to-edge: blur progresivo con franjas físicas usando
      // ClipPath. Cada franja es un BackdropFilter independiente recortado
      // a esa zona vertical específica → distorsión real graduada.
      child: ClipRect(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(
            sigmaX: (16.0 * effectiveGlass).clamp(0.0, 16.0),
            sigmaY: (16.0 * effectiveGlass).clamp(0.0, 16.0),
          ),
          child: Container(
            decoration: BoxDecoration(
              // Glass sutil — los iconos ya tienen su propio tile de fondo
              // así que el header puede ser apenas un velo translúcido
              // sin perder identidad.
              color: isDark
                  ? CkBnk.bnk1.withValues(alpha: 0.55 * effectiveGlass)
                  : CkColors.neutral0.withValues(alpha: 0.55 * effectiveGlass),
              border: isDiscoverMode
                  ? null
                  : Border(
                      bottom: BorderSide(
                        color: isDark
                            ? CkColors.neutral0.withValues(alpha: 0.10 * effectiveGlass)
                            : CkColors.neutral1000.withValues(alpha: 0.06 * effectiveGlass),
                        width: 0.5,
                      ),
                    ),
            ),
            child: Padding(
              // topInset = clamped status bar inset; +40 lowers the header
              // contents so the back button + logo + actions sit further
              // below the notch, matching the requested 30px-down feel.
              padding: EdgeInsets.fromLTRB(27, topInset + 40, 27, 8),
              child: _HeaderContent(
                showBackButton: showBackButton,
                showActions: config.showActions,
                hideTopRow: config.hideTopRow,
                cleanLocation: cleanLocation,
                isDark: isDark,
                isMobile: isMobile,
                isLoggedIn: isLoggedIn,
                isDiscoverMode: isDiscoverMode,
                bottomWidget: menu.bottomWidget,
                onBack: () => _handleBackNavigation(cleanLocation),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// Inner widgets (private to this file)
// ═══════════════════════════════════════════════════════════════════════════════



class _HeaderContent extends StatelessWidget {
  final bool showBackButton;
  final bool showActions;
  final bool hideTopRow;
  final String cleanLocation;
  final bool isDark;
  final bool isMobile;
  final bool isLoggedIn;
  final bool isDiscoverMode;
  final Widget? bottomWidget;
  final VoidCallback onBack;

  const _HeaderContent({
    required this.showBackButton,
    required this.showActions,
    this.hideTopRow = false,
    required this.cleanLocation,
    required this.isDark,
    required this.isMobile,
    required this.isLoggedIn,
    this.isDiscoverMode = false,
    required this.bottomWidget,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!hideTopRow)
            SizedBox(
              height: AppComponents.appBarHeaderHeight,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // El back-arrow se reemplazó por el logo de Connek a
                  // pedido del usuario: el logo siempre aparece como
                  // ancla visual y, si hay algo a lo que volver, hace
                  // back; si no, navega a home.
                  if (isMobile || showBackButton)
                    _buildLogo(
                      context,
                      // En home (`/`) el hero es SIEMPRE dark (#26262B)
                      // sin importar el tema → forzamos logo/iconos al
                      // tono claro porque negros sobre fondo negro se
                      // pierden. Discover ya tenía la misma lógica.
                      isDark || isDiscoverMode || cleanLocation == '/',
                      onTap: showBackButton ? onBack : null,
                    ),
                  const Spacer(),
                  if (showActions)
                    _ActionButtons(
                      isDark: isDiscoverMode || cleanLocation == '/'
                          ? true
                          : isDark,
                      isLoggedIn: isLoggedIn,
                      isDiscoverMode: isDiscoverMode,
                    ),
                ],
              ),
            ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: bottomWidget == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: bottomWidget!,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildLogo(
    BuildContext context,
    bool isDark, {
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap ?? () => context.go('/'),
      child: Padding(
        padding: const EdgeInsets.only(left: 4),
        child: SizedBox(
          height: 34,
          child: Image.asset(
            isDark
                ? 'assets/images/conneck_logo_white.png'
                : 'assets/images/conneck_logo_dark.png',
            fit: BoxFit.contain,
            errorBuilder: (ctx, e, _) => Text(
              'C',
              style: TextStyle(
                color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                fontSize: 22,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Action buttons (notifications, messages, profile) ────────────────────────

class _ActionButtons extends ConsumerWidget {
  final bool isDark;
  final bool isLoggedIn;
  final bool isDiscoverMode;

  const _ActionButtons({
    required this.isDark,
    required this.isLoggedIn,
    this.isDiscoverMode = false,
  });

  Widget build(BuildContext context, WidgetRef ref) {
    // Total unread notifications (strictly excluding chats/messages)
    final unreadCount = ref.watch(unreadNotificationCountProvider);

    // Total unread messages across all 1:1 + group chats — same enrichment
    // path that drives the per-chat badge in the chat list, summed up here
    // so the message icon mirrors the bell.
    final chats = ref.watch(chatProvider).value ?? const [];
    final unreadMessages = chats.fold<int>(
      0,
      (sum, c) => sum + c.unreadCount,
    );

    final isBusinessMode = ref.watch(userModeProvider) == true;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isLoggedIn) ...[
          // Botón "+" (acciones rápidas) — solo en modo business; las opciones
          // (Reserva, Servicio, Lead, Factura, Cotización, etc.) son del
          // empresario, no del cliente.
          // `prominent: true` → círculo blanco sólido con icono oscuro,
          // para que destaque sobre el glass del header.
          if (isBusinessMode)
            _HeaderIconButton(
              icon: HugeIcons.strokeRoundedAdd01,
              isDark: isDark,
              prominent: true,
              onTap: () =>
                  ref.read(quickActionsTriggerProvider.notifier).state++,
            ),
          if (isDiscoverMode)
            _HeaderIconButton(
              icon: HugeIcons.strokeRoundedSearch01,
              isDark: true,
              onTap: () => context.push('/search'),
            ),
          // Mensajes (con badge numérico para chats)
          _HeaderIconButton(
            icon: HugeIcons.strokeRoundedMessage01,
            badge: unreadMessages > 0 ? unreadMessages : null,
            isDark: isDark,
            onTap: () => context.push('/chats'),
          ),
          const SizedBox(width: 2),
          // Notificaciones (con badge numérico azul)
          _HeaderIconButton(
            icon: HugeIcons.strokeRoundedNotification01,
            badge: unreadCount > 0 ? unreadCount : null,
            isDark: isDark,
            onTap: () => context.push('/notifications'),
          ),
          const SizedBox(width: 2),
          // Menú hamburguesa (toggle del sub-app-bar)
          _HeaderIconButton(
            icon: HugeIcons.strokeRoundedMenu01,
            isDark: isDark,
            onTap: () {
              final notifier = ref.read(subAppBarCollapsedProvider.notifier);
              notifier.state = !notifier.state;
            },
          ),
          const SizedBox(width: 4),
        ] else ...[
          // Not logged in → show Sign in + Sign up buttons
          _AuthTextBtn(
            label: 'Sign in',
            onTap: () => context.push('/login'),
            isPrimary: false,
            isDark: isDark,
          ),
          const SizedBox(width: 6),
          _AuthTextBtn(
            label: 'Sign up',
            onTap: () => context.push('/register'),
            isPrimary: true,
            isDark: isDark,
          ),
          const SizedBox(width: 4),
        ],
      ],
    );
  }
}

// ── Auth text buttons (for non-authed header) ───────────────────────────────

class _AuthTextBtn extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool isPrimary;
  final bool isDark;

  const _AuthTextBtn({
    required this.label,
    required this.onTap,
    required this.isPrimary,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          gradient: isPrimary
              ? const LinearGradient(colors: [CkColors.primary500, CkColors.primary600])
              : null,
          color: isPrimary
              ? null
              : (isDark
                  ? CkColors.neutral0.withValues(alpha: 0.08)
                  : CkColors.neutral1000.withValues(alpha: 0.05)),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: isPrimary
                ? CkColors.neutral0
                : (isDark ? CkColors.neutral0 : CkColors.black87),
          ),
        ),
      ),
    );
  }
}

// ── Header icon button ───────────────────────────────────────────────────────

class _HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final int? badge;
  final bool isDark;
  final bool isActive;

  /// Cuando `true` el botón se pinta como **CTA primario**: círculo
  /// blanco sólido con icono oscuro adentro. Pensado para el botón "+"
  /// del business mode que debe destacar del resto.
  final bool prominent;
  final VoidCallback? onTap;

  const _HeaderIconButton({
    required this.icon,
    required this.isDark,
    this.badge,
    this.isActive = false,
    this.prominent = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // Color del icono: en dark mode full white, en light full negro 87%.
    // Los iconos strokeRounded son finos — sin background propio se
    // pierden contra el glass. Por eso cada botón tiene un círculo
    // de bg que se identifica como "button" en ambos modos.
    // Subimos la alpha del tile (dark 0.10 → 0.16, light 0.05 → 0.08)
    // para que chat / bell / menú se vean nítidos desde el primer pixel.
    final color = prominent
        ? CkBnk.bnk1
        : (isDark ? CkColors.neutral0 : CkColors.neutral1000);
    final tileBg = prominent
        ? CkColors.neutral0
        : (isDark
            ? CkColors.neutral0.withValues(alpha: 0.16)
            : CkColors.neutral1000.withValues(alpha: 0.08));
    final activeColor = CkColors.error500; // red when active (recording)
    Widget button = Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(100),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: tileBg,
            shape: BoxShape.circle,
            boxShadow: prominent
                ? [
                    BoxShadow(
                      color: CkColors.neutral1000.withValues(alpha: 0.18),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Icon(
            icon,
            size: 22,
            color: isActive
                ? activeColor
                : (onTap != null ? color : color.withValues(alpha: 0.3)),
          ),
        ),
      ),
    );

    if (badge != null && badge! > 0) {
      final label = badge! > 99 ? '99+' : '$badge';
      return Stack(
        clipBehavior: Clip.none,
        children: [
          button,
          Positioned(
            top: -2,
            right: -2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
              decoration: BoxDecoration(
                color: CkColors.info600,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark
                      ? CkBnk.bnk1
                      : CkColors.neutral0,
                  width: 1.5,
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                label,
                style: const TextStyle(
                  color: CkColors.neutral0,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  height: 1.0,
                ),
              ),
            ),
          ),
        ],
      );
    }

    return button;
  }
}
