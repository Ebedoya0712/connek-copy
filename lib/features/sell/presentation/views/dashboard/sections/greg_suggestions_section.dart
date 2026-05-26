import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:animate_do/animate_do.dart';
import 'package:connek_frontend/features/office/providers/greg_suggestions_provider.dart';
import 'package:connek_frontend/features/office/models/proactive_suggestion_model.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class GregSuggestionsSection extends ConsumerWidget {
  final int businessId;

  const GregSuggestionsSection({super.key, required this.businessId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suggestionsAsync = ref.watch(gregSuggestionsProvider(businessId));
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return suggestionsAsync.when(
      data: (suggestions) {
        if (suggestions.isEmpty) return const SizedBox.shrink();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Row(
                children: [
                  ShaderMask(
                    shaderCallback: (bounds) => const LinearGradient(
                      colors: [CkColors.primary500, CkColors.primary700],
                    ).createShader(bounds),
                    child: const Icon(
                      HugeIcons.strokeRoundedSparkles,
                      color: CkColors.neutral0,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Sugerencias de Greg',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 180,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: suggestions.length,
                itemBuilder: (context, index) {
                  final suggestion = suggestions[index];
                  return FadeInRight(
                    delay: Duration(milliseconds: index * 100),
                    child: _SuggestionCard(
                      suggestion: suggestion,
                      businessId: businessId,
                      isDark: isDark,
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 24),
          ],
        );
      },
      loading: () => const _LoadingShimmer(),
      error: (err, stack) => const SizedBox.shrink(),
    );
  }
}

class _SuggestionCard extends ConsumerStatefulWidget {
  final ProactiveSuggestion suggestion;
  final int businessId;
  final bool isDark;

  const _SuggestionCard({
    required this.suggestion,
    required this.businessId,
    required this.isDark,
  });

  @override
  ConsumerState<_SuggestionCard> createState() => _SuggestionCardState();
}

class _SuggestionCardState extends ConsumerState<_SuggestionCard> {
  bool _isApplying = false;

  Future<void> _handleApply() async {
    setState(() => _isApplying = true);
    try {
      final success = await ref
          .read(gregSuggestionsProvider(widget.businessId).notifier)
          .applySuggestion(widget.suggestion.id);

      if (mounted && success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Greg aplicó con éxito: ${widget.suggestion.title}'),
            backgroundColor: CkColors.success500,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isApplying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 280,
      margin: const EdgeInsets.all(8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: widget.isDark ? CkBnk.bnk1 : CkColors.neutral0,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: widget.isDark
              ? CkColors.white10
              : CkColors.neutral1000.withValues(alpha: 0.05),
        ),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: widget.isDark ? 0.2 : 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _buildTypeIcon(),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.suggestion.title,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: widget.isDark ? CkColors.neutral0 : CkColors.neutral1000,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Text(
              widget.suggestion.description,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                color: widget.isDark ? CkColors.white70 : CkColors.black54,
              ),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isApplying ? null : _handleApply,
              style: ElevatedButton.styleFrom(
                backgroundColor: CkColors.primary500,
                foregroundColor: CkColors.neutral0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(vertical: 8),
                elevation: 0,
              ),
              child: _isApplying
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(CkColors.neutral0),
                      ),
                    )
                  : Text(
                      'Aplicar Sugerencia',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTypeIcon() {
    IconData icon;
    Color color;
    switch (widget.suggestion.type) {
      case SuggestionType.coupon:
        icon = HugeIcons.strokeRoundedTicket01;
        color = CkColors.warning500;
        break;
      case SuggestionType.notification:
        icon = HugeIcons.strokeRoundedNotification01;
        color = CkColors.info500;
        break;
      case SuggestionType.schedule:
        icon = HugeIcons.strokeRoundedCalendar01;
        color = CkColors.success500;
        break;
      case SuggestionType.marketing:
        icon = HugeIcons.strokeRoundedMegaphone01;
        color = CkColors.secondary500;
        break;
    }
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: color, size: 16),
    );
  }
}

class _LoadingShimmer extends StatelessWidget {
  const _LoadingShimmer();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 180,
      child: Center(child: CircularProgressIndicator()),
    );
  }
}
