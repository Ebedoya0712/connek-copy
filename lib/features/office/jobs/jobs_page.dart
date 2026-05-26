import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:connek_frontend/core/ui/ui.dart';

import 'models/job_model.dart';
import 'providers/jobs_provider.dart';
import 'widgets/job_card.dart';
import 'job_details_sheet.dart';
import 'create_job_sheet.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class JobsPage extends ConsumerStatefulWidget {
  const JobsPage({super.key});

  @override
  ConsumerState<JobsPage> createState() => _JobsPageState();
}

class _JobsPageState extends ConsumerState<JobsPage> {
  String _selectedFilter = 'all'; // all | not_started | started | finished
  String _sortOrder = 'newest'; // newest | oldest
  String _query = '';

  List<Job> _applyFilters(List<Job> jobs) {
    var list = switch (_selectedFilter) {
      'not_started' =>
        jobs.where((j) => j.status == JobStatus.notStarted).toList(),
      'started' => jobs.where((j) => j.status == JobStatus.started).toList(),
      'finished' => jobs.where((j) => j.status == JobStatus.finished).toList(),
      _ => List<Job>.from(jobs),
    };

    if (_query.trim().isNotEmpty) {
      final q = _query.trim().toLowerCase();
      list = list.where((j) {
        return '${j.name} ${j.description}'.toLowerCase().contains(q);
      }).toList();
    }

    switch (_sortOrder) {
      case 'oldest':
        list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      default:
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }

    return list;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final jobsAsync = ref.watch(jobsProvider);

    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                const EmptySpace(),

                // ── Page header ──
                _PageHeader(
                  isDark: isDark,
                  onAdd: () => showAppBottomSheet(
                    context: context,
                    child: const CreateJobSheet(),
                  ),
                ),

                // ── Filter chips ──
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildFilterChip('All', 'all', isDark),
                        const SizedBox(width: 8),
                        _buildFilterChip('Not Started', 'not_started', isDark),
                        const SizedBox(width: 8),
                        _buildFilterChip('Started', 'started', isDark),
                        const SizedBox(width: 8),
                        _buildFilterChip('Finished', 'finished', isDark),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // ── Search + sort ──
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      Expanded(
                        child: _SearchBar(
                          isDark: isDark,
                          onChanged: (v) => setState(() => _query = v),
                        ),
                      ),
                      const SizedBox(width: 10),
                      _SortButton(
                        sortOrder: _sortOrder,
                        isDark: isDark,
                        onChanged: (s) => setState(() => _sortOrder = s),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // ── Jobs list ──
                ...jobsAsync.when(
                  loading: () => [
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 60),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  ],
                  error: (e, _) => [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 40,
                      ),
                      child: Center(
                        child: Text(
                          'Failed to load jobs: $e',
                          style: TextStyle(
                            color: CkColors.error400,
                            fontSize: 13,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ],
                  data: (jobs) {
                    final filtered = _applyFilters(jobs);
                    if (filtered.isEmpty) {
                      final hasFilter =
                          _selectedFilter != 'all' || _query.isNotEmpty;
                      return [
                        Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 60),
                          child: DsEmptyState.withIcon(
                            icon: HugeIcons.strokeRoundedBriefcase01,
                            text: hasFilter
                                ? 'No jobs match your filters'
                                : 'No jobs yet',
                            hint: hasFilter
                                ? 'Try changing your search or filter.'
                                : 'Create your first job to get started.',
                          ),
                        ),
                      ];
                    }
                    return filtered
                        .map(
                          (job) => Padding(
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                            child: JobCard(
                              job: job,
                              isDark: isDark,
                              onTap: () => showAppBottomSheet(
                                context: context,
                                child: JobDetailsSheet(job: job),
                              ),
                            ),
                          ),
                        )
                        .toList();
                  },
                ),

                const SizedBox(height: 100),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, String value, bool isDark) {
    final isSelected = _selectedFilter == value;
    return GestureDetector(
      onTap: () => setState(() => _selectedFilter = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          gradient: isSelected
              ? const LinearGradient(
                  colors: [CkColors.primary500, CkColors.primary700],
                )
              : null,
          color: isSelected
              ? null
              : (isDark
                  ? CkColors.neutral0.withValues(alpha: 0.07)
                  : CkColors.neutral1000.withValues(alpha: 0.05)),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? Colors.transparent
                : (isDark
                    ? CkColors.neutral0.withValues(alpha: 0.1)
                    : CkColors.neutral1000.withValues(alpha: 0.08)),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected
                ? CkColors.neutral0
                : (isDark ? CkColors.white70 : CkColors.black87),
            fontWeight: FontWeight.w600,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}

// ─── PAGE HEADER ────────────────────────────────────────────────────────────

class _PageHeader extends StatelessWidget {
  final bool isDark;
  final VoidCallback onAdd;

  const _PageHeader({required this.isDark, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const HeaderText('Jobs'),
                const SizedBox(height: 3),
                Text(
                  'Manage and assign jobs to your team.',
                  style: TextStyle(
                    fontSize: 12,
                    color: CkColors.neutral500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          ActionButton(
            icon: HugeIcons.strokeRoundedAdd01,
            label: 'Create',
            onTap: onAdd,
          ),
        ],
      ),
    );
  }
}

// ─── SEARCH BAR ─────────────────────────────────────────────────────────────

class _SearchBar extends StatelessWidget {
  final bool isDark;
  final ValueChanged<String> onChanged;

  const _SearchBar({required this.isDark, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 42,
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.06)
            : CkColors.neutral1000.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.08)
              : CkColors.neutral1000.withValues(alpha: 0.07),
        ),
      ),
      child: TextField(
        onChanged: onChanged,
        style: TextStyle(fontSize: 13),
        decoration: InputDecoration(
          hintText: 'Search jobs...',
          hintStyle: TextStyle(fontSize: 13, color: CkColors.neutral500),
          prefixIcon: Icon(
            HugeIcons.strokeRoundedSearch01,
            size: 18,
            color: CkColors.neutral500,
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 13),
        ),
      ),
    );
  }
}

// ─── SORT BUTTON ────────────────────────────────────────────────────────────

class _SortButton extends StatelessWidget {
  final String sortOrder;
  final bool isDark;
  final ValueChanged<String> onChanged;

  const _SortButton({
    required this.sortOrder,
    required this.isDark,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final orders = [
      ('newest', HugeIcons.strokeRoundedArrowDown01, 'Newest'),
      ('oldest', HugeIcons.strokeRoundedArrowUp01, 'Oldest'),
    ];

    void cycle() {
      final idx = orders.indexWhere((o) => o.$1 == sortOrder);
      final next = orders[(idx + 1) % orders.length];
      onChanged(next.$1);
    }

    final current = orders.firstWhere(
      (o) => o.$1 == sortOrder,
      orElse: () => orders.first,
    );

    return GestureDetector(
      onTap: cycle,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.07)
              : CkColors.neutral1000.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.09)
                : CkColors.neutral1000.withValues(alpha: 0.07),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(current.$2, size: 14, color: CkColors.primary500),
            const SizedBox(width: 5),
            Text(
              current.$3,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isDark ? CkColors.white70 : CkColors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

