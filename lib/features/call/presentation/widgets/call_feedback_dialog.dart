import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';

import '../../../../core/network/api_client.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Post-call feedback prompt. 1–5 stars + optional comment + a
/// checkbox (only when the rated party is a business) to publish
/// the comment as a public review.
///
/// The dialog is intentionally non-blocking: tapping outside or the
/// "skip" link dismisses without submitting. We only nag the user
/// once per call — `[CallPage]` keeps a flag and won't re-open this
/// after dismissal.
///
/// API contract: `POST /calls/{id}/feedback` with
///   { call_id, rating, comment?, publish_as_review }
/// Backend resolves the rated party from the call row itself, so
/// this widget only needs the call_id.
class CallFeedbackDialog extends ConsumerStatefulWidget {
  const CallFeedbackDialog({
    super.key,
    required this.callId,
    required this.peerName,
    this.peerAvatar,
    this.peerIsBusiness = false,
    this.callDuration,
  });

  /// `calls.id` is TEXT in the schema (frontend-generated millisecond
  /// timestamp). Keep it as a String here so we don't truncate or
  /// reformat it — Postgres FKs would reject a numeric round-trip
  /// that loses leading zeros / precision.
  final String callId;
  final String peerName;
  final String? peerAvatar;
  final bool peerIsBusiness;
  final Duration? callDuration;

  /// Convenience launcher — returns true if the user submitted a
  /// rating (any rating), false / null if they skipped.
  static Future<bool?> show(
    BuildContext context, {
    required String callId,
    required String peerName,
    String? peerAvatar,
    bool peerIsBusiness = false,
    Duration? callDuration,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      isDismissible: true,
      builder: (_) => CallFeedbackDialog(
        callId: callId,
        peerName: peerName,
        peerAvatar: peerAvatar,
        peerIsBusiness: peerIsBusiness,
        callDuration: callDuration,
      ),
    );
  }

  @override
  ConsumerState<CallFeedbackDialog> createState() =>
      _CallFeedbackDialogState();
}

class _CallFeedbackDialogState extends ConsumerState<CallFeedbackDialog> {
  int _rating = 0;
  final TextEditingController _comment = TextEditingController();
  bool _publishAsReview = false;
  bool _submitting = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_rating == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Toca una estrella primero')),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      final api = ref.read(apiClientProvider);
      final res = await api.post(
        '/calls/${widget.callId}/feedback',
        body: {
          'call_id': widget.callId,
          'rating': _rating,
          'comment': _comment.text.trim(),
          'publish_as_review':
              widget.peerIsBusiness && _publishAsReview,
        },
      );
      final ok = res is Map && res['success'] == true;
      if (!mounted) return;
      if (ok) {
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('¡Gracias por tu opinión!'),
            duration: Duration(seconds: 2),
            backgroundColor: CkColors.success500,
          ),
        );
      } else {
        final err = (res is Map ? res['error'] : null) ??
            'No se pudo guardar la calificación';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err.toString())),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String _ratingLabel(int r) {
    switch (r) {
      case 1:
        return 'Muy mala';
      case 2:
        return 'Mala';
      case 3:
        return 'Regular';
      case 4:
        return 'Buena';
      case 5:
        return 'Excelente';
      default:
        return '¿Qué te pareció?';
    }
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: CkBnk.bnk1,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Drag handle.
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: CkColors.white30,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: CkColors.white12,
                      backgroundImage: (widget.peerAvatar != null &&
                              widget.peerAvatar!.isNotEmpty)
                          ? NetworkImage(widget.peerAvatar!)
                          : null,
                      child: (widget.peerAvatar == null ||
                              widget.peerAvatar!.isEmpty)
                          ? const Icon(
                              HugeIcons.strokeRoundedUser,
                              color: CkColors.white70,
                              size: 22,
                            )
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.peerName.isEmpty
                                ? 'Tu llamada'
                                : widget.peerName,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              color: CkColors.neutral0,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (widget.callDuration != null)
                            Text(
                              _formatDuration(widget.callDuration!),
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                color: CkColors.white60,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                // Stars.
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 1; i <= 5; i++)
                      _StarTap(
                        filled: i <= _rating,
                        onTap: () => setState(() => _rating = i),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Center(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 160),
                    child: Text(
                      _ratingLabel(_rating),
                      key: ValueKey(_rating),
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: _rating == 0
                            ? CkColors.white60
                            : (_rating <= 2
                                ? CkColors.error500
                                : (_rating == 3
                                    ? CkColors.warning400
                                    : CkColors.success500)),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                // Optional comment.
                TextField(
                  controller: _comment,
                  maxLines: 3,
                  minLines: 2,
                  maxLength: 500,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: CkColors.neutral0,
                    fontSize: 14,
                  ),
                  decoration: InputDecoration(
                    hintText: widget.peerIsBusiness
                        ? '¿Cómo fue la atención? (opcional)'
                        : 'Cuéntanos cómo estuvo la llamada (opcional)',
                    hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.white38,
                      fontSize: 14,
                    ),
                    counterStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.white38,
                      fontSize: 11,
                    ),
                    filled: true,
                    fillColor: CkColors.neutral0.withValues(alpha: 0.04),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                if (widget.peerIsBusiness) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Checkbox(
                        value: _publishAsReview,
                        onChanged: (v) =>
                            setState(() => _publishAsReview = v ?? false),
                        side: const BorderSide(color: CkColors.white54),
                        fillColor:
                            const WidgetStatePropertyAll(CkColors.info600),
                      ),
                      Expanded(
                        child: Text(
                          'Publicar como reseña pública del negocio',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            color: CkColors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: _submitting
                            ? null
                            : () => Navigator.of(context).pop(false),
                        style: TextButton.styleFrom(
                          padding:
                              const EdgeInsets.symmetric(vertical: 14),
                          backgroundColor:
                              CkColors.neutral0.withValues(alpha: 0.06),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          'Omitir',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            color: CkColors.neutral0,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: _submitting ? null : _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: CkColors.success500,
                          padding:
                              const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: _submitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation(
                                    CkColors.neutral0,
                                  ),
                                ),
                              )
                            : Text(
                                'Enviar',
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  color: CkColors.neutral0,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (h > 0) return 'Duración: $h:$m:$s';
    return 'Duración: $m:$s';
  }
}

class _StarTap extends StatelessWidget {
  const _StarTap({required this.filled, required this.onTap});
  final bool filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: AnimatedScale(
          duration: const Duration(milliseconds: 120),
          scale: filled ? 1.05 : 1.0,
          child: Icon(
            filled ? Icons.star_rounded : Icons.star_outline_rounded,
            size: 40,
            color: filled
                ? CkColors.warning400
                : CkColors.neutral0.withValues(alpha: 0.45),
          ),
        ),
      ),
    );
  }
}
