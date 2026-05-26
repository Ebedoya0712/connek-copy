import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';

import '../../../core/constants/business_categories.dart';
import '../../../core/theme/locale_provider.dart';
import '../providers/recent_searches_provider.dart';
import '../services/smart_query_parser.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Suggestions panel shown above the search results when:
/// - Input is empty → show recent searches + popular categories.
/// - Input has < 3 chars → show suggestions matching the partial input.
/// - Input matches a known category → show "related searches" for that intent.
class SearchSuggestionsWidget extends ConsumerWidget {
  final String query;
  final ValueChanged<String> onSuggestionTap;

  const SearchSuggestionsWidget({
    super.key,
    required this.query,
    required this.onSuggestionTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationProvider).value ?? const {};
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final recents = ref.watch(recentSearchesProvider);
    final trimmed = query.trim();

    final sections = <Widget>[];

    if (trimmed.isEmpty) {
      if (recents.isNotEmpty) {
        sections.add(_RecentSearchesSection(
          recents: recents,
          isDark: isDark,
          t: t,
          onTap: onSuggestionTap,
          onRemove: (q) =>
              ref.read(recentSearchesProvider.notifier).remove(q),
          onClearAll: () =>
              ref.read(recentSearchesProvider.notifier).clear(),
        ));
      }
      sections.add(_PopularCategoriesSection(
        isDark: isDark,
        t: t,
        onTap: onSuggestionTap,
      ));
    } else {
      final parsed = SmartQueryParser.parse(trimmed);
      final hasIntent = parsed.categoryId != null;
      final matchingCategories = _matchCategoriesByPrefix(trimmed);

      if (hasIntent && parsed.categoryName != null) {
        sections.add(_IntentSection(
          parsed: parsed,
          isDark: isDark,
          t: t,
          onTap: onSuggestionTap,
        ));
      }

      if (matchingCategories.isNotEmpty) {
        sections.add(_MatchingCategoriesSection(
          query: trimmed,
          categories: matchingCategories,
          isDark: isDark,
          t: t,
          onTap: onSuggestionTap,
        ));
      }
    }

    if (sections.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < sections.length; i++) ...[
          sections[i],
          if (i < sections.length - 1) const SizedBox(height: 16),
        ],
      ],
    );
  }

  /// Filters categories whose name starts with the query (case-insensitive,
  /// accent-insensitive). Returns up to 6 entries.
  static List<BusinessCategory> _matchCategoriesByPrefix(String query) {
    final needle = _strip(query.toLowerCase());
    if (needle.isEmpty) return const [];
    final hits = <BusinessCategory>[];
    for (final cat in BusinessCategories.all) {
      final hay = _strip(cat.name.toLowerCase());
      if (hay.startsWith(needle) || hay.contains(' $needle')) {
        hits.add(cat);
        if (hits.length >= 6) break;
      }
    }
    return hits;
  }

  static String _strip(String s) {
    const map = {
      'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u',
      'ñ': 'n', 'ü': 'u',
    };
    var out = s;
    map.forEach((k, v) => out = out.replaceAll(k, v));
    return out;
  }
}

// ── Sections ────────────────────────────────────────────────────────────────

class _RecentSearchesSection extends StatelessWidget {
  final List<String> recents;
  final bool isDark;
  final Map<String, String> t;
  final ValueChanged<String> onTap;
  final ValueChanged<String> onRemove;
  final VoidCallback onClearAll;

