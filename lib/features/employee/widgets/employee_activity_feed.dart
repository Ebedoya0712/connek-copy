import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';

import '../providers/employee_activity_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Feed horizontal de actividad reciente del empleado.
/// Solo muestra eventos que le competen directamente:
///   - Bookings donde fue asignado
///   - Tareas asignadas a él
class EmployeeActivityFeed extends ConsumerWidget {
  const EmployeeActivityFeed({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final asyncItems = ref.watch(employeeActivityProvider);

    return asyncItems.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (items) {
        if (items.isEmpty) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.fromLTRB(0, 0, 0, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Icon(
                      HugeIcons.strokeRoundedSparkles,
                      size: 16,
                      color: isDark ? CkColors.white70 : CkColors.neutral700,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Actividad reciente',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isDark ? CkColors.neutral0 : CkColors.neutral800,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: CkColors.primary500.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${items.length}',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: CkColors.primary500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 110,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (_, i) =>
                      _ActivityCard(item: items[i], isDark: isDark),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ActivityCard extends StatelessWidget {
  final EmployeeActivityItem item;
  final bool isDark;

  const _ActivityCard({required this.item, required this.isDark});

  ({IconData icon, Color color, String label}) _typeChip() {
    switch (item.kind) {
      case EmployeeActivityKind.booking:
        return (
          icon: HugeIcons.strokeRoundedCalendar03,
          color: CkColors.primary500,
          label: 'Booking',
        );
      case EmployeeActivityKind.taskAssigned:
        return (
          icon: HugeIcons.strokeRoundedTask01,
          color: CkColors.secondary500,
          label: 'Tarea',
        );
      case EmployeeActivityKind.message:
        return (
          icon: HugeIcons.strokeRoundedBubbleChat,
          color: CkColors.success500,
          label: 'Mensaje',
        );
      case EmployeeActivityKind.alert:
        return (
          icon: HugeIcons.strokeRoundedAlert02,
          color: CkColors.error500,
          label: 'Alerta',
        );
    }
  }

  String _timeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'ahora';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';
    return '${(diff.inDays / 7).floor()}sem';
  }

  @override
  Widget build(BuildContext context) {
    final chip = _typeChip();
    final unread = !item.isRead;

    return Container(
      width: 240,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk2 : CkColors.neutral0,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: unread
              ? chip.color.withValues(alpha: 0.4)
              : (isDark
                  ? CkColors.neutral0.withValues(alpha: 0.06)
                  : CkColors.neutral1000.withValues(alpha: 0.06)),
          width: unread ? 1.5 : 1,
        ),
        boxShadow: unread
            ? [
                BoxShadow(
                  color: chip.color.withValues(alpha: 0.10),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: chip.color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(chip.icon, size: 16, color: chip.color),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: chip.color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  chip.label,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: chip.color,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                _timeAgo(item.createdAt),
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: isDark ? CkColors.white54 : CkColors.neutral500,
                ),
              ),
              if (unread) ...[
                const SizedBox(width: 6),
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: chip.color,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(
            item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: isDark ? CkColors.neutral0 : CkColors.neutral800,
            ),
          ),
          const SizedBox(height: 2),
          Expanded(
            child: Text(
              item.body,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 11,
                height: 1.3,
                color: isDark ? CkColors.white60 : CkColors.neutral600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
