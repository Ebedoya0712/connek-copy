import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/ui/ui.dart';
import 'package:provider/provider.dart';
import '../models/project_model.dart';
import '../providers/projects_provider.dart';
import '../widgets/project_card.dart';
import '../widgets/create_project_dialog.dart';
import 'project_detail_page.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class ProjectsPage extends StatefulWidget {
  final int businessId;
  final int? employeeId;

  const ProjectsPage({
    super.key,
    required this.businessId,
    this.employeeId,
  });

  @override
  State<ProjectsPage> createState() => _ProjectsPageState();
}

class _ProjectsPageState extends State<ProjectsPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<ProjectsProvider>().loadProjects(widget.businessId);
    });
  }

  void _openCreateDialog() {
    showDialog(
      context: context,
      builder: (ctx) => ChangeNotifierProvider.value(
        value: context.read<ProjectsProvider>(),
        child: CreateProjectDialog(
          businessId: widget.businessId,
          createdBy: widget.employeeId,
          onCreated: (project) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ChangeNotifierProvider.value(
                  value: context.read<ProjectsProvider>(),
                  child: ProjectDetailPage(
                    project: project,
                    businessId: widget.businessId,
                    employeeId: widget.employeeId,
                  ),
                ),
              ),
            ).then((_) {
              if (mounted) {
                context
                    .read<ProjectsProvider>()
                    .loadProjects(widget.businessId);
              }
            });
          },
        ),
      ),
    );
  }

  void _openProject(ProjectModel project) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider.value(
          value: context.read<ProjectsProvider>(),
          child: ProjectDetailPage(
            project: project,
            businessId: widget.businessId,
            employeeId: widget.employeeId,
          ),
        ),
      ),
    ).then((_) {
      if (mounted) {
        context.read<ProjectsProvider>().loadProjects(widget.businessId);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 16, 8),
            child: Row(
              children: [
                IconButton(
                  icon: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: theme.colorScheme.onSurface),
                  onPressed: () => Navigator.pop(context),
                ),
                const SizedBox(width: 4),
                Text('Proyectos', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          Expanded(child: Consumer<ProjectsProvider>(
          builder: (ctx, provider, _) {
            final projects = provider.projects;

            // KPI values
            final total = projects.length;
            final totalBudget = projects.fold<int>(
                0, (sum, p) => sum + (p.budgetCents ?? 0));
            final avgProgress = projects.isEmpty
                ? 0.0
                : projects.fold<double>(0, (s, p) => s + p.progressPct) /
                    projects.length;

            return Stack(
              children: [
                CustomScrollView(
                  slivers: [
                    const SliverToBoxAdapter(child: SizedBox(height: 220)),

                    // KPI row
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _KpiChip(
                              icon: HugeIcons.strokeRoundedFolder01,
                              label: '$total proyectos',
                              color: CkColors.primary500,
                            ),
                            if (totalBudget > 0)
                              _KpiChip(
                                icon: HugeIcons.strokeRoundedMoney01,
                                label:
                                    '\$${(totalBudget / 100).toStringAsFixed(0)}',
                                color: CkColors.success500,
                              ),
                            _KpiChip(
                              icon: HugeIcons.strokeRoundedChartIncrease,
                              label: '${(avgProgress * 100).toInt()}% prom.',
                              color: CkColors.warning500,
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Projects list or empty state
                    if (provider.isLoading)
                      const SliverFillRemaining(
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (projects.isEmpty)
                      SliverFillRemaining(
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: DsEmptyState.withAction(
                              icon: HugeIcons.strokeRoundedFolder01,
                              text: 'Sin proyectos aún',
                              hint:
                                  'Crea tu primer proyecto para organizar el trabajo de tu equipo.',
                              actionLabel: 'Crear Proyecto',
                              onAction: _openCreateDialog,
                            ),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
                        sliver: SliverList(
                          delegate: SliverChildBuilderDelegate(
                            (ctx, i) => ProjectCard(
                              project: projects[i],
                              onTap: () => _openProject(projects[i]),
                              onDelete: () async {
                                await provider.deleteProject(projects[i].id);
                              },
                            ),
                            childCount: projects.length,
                          ),
                        ),
                      ),
                      const SliverToBoxAdapter(child: SizedBox(height: 16)),
                  ],
                ),

                // FAB
                Positioned(
                  bottom: 16,
                  right: 16,
                  child: FloatingActionButton.extended(
                    heroTag: 'projects_fab',
                    onPressed: _openCreateDialog,
                    backgroundColor: CkColors.primary500,
                    foregroundColor: CkColors.neutral0,
                    icon: const Icon(HugeIcons.strokeRoundedAdd01),
                    label: const Text('Nuevo Proyecto',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            );
          },
        )),
        ],
      ),
    );
  }
}

class _KpiChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _KpiChip(
      {required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withAlpha(18),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withAlpha(50)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(label,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: color)),
        ],
      ),
    );
  }
}

