import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../../core/network/api_client.dart';
import '../../../providers/business_provider.dart';
import '../../../../../leads/models/lead_model.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Pipeline stages used everywhere in the UI.
enum LeadStage { nuevo, contactado, propuesta, ganado, perdido }

/// Horizontal 5-step progress bar for a lead.
///
/// `compact: true` → row of dots only, no labels (used inside cards).
/// `compact: false` → full labels + dates, used in the detail page.
///
/// Tap a stage → confirm → PATCH /leads/{id} flag. The "perdido" stage is
/// terminal and cancels the others.
class LeadPipelineTimeline extends ConsumerStatefulWidget {
  final Lead lead;
  final bool compact;

  const LeadPipelineTimeline({
    super.key,
    required this.lead,
    this.compact = false,
  });

  @override
  ConsumerState<LeadPipelineTimeline> createState() =>
      _LeadPipelineTimelineState();
}

class _LeadPipelineTimelineState extends ConsumerState<LeadPipelineTimeline> {
  bool _busy = false;

  LeadStage _currentStage(Lead l) {
    if (l.status.toLowerCase() == 'rejected' ||
        l.status.toLowerCase() == 'cancelled' ||
        l.status.toLowerCase() == 'declined') {
      return LeadStage.perdido;
    }
    if (l.proposalAccepted || l.bookingMade) return LeadStage.ganado;
    if (l.proposalSent) return LeadStage.propuesta;
    if (l.clientContacted) return LeadStage.contactado;
    return LeadStage.nuevo;
  }

  bool _stageReached(LeadStage target, LeadStage current) {
    // perdido is orthogonal: if current is perdido, only perdido is "reached"
    if (current == LeadStage.perdido) return target == LeadStage.perdido;
    return target.index <= current.index;
  }