  const _RecentSearchesSection({
    required this.recents,
    required this.isDark,
    required this.t,
    required this.onTap,
    required this.onRemove,
    required this.onClearAll,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _SectionHeader(
                label: t['search_recent'] ?? 'Recent searches',
                isDark: isDark,
              ),
              GestureDetector(
                onTap: onClearAll,
                child: Text(
                  t['search_clear_all'] ?? 'Clear all',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: CkColors.info500,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        ...recents.map((q) => _RecentRow(
              query: q,
              isDark: isDark,
              onTap: () => onTap(q),
              onRemove: () => onRemove(q),
            )),
      ],
    );
  }
}

class _RecentRow extends StatelessWidget {
  final String query;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  const _RecentRow({
    required this.query,
    required this.isDark,
    required this.onTap,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final mutedColor =
        isDark ? CkColors.neutral400 : CkColors.neutral500;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral900;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Icon(HugeIcons.strokeRoundedClock01, size: 18, color: mutedColor),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                query,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 14,
                  color: textColor,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
            GestureDetector(
              onTap: onRemove,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(Icons.close, size: 16, color: mutedColor),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PopularCategoriesSection extends StatelessWidget {
  final bool isDark;
  final Map<String, String> t;
  final ValueChanged<String> onTap;

  const _PopularCategoriesSection({
    required this.isDark,
    required this.t,
    required this.onTap,
  });

  static const _popularIds = [
    'barbershop',
    'spa',
    'restaurant',
    'gym',
    'cleaning',
    'plumbing',
    'auto_repair',
    'tech',
  ];

  @override
  Widget build(BuildContext context) {
    final lookup = {
      for (final c in BusinessCategories.all) c.id: c,
    };
    final popular = _popularIds
        .map((id) => lookup[id])
        .whereType<BusinessCategory>()
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _SectionHeader(
            label: t['search_popular'] ?? 'Popular searches',
            isDark: isDark,
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: popular
                .map((c) => _CategoryChip(
                      category: c,
                      isDark: isDark,
                      onTap: () => onTap(c.name),
                    ))
                .toList(),
          ),
        ),
      ],
    );
  }
}

class _MatchingCategoriesSection extends StatelessWidget {
  final String query;
  final List<BusinessCategory> categories;
  final bool isDark;
  final Map<String, String> t;
  final ValueChanged<String> onTap;

  const _MatchingCategoriesSection({
    required this.query,
    required this.categories,
    required this.isDark,
    required this.t,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _SectionHeader(
            label: t['search_categories'] ?? 'Categories',
            isDark: isDark,
          ),
        ),
        const SizedBox(height: 6),
        ...categories.map((c) => _SuggestionRow(
              icon: c.icon,
              label: c.name,
              isDark: isDark,
              onTap: () => onTap(c.name),
            )),
      ],
    );
  }
}

class _IntentSection extends StatelessWidget {
  final ParsedSmartQuery parsed;
  final bool isDark;
  final Map<String, String> t;
  final ValueChanged<String> onTap;

  const _IntentSection({
    required this.parsed,
    required this.isDark,
    required this.t,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final categoryName = parsed.categoryName!;
    final location = parsed.location;
    final hint = location != null
        ? '$categoryName · $location'
        : categoryName;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [CkColors.primary500, CkColors.primary700],
          ),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => onTap(parsed.cleanedQuery),
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              child: Row(
                children: [
                  const Icon(HugeIcons.strokeRoundedSparkles,
                      color: CkColors.neutral0, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t['search_did_you_mean'] ?? 'Did you mean',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: CkColors.neutral0.withValues(alpha: 0.85),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          hint,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: CkColors.neutral0,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.arrow_forward_rounded,
                      color: CkColors.neutral0, size: 18),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Atoms ───────────────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String label;
  final bool isDark;

  const _SectionHeader({required this.label, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final color =
        isDark ? CkColors.neutral400 : CkColors.neutral500;
    return Text(
      label,
      style: TextStyle(fontFamily: 'GoogleSansFlex', 
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: color,
        letterSpacing: 0.4,
      ),
    );
  }
}

class _SuggestionRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isDark;
  final VoidCallback onTap;

  const _SuggestionRow({
    required this.icon,
    required this.label,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final mutedColor =
        isDark ? CkColors.neutral400 : CkColors.neutral500;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral900;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Icon(icon, size: 18, color: mutedColor),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 14,
                  color: textColor,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
            Icon(Icons.north_west_rounded, size: 14, color: mutedColor),
          ],
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  final BusinessCategory category;
  final bool isDark;
  final VoidCallback onTap;

  const _CategoryChip({
    required this.category,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? CkBnk.bnk2 : CkColors.neutral100;
    final border =
        isDark ? CkColors.neutral700 : CkColors.neutral200;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral900;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: border, width: 1),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(category.icon, size: 14, color: textColor),
              const SizedBox(width: 6),
              Text(
                category.name,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 13,
                  color: textColor,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
