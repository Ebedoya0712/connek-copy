import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../providers/luci_provider.dart';
import '../../../core/models/luci_model.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class LuciSessionsPage extends ConsumerWidget {
  final int businessId;
  const LuciSessionsPage({super.key, required this.businessId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final sessionsAsync = ref.watch(luciSessionsProvider(businessId));

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(HugeIcons.strokeRoundedArrowLeft01),
          onPressed: () => context.pop(),
        ),
        title: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [CkColors.primary500, CkColors.primary700],
                ),
              ),
              child: const Icon(HugeIcons.strokeRoundedMic01, color: CkColors.neutral0, size: 16),
            ),
            const SizedBox(width: 8),
            const Text('Sesiones de Luci',
                style: TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(HugeIcons.strokeRoundedRefresh),
            onPressed: () => ref.invalidate(luciSessionsProvider(businessId)),
          ),
        ],
      ),
      body: sessionsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(HugeIcons.strokeRoundedAlert01, size: 48, color: CkColors.error500),
              const SizedBox(height: 12),
              Text('Error: $e'),
              const SizedBox(height: 12),
              ShadButton.outline(
                onPressed: () => ref.invalidate(luciSessionsProvider(businessId)),
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
        data: (sessions) => sessions.isEmpty
            ? _buildEmpty(context, theme)
            : _buildList(context, theme, sessions, ref),
      ),
    );
  }

  Widget _buildEmpty(BuildContext context, ThemeData theme) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [
                  CkColors.primary600.withValues(alpha: 0.2),
                  CkColors.secondary500.withValues(alpha: 0.1),
                ],
              ),
            ),
            child: const Icon(HugeIcons.strokeRoundedCall,
                size: 36, color: CkColors.primary400),
          ),
          const SizedBox(height: 16),
          Text('Sin sesiones aún',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(
            'Las llamadas de Luci aparecerán aquí.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(BuildContext context, ThemeData theme,
      List<LuciSession> sessions, WidgetRef ref) {
    // Stats row
    final completed = sessions.where((s) => s.status == 'completed').length;
    final leads = sessions.where((s) => s.actionTaken == 'lead_created').length;
    final avgDuration = sessions
            .where((s) => s.durationSeconds != null)
            .map((s) => s.durationSeconds!)
            .fold(0, (a, b) => a + b) ~/
        (sessions.where((s) => s.durationSeconds != null).length.clamp(1, 9999));

    return CustomScrollView(
      slivers: [
        // Stats
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              children: [
                _StatChip(
                  label: 'Total',
                  value: '${sessions.length}',
                  color: CkColors.primary500,
                ),
                const SizedBox(width: 8),
                _StatChip(
                  label: 'Completadas',
                  value: '$completed',
                  color: CkColors.success500,
                ),
                const SizedBox(width: 8),
                _StatChip(
                  label: 'Leads',
                  value: '$leads',
                  color: CkColors.warning500,
                ),
                const SizedBox(width: 8),
                _StatChip(
                  label: 'Prom.',
                  value: _fmt(avgDuration),
                  color: CkColors.secondary500,
                ),
              ],
            ),
          ),
        ),

        // List
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (ctx, i) => _SessionTile(
                session: sessions[i],
                onTap: () => _showSessionDetail(context, theme, sessions[i]),
              ),
              childCount: sessions.length,
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 40)),
      ],
    );
  }

  void _showSessionDetail(
      BuildContext context, ThemeData theme, LuciSession session) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _SessionDetailSheet(session: session),
    );
  }

  String _fmt(int s) {
    final m = s ~/ 60;
    final sec = s % 60;
    return '${m}m${sec}s';
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _StatChip extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatChip({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Column(
          children: [
            Text(value,
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    color: color)),
            Text(label,
                style: TextStyle(
                    fontSize: 11,
                    color: color.withValues(alpha: 0.8))),
          ],
        ),
      ),
    );
  }
}

class _SessionTile extends StatelessWidget {
  final LuciSession session;
  final VoidCallback onTap;

