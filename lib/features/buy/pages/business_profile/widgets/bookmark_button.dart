part of '../../business_public_profile_page.dart';

// ── Bookmark button ───────────────────────────────────────────────────────────
class _BookmarkButton extends StatelessWidget {
  final AsyncValue<bool> isBookmarkedAsync;
  final bool isDark;
  final bool isBusy;
  final void Function(bool isBookmarked) onToggle;

  const _BookmarkButton({
    required this.isBookmarkedAsync,
    required this.isDark,
    required this.isBusy,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return isBookmarkedAsync.when(
      data: (isBookmarked) {
        return Container(
          height: 48,
          width: 48,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: isBookmarked ? kBpGradient : null,
            border: isBookmarked
                ? null
                : Border.all(
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.15)
                        : CkColors.neutral1000.withValues(alpha: 0.1),
                  ),
          ),
          child: IconButton(
            padding: EdgeInsets.zero,
            icon: Icon(
              isBookmarked
                  ? HugeIcons.strokeRoundedBookmark01
                  : HugeIcons.strokeRoundedBookmark02,
              size: 20,
              color: isBookmarked
                  ? CkColors.neutral0
                  : (isDark ? CkColors.white70 : CkColors.black54),
            ),
            onPressed: isBusy ? null : () => onToggle(isBookmarked),
          ),
        );
      },
      loading: () => Container(
        height: 48,
        width: 48,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.15)
                : CkColors.neutral1000.withValues(alpha: 0.1),
          ),
        ),
        child: const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      error: (_, _) => const SizedBox.shrink(),
    );
  }
}

