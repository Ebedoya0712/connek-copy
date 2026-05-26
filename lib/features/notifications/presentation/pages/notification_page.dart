import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';
import '../../../../core/models/accounts_model.dart';
import '../../../../features/auth/providers/accounts_provider.dart';
import '../../../../core/ui/ui.dart';
import '../providers/notification_provider.dart';
import '../../data/models/notification_model.dart';
import 'package:connek_frontend/routes/deep_link_resolver.dart';
import '../widgets/notification_item.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class NotificationPage extends ConsumerStatefulWidget {
  const NotificationPage({super.key});

  @override
  ConsumerState<NotificationPage> createState() => _NotificationPageState();
}

class _NotificationPageState extends ConsumerState<NotificationPage>
    with SingleTickerProviderStateMixin {
  String _selectedFilter = 'All';
  late final AnimationController _fadeController;
  late final Animation<double> _fadeAnimation;

  /// Atrás robusto: pop si hay stack, si no, navega al home según el modo.
  void _handleBack() {
    if (context.canPop()) {
      context.pop();
      return;
    }
    final account = ref.read(activeAccountProvider);
    if (account is EmployeeActiveAccount) {
      context.go('/employee');
    } else if (account is BusinessActiveAccount) {
      context.go('/business');
    } else {
      context.go('/client/overview');
    }
  }

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: AppDurations.medium,
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: AppCurves.entrance,
    );
    _fadeController.forward();
  }

  @override
  void dispose() {
    _fadeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notificationsAsync = ref.watch(notificationProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inShell = context.findAncestorWidgetOfExactType<AppLayout>() != null;
    final unreadCount = ref.watch(unreadNotificationCountProvider);

    return Scaffold(
      backgroundColor: AppColors.scaffold(context),
      appBar: inShell
          ? null
          : AppBar(
              title: Text(
                'Notificaciones',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontWeight: AppTypography.bold,
                  fontSize: AppTypography.textXl,
                ),
              ),
              backgroundColor: Colors.transparent,
              elevation: 0,
              centerTitle: true,
              leading: IconButton(
                icon: Icon(
                  HugeIcons.strokeRoundedArrowLeft01,
                  color: AppColors.primary(context),
                  size: 18,
                ),
                onPressed: _handleBack,
              ),
              actions: [
                _buildActionsMenu(isDark),
                const SizedBox(width: AppSpacing.px8),
              ],
            ),
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: notificationsAsync.when(
            loading: () => CustomScrollView(
              slivers: [
                ..._headerSlivers(inShell, isDark, unreadCount),
                SliverFillRemaining(child: _buildLoadingState(isDark)),
              ],
            ),
            error: (err, st) => CustomScrollView(
              slivers: [
                ..._headerSlivers(inShell, isDark, unreadCount),
                SliverFillRemaining(child: _buildErrorState(isDark)),
              ],
            ),
            data: (notifications) {
              final filtered = _filterNotifications(notifications);
              final grouped = _groupByDate(filtered);

              if (filtered.isEmpty) {
                return CustomScrollView(
                  slivers: [
                    ..._headerSlivers(inShell, isDark, unreadCount),
                    SliverFillRemaining(child: _buildEmptyState(isDark)),
                  ],
                );
              }

              return RefreshIndicator(
                onRefresh: () =>
                    ref.read(notificationProvider.notifier).refresh(),
                color: AppColors.info,
                backgroundColor: AppColors.surface(context),
                child: CustomScrollView(
                  slivers: [
                    ..._headerSlivers(inShell, isDark, unreadCount),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.px16,
                        vertical: AppSpacing.px8,
                      ),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate((context, index) {
                          final group = grouped[index];
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildDateHeader(group.title, isDark),
                              ...group.notifications.map(
                                (n) => Padding(
                                  padding: const EdgeInsets.only(
                                    bottom: AppSpacing.px8,
                                  ),
                                  child: NotificationItem(
                                    notification: n,
                                    onTap: () => _handleNotificationTap(n),
                                  ),
                                ),
                              ),
                              const SizedBox(height: AppSpacing.px8),
                            ],
                          );
                        }, childCount: grouped.length),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  // ── Header slivers (scroll with content) ─────────────────────────────────
  //
  // Estilo chats: back compacto + "Notificaciones" (outfit w800 grande)
  // + Spacer + acciones trailing. Sin subtitulo. Visualmente identico
  // al header de `/chats` (chat_and_calls_page) para coherencia
  // cross-feature.

  List<Widget> _headerSlivers(bool inShell, bool isDark, int unreadCount) {
    if (!inShell) return [];
    final fg = AppColors.primary(context);

    // SliverAppBar `pinned: true` para que el back button + titulo queden
    // anclados arriba al scrollear (antes era un SliverToBoxAdapter que se
    // iba con el scroll y dejaba al usuario sin back visible).
    return [
      SliverAppBar(
        pinned: true,
        floating: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: AppColors.scaffold(context),
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: false,
        toolbarHeight: 72,
        title: Padding(
          padding: const EdgeInsets.fromLTRB(0, 12, 8, 4),
          child: Row(
            children: [
              GestureDetector(
                onTap: _handleBack,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.px8),
                  child: Icon(
                    HugeIcons.strokeRoundedArrowLeft01,
                    size: 20,
                    color: fg,
                  ),
                ),
              ),
              const SizedBox(width: 2),
              Text(
                'Notificaciones',
                style: TextStyle(
                  fontFamily: 'GoogleSansFlex',
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: fg,
                  height: 1.0,
                ),
              ),
              const Spacer(),
              _buildActionsMenu(isDark),
            ],
          ),
        ),
        titleSpacing: AppSpacing.px8,
      ),
      // Filter chips (scrollean con el contenido — no son esenciales para
      // navegar atras). Si queremos que tambien se anclen, los movemos a
      // un SliverPersistentHeader.
      const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.px8)),
      SliverToBoxAdapter(
        child: DsFilterChips<String>(
          selected: _selectedFilter,
          onChanged: (v) => setState(() => _selectedFilter = v),
          options: const [
            DsFilterOption(value: 'All', label: 'Todos'),
            DsFilterOption(value: 'Business', label: 'Negocio'),
            DsFilterOption(value: 'Bookings', label: 'Reservas'),
            DsFilterOption(value: 'System', label: 'Sistema'),
          ],
        ),
      ),
      const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.px4)),
    ];
  }

  // ── Actions menu ──────────────────────────────────────────────────────────

  Widget _buildActionsMenu(bool isDark) {
    return PopupMenuButton<String>(
      icon: Container(
        padding: const EdgeInsets.all(AppSpacing.px8),
        decoration: BoxDecoration(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.06)
              : CkColors.neutral1000.withValues(alpha: 0.04),
          borderRadius: AppRadius.fullAll,
          border: Border.all(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.08)
                : CkColors.neutral1000.withValues(alpha: 0.06),
          ),
        ),
        child: Icon(
          HugeIcons.strokeRoundedMoreHorizontal,
          color: AppColors.muted(context),
          size: 18,
        ),
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      color: AppColors.surface(context),
      elevation: 8,
      surfaceTintColor: Colors.transparent,
      onSelected: (value) {
        if (value == 'mark_all') {
          // markAllAsRead todavia traga errores silenciosamente; envolvemos
          // por si en el futuro tambien hace rethrow.
          ref
              .read(notificationProvider.notifier)
              .markAllAsRead()
              .catchError((e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'No se pudo marcar todo: '
                        '${e.toString().replaceFirst('Exception: ', '')}',
                      ),
                      behavior: SnackBarBehavior.floating,
                      backgroundColor: CkColors.error500,
                    ),
                  );
                }
              });
        } else if (value == 'clear_all') {
          _showClearAllDialog();
        }
      },
      itemBuilder: (context) => [
        _buildMenuItem(
          'mark_all',
          HugeIcons.strokeRoundedCheckmarkCircle01,
          'Marcar todo como leido',
          AppColors.primary(context),
        ),
        _buildMenuItem(
          'clear_all',
          HugeIcons.strokeRoundedDelete01,
          'Eliminar todo',
          AppColors.error,
        ),
      ],
    );
  }

  PopupMenuItem<String> _buildMenuItem(
    String value,
    IconData icon,
    String label,
    Color color,
  ) {
    return PopupMenuItem(
      value: value,
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: AppSpacing.px12),
          Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: AppTypography.textMd,
              fontWeight: AppTypography.medium,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  // ── Date headers ──────────────────────────────────────────────────────────

  Widget _buildDateHeader(String title, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(
        top: AppSpacing.px12,
        bottom: AppSpacing.px10,
        left: AppSpacing.px4,
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.px10,
              vertical: AppSpacing.px4,
            ),
            decoration: BoxDecoration(
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.06)
                  : CkColors.neutral1000.withValues(alpha: 0.04),
              borderRadius: AppRadius.fullAll,
            ),
            child: Text(
              title,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: AppTypography.textXs,
                fontWeight: AppTypography.bold,
                color: AppColors.muted(context),
                letterSpacing: AppTypography.trackingWide,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.px12),
          Expanded(
            child: Container(
              height: 1,
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.06)
                  : CkColors.neutral1000.withValues(alpha: 0.04),
            ),
          ),
        ],
      ),
    );
  }

  // ── Empty state ───────────────────────────────────────────────────────────

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.px32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  color: isDark
                      ? CkColors.neutral0.withValues(alpha: 0.04)
                      : CkColors.neutral1000.withValues(alpha: 0.03),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.06)
                        : CkColors.neutral1000.withValues(alpha: 0.04),
                  ),
                ),
                child: Icon(
                  HugeIcons.strokeRoundedNotification01,
                  size: 40,
                  color: AppColors.muted(context),
                ),
              ),
              const SizedBox(height: AppSpacing.px24),
              Text(
                'Sin notificaciones',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: AppTypography.textXl,
                  fontWeight: AppTypography.bold,
                  color: AppColors.primary(context),
                ),
              ),
              const SizedBox(height: AppSpacing.px8),
              Text(
                _selectedFilter == 'All'
                    ? 'Te avisaremos cuando haya actividad importante.'
                    : 'No tienes notificaciones de este tipo.',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: AppTypography.textMd,
                  color: AppColors.muted(context),
                  height: AppTypography.leadingNormal,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Loading state ─────────────────────────────────────────────────────────

  Widget _buildLoadingState(bool isDark) {
    return ListView.builder(
      padding: const EdgeInsets.all(AppSpacing.px16),
      itemCount: 6,
      itemBuilder: (context, index) {
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.px10),
          child: Container(
            height: 80,
            decoration: BoxDecoration(
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.03)
                  : CkColors.neutral1000.withValues(alpha: 0.02),
              borderRadius: AppRadius.cardAll,
            ),
            child: Row(
              children: [
                const SizedBox(width: AppSpacing.px16),
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.06)
                        : CkColors.neutral1000.withValues(alpha: 0.04),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: AppSpacing.px14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 140,
                        height: 12,
                        decoration: BoxDecoration(
                          color: isDark
                              ? CkColors.neutral0.withValues(alpha: 0.06)
                              : CkColors.neutral1000.withValues(alpha: 0.04),
                          borderRadius: AppRadius.fullAll,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.px8),
                      Container(
                        width: 200,
                        height: 10,
                        decoration: BoxDecoration(
                          color: isDark
                              ? CkColors.neutral0.withValues(alpha: 0.04)
                              : CkColors.neutral1000.withValues(alpha: 0.03),
                          borderRadius: AppRadius.fullAll,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.px16),
              ],
            ),
          ),
        );
      },
    );
  }

  // ── Error state ───────────────────────────────────────────────────────────

  Widget _buildErrorState(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.px32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                HugeIcons.strokeRoundedWifiOff01,
                size: 36,
                color: AppColors.error.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: AppSpacing.px20),
            Text(
              'Error al cargar',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: AppTypography.textLg,
                fontWeight: AppTypography.semibold,
                color: AppColors.primary(context),
              ),
            ),
            const SizedBox(height: AppSpacing.px8),
            Text(
              'Verifica tu conexion e intenta de nuevo.',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: AppTypography.textMd,
                color: AppColors.muted(context),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.px20),
            GestureDetector(
              onTap: () => ref.read(notificationProvider.notifier).refresh(),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.px20,
                  vertical: AppSpacing.px10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primary(context),
                  borderRadius: AppRadius.fullAll,
                ),
                child: Text(
                  'Reintentar',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: AppTypography.textSm,
                    fontWeight: AppTypography.semibold,
                    color: AppColors.onPrimary(context),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Clear all dialog ──────────────────────────────────────────────────────

  void _showClearAllDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface(context),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl),
        ),
        title: Text(
          'Limpiar bandeja?',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontWeight: AppTypography.bold,
            color: AppColors.primary(context),
          ),
        ),
        content: Text(
          'Esto eliminara todas tus notificaciones de forma permanente.',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: AppTypography.textMd,
            color: AppColors.muted(context),
            height: AppTypography.leadingNormal,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Cancelar',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontWeight: AppTypography.medium,
                color: AppColors.muted(context),
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              ref
                  .read(notificationProvider.notifier)
                  .clearAll()
                  .catchError((e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'No se pudo limpiar: '
                            '${e.toString().replaceFirst('Exception: ', '')}',
                          ),
                          behavior: SnackBarBehavior.floating,
                          backgroundColor: CkColors.error500,
                        ),
                      );
                    }
                  });
            },
            style: TextButton.styleFrom(
              backgroundColor: AppColors.error.withValues(alpha: 0.1),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
            ),
            child: Text(
              'Eliminar todo',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontWeight: AppTypography.semibold,
                color: AppColors.error,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Notification tap handler ──────────────────────────────────────────────

  void _handleNotificationTap(NotificationModel notification) {
    // Fire-and-forget mark-as-read. Si el backend rechaza, el provider
    // hace rollback del state local y rethrowea — capturamos aqui para
    // avisar al usuario sin bloquear la navegacion (la accion principal
    // es abrir el detalle, no marcar leido).
    ref
        .read(notificationProvider.notifier)
        .markAsRead(notification.id)
        .catchError((e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'No se pudo marcar como leída: '
                  '${e.toString().replaceFirst('Exception: ', '')}',
                ),
                behavior: SnackBarBehavior.floating,
                backgroundColor: CkColors.error500,
              ),
            );
          }
        });

    // Explicit actionUrl wins over category-based routing.
    // Action URL is only safe to push if it's an in-app route (starts with /).
    // External URLs would crash GoRouter and leave the user on a white screen.
    final actionUrl = notification.actionUrl;
    if (actionUrl != null &&
        actionUrl.isNotEmpty &&
        actionUrl.startsWith('/')) {
      try {
        context.push(actionUrl);
        return;
      } catch (e) {
        debugPrint('Nav error pushing actionUrl=$actionUrl: $e');
      }
    }

    // Resource-based deep-link (uses metadata{} filled by the backend).
    final routed = DeepLinkResolver.open(context, notification);
    if (!routed) {
      // No route resolved — silently no-op rather than leave the user staring
      // at a half-pushed white screen. The notification stays selected so the
      // user can try again from somewhere with full context.
      debugPrint(
        'DeepLinkResolver could not resolve a route for '
        'category=${notification.rawCategory} metadata=${notification.metadata}',
      );
    }
  }

  // ── Filter logic ──────────────────────────────────────────────────────────

  List<NotificationModel> _filterNotifications(
    List<NotificationModel> notifications,
  ) {
    // Globally hide chat / message mirrors and the "Tienes mensajes
    // pendientes" reminders from the UI — they belong in the chats tab,
    // not in this feed.
    final base = notifications.where((n) {
      if (n.type == NotificationType.chat ||
          n.type == NotificationType.message) {
        return false;
      }
      final cat = (n.rawCategory ?? '').toLowerCase();
      if (cat == 'reminder' ||
          cat == 'message' ||
          cat == 'messages' ||
          cat == 'messaging' ||
          cat == 'chat') {
        return false;
      }
      return true;
    }).toList();

    if (_selectedFilter == 'All') return base;

    return base.where((n) {
      if (_selectedFilter == 'Business') {
        return n.type == NotificationType.lead ||
            n.type == NotificationType.review;
      }
      if (_selectedFilter == 'Bookings') {
        return n.type == NotificationType.booking;
      }
      if (_selectedFilter == 'System') {
        return ![
          NotificationType.lead,
          NotificationType.review,
          NotificationType.booking,
        ].contains(n.type);
      }
      return true;
    }).toList();
  }

  // ── Group by date ─────────────────────────────────────────────────────────

  List<_NotificationGroup> _groupByDate(List<NotificationModel> notifications) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final thisWeek = today.subtract(const Duration(days: 7));

    final Map<String, List<NotificationModel>> temp = {
      'Hoy': [],
      'Ayer': [],
      'Esta semana': [],
      'Anteriormente': [],
    };

    for (var n in notifications) {
      final d = DateTime(n.createdAt.year, n.createdAt.month, n.createdAt.day);
      if (d.isAtSameMomentAs(today)) {
        temp['Hoy']!.add(n);
      } else if (d.isAtSameMomentAs(yesterday)) {
        temp['Ayer']!.add(n);
      } else if (d.isAfter(thisWeek)) {
        temp['Esta semana']!.add(n);
      } else {
        temp['Anteriormente']!.add(n);
      }
    }

    return [
      for (final entry in temp.entries)
        if (entry.value.isNotEmpty) _NotificationGroup(entry.key, entry.value),
    ];
  }
}

class _NotificationGroup {
  final String title;
  final List<NotificationModel> notifications;
  _NotificationGroup(this.title, this.notifications);
}
