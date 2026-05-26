import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/locale_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Mock action data — replace with real backend data when ready
// ─────────────────────────────────────────────────────────────────────────────

enum _ActionKind { chat, approval, question, reschedule, review }

class _ActionItem {
  final String id;
  final _ActionKind kind;
  final Color color;
  final IconData icon;
  final String sourceLabel;
  final bool isAI;
  final String title;
  final String body;
  final String timeAgo;
  final String primaryLabel;
  final String? secondaryLabel;

  const _ActionItem({
    required this.id,
    required this.kind,
    required this.color,
    required this.icon,
    required this.sourceLabel,
    required this.isAI,
    required this.title,
    required this.body,
    required this.timeAgo,
    required this.primaryLabel,
    this.secondaryLabel,
  });
}

const List<_ActionItem> _kMockActions = [
  _ActionItem(
    id: 'act_1',
    kind: _ActionKind.chat,
    color: CkColors.warning500,
    icon: HugeIcons.strokeRoundedMessage01,
    sourceLabel: 'Greg AI',
    isAI: true,
    title: 'Jump in with María López',
    body:
        'Client is negotiating a bridal package and wants to speak with the owner. Greg can\'t close this without you.',
    timeAgo: '2m ago',
    primaryLabel: 'Join chat',
  ),
  _ActionItem(
    id: 'act_2',
    kind: _ActionKind.approval,
    color: CkColors.info500,
    icon: HugeIcons.strokeRoundedReceiptDollar,
    sourceLabel: 'Greg AI',
    isAI: true,
    title: 'Refund request — \$45',
    body:
        'Carlos Méndez is requesting a refund for booking #1023 (haircut, cancelled 30 min before). Refund policy allows it.',
    timeAgo: '15m ago',
    primaryLabel: 'Approve',
    secondaryLabel: 'Reject',
  ),
  _ActionItem(
    id: 'act_3',
    kind: _ActionKind.question,
    color: CkColors.secondary500,
    icon: HugeIcons.strokeRoundedInformationCircle,
    sourceLabel: 'Greg AI',
    isAI: true,
    title: 'Greg has a question',
    body:
        'What is your cancellation policy for same-day bookings? A client is asking and Greg doesn\'t have this in its training.',
    timeAgo: '1h ago',
    primaryLabel: 'Answer',
  ),
  _ActionItem(
    id: 'act_4',
    kind: _ActionKind.reschedule,
    color: CkColors.success500,
    icon: HugeIcons.strokeRoundedCalendar01,
    sourceLabel: 'Ana García',
    isAI: false,
    title: 'Reschedule request',
    body:
        'Ana can\'t cover her Saturday Mar 2 shift (family emergency). She\'s available Sunday Mar 3 at the same time.',
    timeAgo: '3h ago',
    primaryLabel: 'Approve',
    secondaryLabel: 'Deny',
  ),
  _ActionItem(
    id: 'act_5',
    kind: _ActionKind.review,
    color: CkColors.error500,
    icon: HugeIcons.strokeRoundedStarHalf,
    sourceLabel: 'Greg AI',
    isAI: true,
    title: 'Negative review needs a reply',
    body:
        'Diego R. left 2 stars: "Service was 45 minutes late and no explanation was given." Greg recommends a personal reply.',
    timeAgo: '5h ago',
    primaryLabel: 'Respond',
  ),
];

// ─────────────────────────────────────────────────────────────────────────────
// OfficeActionsWidget — main page for the office section
// ─────────────────────────────────────────────────────────────────────────────

class OfficeActionsWidget extends ConsumerStatefulWidget {
  const OfficeActionsWidget({super.key});

  @override
  ConsumerState<OfficeActionsWidget> createState() =>
      _OfficeActionsWidgetState();
}

class _OfficeActionsWidgetState extends ConsumerState<OfficeActionsWidget> {
  final Set<String> _handledActions = {};