  const _SessionTile({required this.session, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isCompleted = session.status == 'completed';
    final isTest = session.initiatedBy == 'business_test';
    final hasLead = session.actionTaken == 'lead_created';

    Color statusColor = isCompleted
        ? CkColors.success500
        : session.status == 'active'
            ? CkColors.primary500
            : CkColors.neutral500;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.cardColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: theme.colorScheme.outline.withValues(alpha: 0.15),
          ),
        ),
        child: Row(
          children: [
            // Icon
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: statusColor.withValues(alpha: 0.12),
              ),
              child: Icon(
                isCompleted
                    ? HugeIcons.strokeRoundedCall
                    : session.status == 'active'
                        ? HugeIcons.strokeRoundedCall
                        : HugeIcons.strokeRoundedCall,
                color: statusColor,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            // Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        isTest ? 'Prueba interna' : 'Cliente',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (hasLead) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: CkColors.warning500.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text('Lead',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: CkColors.warning500,
                                  fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _formatDate(session.createdAt),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (session.summary != null && session.summary!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        session.summary!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // Duration
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  session.formattedDuration,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
                const SizedBox(height: 4),
                Icon(HugeIcons.strokeRoundedArrowRight01,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(String raw) {
    try {
      final dt = DateTime.parse(raw).toLocal();
      return '${dt.day}/${dt.month}/${dt.year}  ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return raw;
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _SessionDetailSheet extends ConsumerStatefulWidget {
  final LuciSession session;
  const _SessionDetailSheet({required this.session});

  @override
  ConsumerState<_SessionDetailSheet> createState() => _SessionDetailSheetState();
}

class _SessionDetailSheetState extends ConsumerState<_SessionDetailSheet> {
  LuciSession? _full;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadFull();
  }

  Future<void> _loadFull() async {
    try {
      final svc = ref.read(luciServiceProvider);
      final full = await svc.getSession(widget.session.id);
      if (mounted) setState(() { _full = full ?? widget.session; _loading = false; });
    } catch (_) {
      if (mounted) setState(() { _full = widget.session; _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = _full ?? widget.session;

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      minChildSize: 0.4,
      builder: (_, ctrl) => Container(
        decoration: BoxDecoration(
          color: theme.scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            // Handle
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.outline.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Row(
                children: [
                  const Icon(HugeIcons.strokeRoundedMic01, color: CkColors.primary400),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Sesión #${session.id}',
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (_loading)
                    const SizedBox(
                      width: 16, height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    Text(
                      session.formattedDuration,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      controller: ctrl,
                      padding: const EdgeInsets.all(16),
                      children: [
                        // Summary
                        if (session.summary != null && session.summary!.isNotEmpty) ...[
                          _DetailSection(
                            title: 'Resumen',
                            icon: HugeIcons.strokeRoundedFile01,
                            child: Text(session.summary!,
                                style: const TextStyle(height: 1.5)),
                          ),
                          const SizedBox(height: 14),
                        ] else ...[
                          _DetailSection(
                            title: 'Resumen',
                            icon: HugeIcons.strokeRoundedFile01,
                            child: Text(
                              'Sin resumen disponible para esta sesión.',
                              style: TextStyle(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],

                        // Extracted data
                        if (session.extractedData.isNotEmpty) ...[
                          _DetailSection(
                            title: 'Datos recopilados',
                            icon: HugeIcons.strokeRoundedCode,
                            child: Column(
                              children: session.extractedData.entries.map((e) {
                                final hasVal = e.value != null &&
                                    e.value.toString().isNotEmpty;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: Row(
                                    children: [
                                      Icon(
                                        hasVal
                                            ? HugeIcons.strokeRoundedCheckmarkCircle01
                                            : HugeIcons.strokeRoundedCancel01,
                                        size: 15,
                                        color: hasVal
                                            ? CkColors.success500
                                            : theme.colorScheme.error,
                                      ),
                                      const SizedBox(width: 8),
                                      Text('${e.key}:',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 13)),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          e.value?.toString() ?? 'No proporcionado',
                                          style: TextStyle(
                                              fontSize: 13,
                                              color: hasVal
                                                  ? null
                                                  : theme.colorScheme.error),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],

                        // Questions status
                        if (session.questionsStatus.isNotEmpty) ...[
                          _DetailSection(
                            title: 'Preguntas',
                            icon: HugeIcons.strokeRoundedQuiz01,
                            child: Column(
                              children: session.questionsStatus.entries.map((e) {
                                final s = e.value as String? ?? 'not_asked';
                                final icon = s == 'answered'
                                    ? HugeIcons.strokeRoundedCheckmarkCircle01
                                    : s == 'evaded'
                                        ? HugeIcons.strokeRoundedAlert01
                                        : HugeIcons.strokeRoundedRemoveCircle;
                                final color = s == 'answered'
                                    ? CkColors.success500
                                    : s == 'evaded'
                                        ? CkColors.warning500
                                        : theme.colorScheme.error;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: Row(
                                    children: [
                                      Icon(icon, size: 15, color: color),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(e.key,
                                            style: const TextStyle(fontSize: 13)),
                                      ),
                                      Text(s,
                                          style: TextStyle(
                                              color: color,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600)),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],

                        // Transcript
                        if (session.transcript.isNotEmpty)
                          _DetailSection(
                            title: 'Transcripción',
                            icon: HugeIcons.strokeRoundedMessage01,
                            child: Column(
                              children: session.transcript.map((msg) {
                                final isAgent = msg['role'] == 'agent';
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(isAgent ? '🤖' : '👤',
                                          style: const TextStyle(fontSize: 14)),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          msg['text'] as String? ?? '',
                                          style: const TextStyle(
                                              fontSize: 13, height: 1.4),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ),

                        const SizedBox(height: 30),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailSection extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;

  const _DetailSection({
    required this.title,
    required this.icon,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.15),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: theme.colorScheme.primary),
              const SizedBox(width: 6),
              Text(title,
                  style: theme.textTheme.labelLarge
                      ?.copyWith(fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}
