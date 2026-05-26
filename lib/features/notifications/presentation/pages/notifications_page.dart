import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import '../../../../core/models/accounts_model.dart';
import '../../../../features/auth/providers/accounts_provider.dart';
import '../../data/models/notification_model.dart';
import '../providers/notification_provider.dart';
import '../widgets/notification_item.dart';

/// # NotificationsPage
///
/// Lista de notificaciones del usuario activo (cliente, business o empleado).
/// **Composición pura** — toda la lógica visual vive en componentes del DS:
///
/// - `DsSafeScaffold` — wrapper con safe area + background.
/// - `DsPageHeader` — back button + title + subtitle + menu de acciones.
/// - `DsFilterChips` — chips horizontal scrollable de tipo de notificación.
/// - `DsEmptyState` — placeholder cuando no hay notificaciones.
/// - `DsErrorState` — placeholder cuando falla el fetch.
/// - `AppPopupMenu` + `showConfirmDialog` — menu de acciones + confirm dialog.
class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});

  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> {
  NotificationType? _selectedFilter;

  /// Atrás robusto: si hay nav stack hace pop, si no, navega al home
  /// correcto según el modo activo (empleado / business / client).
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

  Future<void> _confirmClearAll() async {
    final ok = await showConfirmDialog(
      context: context,
      title: '¿Limpiar bandeja?',
      description:
          'Esto eliminará todas tus notificaciones de forma permanente.',
      confirmLabel: 'Eliminar todo',
      destructive: true,
    );
    if (ok == true) {
      // clearAll ahora hace rollback + rethrow si el backend rechaza —
      // capturamos para avisar al usuario.
      try {
        await ref.read(notificationProvider.notifier).clearAll();
      } catch (e) {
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
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = ShadTheme.of(context).colorScheme;
    final notificationsAsync = ref.watch(notificationProvider);

    return DsSafeScaffold(
      backgroundColor: colorScheme.background,
      child: Column(
        children: [
          DsPageHeader(
            title: 'Notificaciones',
            subtitle: 'Mantente al día con tu actividad',
            onBack: _handleBack,
            trailing: AppPopupMenu(
              items: [
                AppMenuItem(
                  icon: HugeIcons.strokeRoundedCheckmarkCircle01,
                  label: 'Marcar todo como leído',
                  onTap: () {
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
                  },
                ),
                AppMenuItem(
                  icon: HugeIcons.strokeRoundedDelete01,
                  label: 'Eliminar todo',
                  color: colorScheme.destructive,
                  onTap: _confirmClearAll,
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          DsFilterChips<NotificationType?>(
            selected: _selectedFilter,
            onChanged: (v) => setState(() => _selectedFilter = v),
            options: const [
              DsFilterOption(value: null, label: 'Todas'),
              DsFilterOption(value: NotificationType.lead, label: 'Leads'),
              DsFilterOption(
                  value: NotificationType.booking, label: 'Reservas'),
              DsFilterOption(value: NotificationType.payment, label: 'Pagos'),
              DsFilterOption(
                  value: NotificationType.message, label: 'Mensajes'),
              DsFilterOption(value: NotificationType.review, label: 'Reseñas'),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: notificationsAsync.when(
              data: (notifications) {
                final filtered = _selectedFilter == null
                    ? notifications
                    : notifications
                        .where((n) => n.type == _selectedFilter)
                        .toList();

                if (filtered.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: DsEmptyState.withIcon(
                        icon: HugeIcons.strokeRoundedNotification01,
                        text: 'Sin notificaciones',
                        hint: _selectedFilter == null
                            ? 'Te avisaremos cuando haya actividad importante.'
                            : 'No tienes notificaciones de este tipo.',
                      ),
                    ),
                  );
                }

                final grouped = _groupNotificationsByDate(filtered);
                return RefreshIndicator(
                  onRefresh: () =>
                      ref.read(notificationProvider.notifier).refresh(),
                  color: colorScheme.primary,
                  backgroundColor: colorScheme.background,
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: grouped.length,
                    itemBuilder: (context, index) {
                      final group = grouped[index];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _DateDivider(
                              title: group.title, colorScheme: colorScheme),
                          ...group.notifications.map(
                            (n) => Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: NotificationItem(notification: n),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                      );
                    },
                  ),
                );
              },
              loading: () => Center(
                child:
                    CircularProgressIndicator(color: colorScheme.primary),
              ),
              error: (error, stack) => DsErrorState(
                text: 'Error al cargar',
                detail: error.toString(),
                onRetry: () =>
                    ref.read(notificationProvider.notifier).refresh(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Buckets de fecha — Hoy / Ayer / Esta semana / Anteriormente.
  List<NotificationGroup> _groupNotificationsByDate(
    List<NotificationModel> notifications,
  ) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final thisWeek = today.subtract(const Duration(days: 7));

    final groups = <NotificationGroup>[];
    final temp = <String, List<NotificationModel>>{
      'Hoy': [],
      'Ayer': [],
      'Esta semana': [],
      'Anteriormente': [],
    };

    for (final n in notifications) {
      final date = n.createdAt;
      final checkDate = DateTime(date.year, date.month, date.day);
      if (checkDate.isAtSameMomentAs(today)) {
        temp['Hoy']!.add(n);
      } else if (checkDate.isAtSameMomentAs(yesterday)) {
        temp['Ayer']!.add(n);
      } else if (checkDate.isAfter(thisWeek)) {
        temp['Esta semana']!.add(n);
      } else {
        temp['Anteriormente']!.add(n);
      }
    }

    for (final key in ['Hoy', 'Ayer', 'Esta semana', 'Anteriormente']) {
      if (temp[key]!.isNotEmpty) {
        groups.add(NotificationGroup(key, temp[key]!));
      }
    }
    return groups;
  }
}

class NotificationGroup {
  final String title;
  final List<NotificationModel> notifications;
  NotificationGroup(this.title, this.notifications);
}

/// Date divider (title + horizontal rule). Específico a esta page —
/// el layout (text bold + divider expandido) no se repite en otras
/// pages del codebase, asi que queda inline.
class _DateDivider extends StatelessWidget {
  final String title;
  final ShadColorScheme colorScheme;
  const _DateDivider({required this.title, required this.colorScheme});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Text(
            title,
            style: TextStyle(
              color: colorScheme.foreground.withValues(alpha: 0.8),
              fontSize: 14,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Divider(
              color: colorScheme.border.withValues(alpha: 0.5),
              height: 1,
            ),
          ),
        ],
      ),
    );
  }
}