  void _handleAction(String id) =>
      setState(() => _handledActions.add(id));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};

    final pending = _kMockActions
        .where((a) => !_handledActions.contains(a.id))
        .toList();

    return SizedBox(
      width: double.infinity,
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Page header ───────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t['office_actions_title'] ?? 'Actions',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    t['office_actions_subtitle'] ??
                        'Things that need your attention right now.',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // ── Pending count chip ─────────────────────────────────────
            if (pending.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(
                        color: CkColors.warning500.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(
                          color:
                              CkColors.warning500.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: CkColors.warning500,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${pending.length} pending',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: CkColors.warning500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

            // ── Action cards ──────────────────────────────────────────
            if (pending.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: _AllClearBanner(),
              )
            else
              ...pending.map(
                (action) => Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: _ActionCard(
                    item: action,
                    onDismiss: () => _handleAction(action.id),
                    onPrimary: () => _handleAction(action.id),
                    onSecondary: action.secondaryLabel == null
                        ? null
                        : () => _handleAction(action.id),
                  ),
                ),
              ),

            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _ActionCard
// ─────────────────────────────────────────────────────────────────────────────

class _ActionCard extends StatelessWidget {
  final _ActionItem item;
  final VoidCallback onDismiss;
  final VoidCallback onPrimary;
  final VoidCallback? onSecondary;

  const _ActionCard({
    required this.item,
    required this.onDismiss,
    required this.onPrimary,
    this.onSecondary,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Coloured left accent bar
            Container(width: 4, color: item.color),

            // Card content
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top row: source chip + time + dismiss
                    Row(
                      children: [
                        _SourceChip(
                          label: item.sourceLabel,
                          color: item.color,
                          isAI: item.isAI,
                        ),
                        const Spacer(),
                        Text(
                          item.timeAgo,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 6),
                        GestureDetector(
                          onTap: onDismiss,
                          child: Icon(
                            HugeIcons.strokeRoundedCancel01,
                            size: 16,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 8),

                    // Title
                    Text(
                      item.title,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface,
                      ),
                    ),

                    const SizedBox(height: 4),

                    // Body
                    Text(
                      item.body,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        height: 1.4,
                      ),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),

                    const SizedBox(height: 12),

                    // Action buttons
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (onSecondary != null) ...[
                          _ActionBtn(
                            label: item.secondaryLabel!,
                            isPrimary: false,
                            color: item.color,
                            onTap: onSecondary!,
                          ),
                          const SizedBox(width: 8),
                        ],
                        _ActionBtn(
                          label: item.primaryLabel,
                          isPrimary: true,
                          color: item.color,
                          onTap: onPrimary,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _SourceChip
// ─────────────────────────────────────────────────────────────────────────────

class _SourceChip extends StatelessWidget {
  final String label;
  final Color color;
  final bool isAI;

  const _SourceChip({
    required this.label,
    required this.color,
    required this.isAI,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(100),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isAI ? HugeIcons.strokeRoundedRobot01 : HugeIcons.strokeRoundedUser,
            size: 11,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _ActionBtn
// ─────────────────────────────────────────────────────────────────────────────

class _ActionBtn extends StatelessWidget {
  final String label;
  final bool isPrimary;
  final Color color;
  final VoidCallback onTap;

  const _ActionBtn({
    required this.label,
    required this.isPrimary,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isPrimary ? color : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: isPrimary
              ? null
              : Border.all(color: cs.outlineVariant),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: isPrimary ? CkColors.neutral0 : cs.onSurface,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _AllClearBanner
// ─────────────────────────────────────────────────────────────────────────────

class _AllClearBanner extends StatelessWidget {
  const _AllClearBanner();

  @override
  Widget build(BuildContext context) {
    const kGreen = CkColors.success500;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: kGreen.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kGreen.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          const Icon(
            HugeIcons.strokeRoundedCheckmarkCircle01,
            color: kGreen,
            size: 20,
          ),
          const SizedBox(width: 10),
          Text(
            'All caught up — no pending actions.',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w500,
              color: kGreen,
            ),
          ),
        ],
      ),
    );
  }
}
