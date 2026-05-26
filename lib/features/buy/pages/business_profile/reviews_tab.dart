import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:connek_frontend/core/network/api_client.dart';
import 'package:connek_frontend/features/auth/providers/accounts_provider.dart';
import 'package:connek_frontend/features/settings/providers/profile_provider.dart';

import 'providers.dart';
import 'shared_widgets.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessReviewsTab extends ConsumerWidget {
  final int businessId;
  const BusinessReviewsTab({super.key, required this.businessId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reviewsAsync = ref.watch(publicReviewsProvider(businessId));
    final profile      = ref.watch(profileProvider).value;
    final isDark       = Theme.of(context).brightness == Brightness.dark;

    return reviewsAsync.when(
      data: (reviews) => Column(
        children: [
          // ── Write a review button ──────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: GestureDetector(
              onTap: () => _showReviewSheet(context, ref, profile),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [CkColors.primary500, CkColors.primary700],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: CkColors.primary500.withValues(alpha: 0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(HugeIcons.strokeRoundedStar,
                        color: CkColors.neutral0, size: 16),
                    const SizedBox(width: 8),
                    Text(
                      'Calificar negocio',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.neutral0,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ── List ──────────────────────────────────────────────────
          if (reviews.isEmpty)
            Expanded(
              child: Center(
                child: BpEmptyState(
                  icon: HugeIcons.strokeRoundedStar,
                  message: 'Sé el primero en calificar',
                ),
              ),
            )
          else
            Expanded(
              child: ListView.separated(
                physics: const ClampingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                itemCount: reviews.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final review = reviews[index];
                  final name = (review['name'] ??
                          review['client_name'] ??
                          'Cliente')
                      .toString();
                  final rating = (review['rating'] as num?)?.toInt() ?? 5;
                  final note =
                      (review['note'] ?? review['content'] ?? '').toString();
                  // Backend may surface the reviewer photo under several
                  // keys depending on which join the response was built
                  // from. Try them in order; pass null if none look like
                  // a usable URL so the card falls back to the initial.
                  final image = (review['image'] ??
                          review['profile_image'] ??
                          review['photo_id'] ??
                          review['profile_url'])
                      ?.toString();
                  return BpReviewCard(
                    reviewerName: name,
                    reviewerImage: image,
                    rating: rating,
                    content: note,
                  );
                },
              ),
            ),
        ],
      ),
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
    );
  }

  void _showReviewSheet(
      BuildContext context, WidgetRef ref, dynamic profile) {
    if (profile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Inicia sesión para calificar')),
      );
      return;
    }
    final apiService = ref.read(apiClientProvider);
    final activeBusinessId = ref.read(activeBusinessProvider)?.id ?? 0;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ReviewSheet(
        businessId: businessId,
        clientId: profile.id,
        oboBusinessId: activeBusinessId,
        apiService: apiService,
        onSubmitted: () => ref.invalidate(publicReviewsProvider(businessId)),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Review bottom sheet
// ─────────────────────────────────────────────────────────────────────────────
class _ReviewSheet extends StatefulWidget {
  final int businessId;
  final int clientId;
  final int oboBusinessId;
  final ApiClient apiService;
  final VoidCallback onSubmitted;

  const _ReviewSheet({
    required this.businessId,
    required this.clientId,
    required this.oboBusinessId,
    required this.apiService,
    required this.onSubmitted,
  });

  @override
  State<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<_ReviewSheet> {
  int _rating = 0;
  final _noteController = TextEditingController();
  bool _loading = false;

  static const kIndigo = CkColors.primary500;
  static const kViolet = CkColors.secondary500;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final rootMessenger = ScaffoldMessenger.of(context);
    if (_rating == 0) {
      rootMessenger.showSnackBar(
        const SnackBar(content: Text('Selecciona una calificación')),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      // Goes through the backend (POST /business/reviews/create) so the
      // request carries the same auth as the rest of the app. The previous
      // direct-Supabase insert failed silently under RLS because the app
      // doesn't keep a Supabase auth session.
      final response = await widget.apiService.post(
        '/business/reviews/create',
        body: {
          'client_id': widget.clientId,
          'business_id': widget.businessId,
          'obo_business_id': widget.oboBusinessId,
          'rating': _rating,
          'content': _noteController.text.trim(),
        },
      );
      final ok = response is Map && response['success'] == true;
      if (!ok) {
        final err = (response is Map ? response['error'] : null) ??
            'No se pudo enviar la reseña';
        throw Exception(err);
      }
      widget.onSubmitted();
      if (mounted) {
        Navigator.pop(context);
        rootMessenger.showSnackBar(
          const SnackBar(
            content: Text('¡Gracias por tu reseña!'),
            backgroundColor: CkColors.success500,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        rootMessenger.showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = Theme.of(context).scaffoldBackgroundColor;

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        left: 20, right: 20, top: 8,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 40, height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: isDark ? CkColors.white24 : CkColors.black26,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [kIndigo, kViolet]),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(HugeIcons.strokeRoundedStar,
                    color: CkColors.neutral0, size: 18),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Calificar negocio',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 18, fontWeight: FontWeight.w700,
                        color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                      )),
                  Text('¿Cómo fue tu experiencia?',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 12,
                        color: isDark ? CkColors.white38 : CkColors.black38,
                      )),
                ],
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Star selector
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(5, (i) {
              final filled = i < _rating;
              return GestureDetector(
                onTap: () => setState(() => _rating = i + 1),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Icon(
                    filled
                        ? HugeIcons.strokeRoundedStar
                        : HugeIcons.strokeRoundedStarOff,
                    size: 36,
                    color: filled
                        ? CkColors.warning400
                        : (isDark ? CkColors.white24 : CkColors.black12),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 6),
          Text(
            _rating == 0 ? 'Toca una estrella' : _ratingLabel(_rating),
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 13,
              color: _rating == 0
                  ? (isDark ? CkColors.white30 : CkColors.black26)
                  : kIndigo,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 20),

          // Comment field
          TextField(
            controller: _noteController,
            maxLines: 3,
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14),
            decoration: InputDecoration(
              hintText: 'Escribe tu opinión (opcional)...',
              hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 14,
                color: isDark ? CkColors.white30 : CkColors.black26,
              ),
              filled: true,
              fillColor: isDark ? CkBnk.bnk1
                  : CkColors.neutral100,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: kIndigo, width: 1.5),
              ),
              contentPadding: const EdgeInsets.all(14),
            ),
          ),
          const SizedBox(height: 20),

          // Submit
          SizedBox(
            width: double.infinity,
            height: 52,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: _rating > 0
                    ? const LinearGradient(colors: [kIndigo, kViolet])
                    : null,
                color: _rating == 0
                    ? (isDark ? CkColors.white12 : CkColors.black12)
                    : null,
                borderRadius: BorderRadius.circular(14),
              ),
              child: ElevatedButton(
                onPressed: (_loading || _rating == 0) ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  foregroundColor: CkColors.neutral0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: _loading
                    ? const SizedBox(
                        width: 20, height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: CkColors.neutral0))
                    : Text('Enviar reseña',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontWeight: FontWeight.w600, fontSize: 15)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _ratingLabel(int r) => switch (r) {
        1 => 'Muy malo',
        2 => 'Malo',
        3 => 'Regular',
        4 => 'Bueno',
        5 => 'Excelente',
        _ => '',
      };
}
