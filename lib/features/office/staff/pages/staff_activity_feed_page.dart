import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:provider/provider.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import '../providers/activity_feed_provider.dart';
import '../providers/time_tracking_provider.dart';
import '../widgets/activity_card.dart';

class StaffActivityFeedPage extends StatefulWidget {
  final int businessId;

  const StaffActivityFeedPage({super.key, required this.businessId});

  @override
  State<StaffActivityFeedPage> createState() => _StaffActivityFeedPageState();
}

class _StaffActivityFeedPageState extends State<StaffActivityFeedPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ActivityFeedProvider>().fetchActivities(widget.businessId);
      final start = DateTime.now().subtract(const Duration(days: 7));
      context.read<TimeTrackingProvider>().fetchBusinessReport(
        widget.businessId,
        startDate: start.toIso8601String(),
      );
    });
  }

  Future<void> _refreshAll() async {
    final start = DateTime.now().subtract(const Duration(days: 7));
    await Future.wait([
      context.read<ActivityFeedProvider>().fetchActivities(widget.businessId),
      context.read<TimeTrackingProvider>().fetchBusinessReport(
        widget.businessId,
        startDate: start.toIso8601String(),
      ),
    ]);
  }

  String _formatHours(double hours) {
    if (hours < 1) {
      final minutes = (hours * 60).round();
      return '${minutes}min';
    }
    return '${hours.toStringAsFixed(hours >= 10 ? 0 : 1)}h';
  }

  String _formatMoney(double amount, String currency) {
    return '$currency ${amount.toStringAsFixed(2)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              children: [
                Icon(HugeIcons.strokeRoundedFile01, size: 24, color: colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Feed de Actividades',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                // Real-time vía max-v-sockets — sin botón refresh
              ],
            ),
          ),

          // OPS Summary
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Consumer<TimeTrackingProvider>(
              builder: (context, provider, child) {
                if (provider.isReportLoading) {
                  return AppCard(
                    title: 'Resumen OPS (7 días)',
                    description: 'Cargando…',
                    child: const LinearProgressIndicator(),
                  );
                }

                if (provider.reportError != null) {
                  return AppCard(
                    title: 'Resumen OPS (7 días)',
                    description: 'No pudimos cargar el resumen.',
                    child: AppText.muted(
                      provider.reportError!,
                      style: theme.textTheme.bodyMedium,
                    ),
                  );
                }

                final logs = provider.businessReportLogs;
                final runningCount = logs
                    .where((l) => l.status == 'running')
                    .length;
                final totalHours = logs.fold<double>(
                  0,
                  (sum, log) => sum + log.hoursWorked,
                );

                final costsByCurrency = <String, double>{};
                for (final log in logs) {
                  final emp = log.employee;
                  final rate = emp?.price;
                  final currency = emp?.currency;
                  final frequency = emp?.frequency;
                  if (rate == null ||
                      currency == null ||
                      frequency != 'hourly') {
                    continue;
                  }
                  costsByCurrency[currency] =
                      (costsByCurrency[currency] ?? 0) +
                      (log.hoursWorked * rate);
                }

                final costLabel = costsByCurrency.isEmpty
                    ? '—'
                    : (costsByCurrency.length == 1
                          ? _formatMoney(
                              costsByCurrency.values.first,
                              costsByCurrency.keys.first,
                            )
                          : 'Varios');

                return AppCard(
                  title: 'Resumen OPS (7 días)',
                  description: 'Horas y costo estimado según perfiles.',
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AppText.muted('Horas registradas'),
                            const SizedBox(height: 4),
                            Text(
                              _formatHours(totalHours),
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AppText.muted('Costo estimado'),
                            const SizedBox(height: 4),
                            Text(
                              costLabel,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AppText.muted('Timers activos'),
                            const SizedBox(height: 4),
                            Text(
                              runningCount.toString(),
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),

          // Activity Feed
          Expanded(
            child: Consumer<ActivityFeedProvider>(
              builder: (context, provider, child) {
                if (provider.isLoading) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (provider.error != null) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: AppCard(
                          title: 'Ocurrió un error',
                          description: 'No pudimos cargar el feed.',
                          child: AppText.p(
                            provider.error!,
                            style: theme.textTheme.bodyMedium,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  );
                }

                if (provider.activities.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: AppCard(
                          title: 'Sin actividades',
                          description: 'Aquí aparecerán eventos del equipo.',
                          child: Row(
                            children: [
                              Icon(
                                HugeIcons.strokeRoundedInbox,
                                size: 20,
                                color: colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: AppText.muted(
                                  'Todavía no hay movimientos registrados.',
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }

                return RefreshIndicator(
                  onRefresh: _refreshAll,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    itemCount: provider.activities.length,
                    itemBuilder: (context, index) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: ActivityCard(
                          activity: provider.activities[index],
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
      ),
    );
  }
}