  Future<void> _setStage(LeadStage target) async {
    if (_busy) return;
    final label = _labelFor(target);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Marcar como "$label"'),
        content: const Text('¿Confirmas el cambio de etapa?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _busy = true);
    final api = ref.read(apiClientProvider);

    // Build the patch payload. Setting a later stage implicitly marks prior
    // stages as done so the pipeline is always monotonic.
    final patch = <String, dynamic>{};
    switch (target) {
      case LeadStage.nuevo:
        patch.addAll({
          'client_contacted': false,
          'proposal_sent': false,
          'proposal_accepted': false,
          'booking_made': false,
          'status': 'pending',
        });
        break;
      case LeadStage.contactado:
        patch.addAll({
          'client_contacted': true,
          'status': 'pending',
        });
        break;
      case LeadStage.propuesta:
        patch.addAll({
          'client_contacted': true,
          'proposal_sent': true,
          'status': 'pending',
        });
        break;
      case LeadStage.ganado:
        patch.addAll({
          'client_contacted': true,
          'proposal_sent': true,
          'proposal_accepted': true,
          'booking_made': true,
          'status': 'converted',
        });
        break;
      case LeadStage.perdido:
        patch.addAll({'status': 'rejected'});
        break;
    }

    try {
      final res = await api.put('/leads/${widget.lead.id}', body: patch);
      if (res != null && (res['success'] == true || res['data'] != null)) {
        ref.invalidate(businessProvider);
      }
    } catch (e) {
      debugPrint('pipeline set stage error: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final current = _currentStage(widget.lead);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final stages = [
      (LeadStage.nuevo, 'Nuevo', CkColors.primary500),
      (LeadStage.contactado, 'Contactado', CkColors.info500),
      (LeadStage.propuesta, 'Propuesta', CkColors.warning500),
      (LeadStage.ganado, 'Ganado', CkColors.success500),
      (LeadStage.perdido, 'Perdido', CkColors.error500),
    ];

    if (widget.compact) {
      return Row(
        children: [
          for (int i = 0; i < stages.length; i++) ...[
            Expanded(
              child: _CompactSegment(
                reached: _stageReached(stages[i].$1, current),
                active: stages[i].$1 == current,
                color: stages[i].$3,
                isDark: isDark,
                isFirst: i == 0,
                isLast: i == stages.length - 1,
              ),
            ),
          ],
        ],
      );
    }

    // Full row: dot + label stacked, connector lines between.
    return AbsorbPointer(
      absorbing: _busy,
      child: Opacity(
        opacity: _busy ? 0.5 : 1,
        child: LayoutBuilder(builder: (context, constraints) {
          return Row(
            children: [
              for (int i = 0; i < stages.length; i++) ...[
                Expanded(
                  child: GestureDetector(
                    onTap: () => _setStage(stages[i].$1),
                    child: _FullSegment(
                      label: stages[i].$2,
                      color: stages[i].$3,
                      reached: _stageReached(stages[i].$1, current),
                      active: stages[i].$1 == current,
                      isFirst: i == 0,
                      isLast: i == stages.length - 1,
                      isDark: isDark,
                    ),
                  ),
                ),
              ],
            ],
          );
        }),
      ),
    );
  }

  String _labelFor(LeadStage s) {
    switch (s) {
      case LeadStage.nuevo:
        return 'Nuevo';
      case LeadStage.contactado:
        return 'Contactado';
      case LeadStage.propuesta:
        return 'Propuesta enviada';
      case LeadStage.ganado:
        return 'Ganado';
      case LeadStage.perdido:
        return 'Perdido';
    }
  }
}

class _CompactSegment extends StatelessWidget {
  final bool reached;
  final bool active;
  final Color color;
  final bool isDark;
  final bool isFirst;
  final bool isLast;

  const _CompactSegment({
    required this.reached,
    required this.active,
    required this.color,
    required this.isDark,
    required this.isFirst,
    required this.isLast,
  });

  @override
  Widget build(BuildContext context) {
    final line = reached
        ? color
        : (isDark ? CkColors.white12 : CkColors.neutral300);
    return SizedBox(
      height: 16,
      child: Row(
        children: [
          // Left connector (hidden for first)
          Expanded(
            child: isFirst
                ? const SizedBox()
                : Container(height: 2, color: line),
          ),
          // Dot
          Container(
            width: active ? 12 : 8,
            height: active ? 12 : 8,
            decoration: BoxDecoration(
              color: reached ? color : (isDark ? CkColors.white24 : CkColors.neutral300),
              shape: BoxShape.circle,
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: 0.5),
                        blurRadius: 8,
                      ),
                    ]
                  : null,
            ),
          ),
          // Right connector (hidden for last)
          Expanded(
            child: isLast
                ? const SizedBox()
                : Container(height: 2, color: line),
          ),
        ],
      ),
    );
  }
}

class _FullSegment extends StatelessWidget {
  final String label;
  final Color color;
  final bool reached;
  final bool active;
  final bool isFirst;
  final bool isLast;
  final bool isDark;

  const _FullSegment({
    required this.label,
    required this.color,
    required this.reached,
    required this.active,
    required this.isFirst,
    required this.isLast,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final line = reached
        ? color
        : (isDark ? CkColors.white12 : CkColors.neutral300);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 24,
          child: Row(
            children: [
              Expanded(
                child: isFirst
                    ? const SizedBox()
                    : Container(height: 2, color: line),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: active ? 18 : 14,
                height: active ? 18 : 14,
                decoration: BoxDecoration(
                  color: reached
                      ? color
                      : (isDark ? CkColors.white24 : CkColors.neutral300),
                  shape: BoxShape.circle,
                  boxShadow: active
                      ? [
                          BoxShadow(
                            color: color.withValues(alpha: 0.55),
                            blurRadius: 10,
                          ),
                        ]
                      : null,
                ),
              ),
              Expanded(
                child: isLast
                    ? const SizedBox()
                    : Container(height: 2, color: line),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: reached
                ? color
                : (isDark ? CkColors.white54 : CkColors.neutral500),
          ),
        ),
      ],
    );
  }
}
