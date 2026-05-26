import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:cached_network_image/cached_network_image.dart';
import '../../../../staff/services/staff_service.dart';
import '../../../../staff/models/skill_model.dart';
import '../../../../staff/models/evaluation_model.dart';
import '../../../../../features/auth/providers/accounts_provider.dart';
import '../../../../../core/models/accounts_model.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// Providers for data fetching
final employeeSkillsProvider = FutureProvider.family<List<EmployeeSkill>, int>((
  ref,
  employeeId,
) {
  return ref.watch(staffServiceProvider).getEmployeeSkills(employeeId);
});

final employeeRatingProvider = FutureProvider.family<EmployeeRating?, int>((
  ref,
  employeeId,
) {
  return ref.watch(staffServiceProvider).getEmployeeRating(employeeId);
});

final employeePerformanceProvider =
    FutureProvider.family<
      Map<String, dynamic>?,
      ({int employeeId, int businessId})
    >((ref, arg) {
      return ref
          .watch(staffServiceProvider)
          .getEmployeePerformance(arg.employeeId, arg.businessId);
    });

class BusinessEmployeeProfileSheet extends ConsumerWidget {
  final Map<String, dynamic> employee;
  final int businessId;

  const BusinessEmployeeProfileSheet({
    super.key,
    required this.employee,
    required this.businessId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final employeeId = employee['id'] as int;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral1000;

    final skillsAsync = ref.watch(employeeSkillsProvider(employeeId));
    final ratingAsync = ref.watch(employeeRatingProvider(employeeId));
    final perfAsync = ref.watch(
      employeePerformanceProvider((
        employeeId: employeeId,
        businessId: businessId,
      )),
    );

    return Container(
      height: MediaQuery.of(context).size.height * 0.9,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // Handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: CkColors.neutral300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildCircleButton(
                  icon: HugeIcons.strokeRoundedCancel01,
                  onTap: () => Navigator.pop(context),
                  isDark: isDark,
                ),
                Text(
                  'Perfil del Empleado',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                ),
                const SizedBox(width: 40), // Placeholder for symmetry
              ],
            ),
          ),

          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Profile Header
                  _buildProfileHeader(context, isDark, textColor),
                  const SizedBox(height: 16),

                  // Switch to employee view
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        ref
                            .read(activeAccountProvider.notifier)
                            .selectEmployee(
                              EmployeeActiveAccount(
                                employeeId: employeeId,
                                businessId: businessId,
                                employeeName:
                                    employee['name'] as String? ?? 'Empleado',
                                imageUrl: employee['image'] as String?,
                              ),
                            );
                        Navigator.pop(context);
                        context.go('/employee');
                      },
                      icon: const Icon(HugeIcons.strokeRoundedUser, size: 18),
                      label: const Text('Ver como empleado'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: CkColors.success500,
                        foregroundColor: CkColors.neutral0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),

                  // Performance Stats
                  _buildSectionTitle('Rendimiento Operativo', textColor),
                  const SizedBox(height: 16),
                  perfAsync.when(
                    data: (perf) =>
                        _buildPerformanceStats(perf, isDark, textColor),
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (err, _) => Text('Error: $err'),
                  ),
                  const SizedBox(height: 32),

                  // Skills
                  _buildSectionTitle('Habilidades y Conocimientos', textColor),
                  const SizedBox(height: 16),
                  skillsAsync.when(
                    data: (skills) =>
                        _buildSkillsGrid(skills, isDark, textColor),
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (err, _) => Text('Error: $err'),
                  ),
                  const SizedBox(height: 32),

                  // Rating Summary
                  _buildSectionTitle('Evaluaciones de Clientes', textColor),
                  const SizedBox(height: 16),
                  ratingAsync.when(
                    data: (rating) =>
                        _buildRatingSummary(rating, isDark, textColor),
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (err, _) => Text('Error: $err'),
                  ),
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileHeader(
    BuildContext context,
    bool isDark,
    Color textColor,
  ) {
    final image =
        employee['image'] ??
        'https://images.unsplash.com/photo-1494790108377-be9c29b29330?auto=format&fit=crop&q=80';

    return Row(
      children: [
        CircleAvatar(
          radius: 40,
          backgroundImage: image.startsWith('http')
              ? CachedNetworkImageProvider(image) as ImageProvider
              : AssetImage(image) as ImageProvider,
        ),
        const SizedBox(width: 20),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                employee['name'] ?? 'Staff',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: textColor,
                ),
              ),
              Text(
                employee['role'] ?? 'Empleado',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 16,
                  color: isDark ? CkColors.neutral400 : CkColors.neutral600,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: employee['status'] == 'Activo'
                      ? CkColors.success500.withValues(alpha: 0.1)
                      : CkColors.error500.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  employee['status'] ?? 'Inactivo',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: employee['status'] == 'Activo'
                        ? CkColors.success500
                        : CkColors.error500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSectionTitle(String title, Color textColor) {
    return Text(
      title,
      style: TextStyle(fontFamily: 'GoogleSansFlex', 
        fontSize: 18,
        fontWeight: FontWeight.bold,
        color: textColor,
      ),
    );
  }

  Widget _buildPerformanceStats(
    Map<String, dynamic>? perf,
    bool isDark,
    Color textColor,
  ) {
    if (perf == null) return const Text('No hay datos de rendimiento');

    final hoursWorked = (perf['hours_worked'] as num?)?.toDouble() ?? 0.0;
    final taskProgress =
        (perf['task_completion_rate'] as num?)?.toDouble() ?? 0.0;

    return Row(
      children: [
        _buildStatCard(
          'Horas Trabajadas',
          '${hoursWorked.toStringAsFixed(1)}h',
          HugeIcons.strokeRoundedTimer01,
          CkColors.info500,
          isDark,
          textColor,
        ),
        const SizedBox(width: 12),
        _buildStatCard(
          'Tareas Completadas',
          '${(taskProgress * 100).round()}%',
          HugeIcons.strokeRoundedTask01,
          CkColors.warning500,
          isDark,
          textColor,
        ),
      ],
    );
  }

  Widget _buildStatCard(
    String label,
    String value,
    IconData icon,
    Color color,
    bool isDark,
    Color textColor,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? CkColors.neutral0.withValues(alpha: 0.05) : CkColors.neutral50,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? CkColors.white10 : CkColors.neutral1000.withValues(alpha: 0.05),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 12),
            Text(
              value,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 12,
                color: isDark ? CkColors.neutral400 : CkColors.neutral600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSkillsGrid(
    List<EmployeeSkill> skills,
    bool isDark,
    Color textColor,
  ) {
    if (skills.isEmpty) return const Text('No se han registrado habilidades');

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: skills
          .map((s) => _buildSkillChip(s, isDark, textColor))
          .toList(),
    );
  }

  Widget _buildSkillChip(EmployeeSkill skill, bool isDark, Color textColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.05)
            : CkColors.info500.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? CkColors.white10 : CkColors.info500.withValues(alpha: 0.1),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(skill.skill?.categoryEmoji ?? '📚'),
          const SizedBox(width: 6),
          Text(
            skill.skill?.name ?? 'Skill',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: textColor,
            ),
          ),
          const SizedBox(width: 8),
          Text(skill.starsDisplay, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildRatingSummary(
    EmployeeRating? rating,
    bool isDark,
    Color textColor,
  ) {
    if (rating == null || rating.totalEvaluations == 0) {
      return const Text('Sin evaluaciones todavía');
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.05)
            : CkColors.warning500.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? CkColors.white10 : CkColors.warning500.withValues(alpha: 0.1),
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                rating.formattedRating,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 48,
                  fontWeight: FontWeight.bold,
                  color: textColor,
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    rating.starsDisplay,
                    style: const TextStyle(fontSize: 20),
                  ),
                  Text(
                    'Basado en ${rating.totalEvaluations} evaluaciones',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12,
                      color: isDark ? CkColors.neutral400 : CkColors.neutral600,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (rating.recentEvaluations.isNotEmpty) ...[
            const Divider(height: 32),
            ...rating.recentEvaluations
                .take(2)
                .map(
                  (e) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              e.starsDisplay,
                              style: const TextStyle(fontSize: 12),
                            ),
                            const Spacer(),
                            Text(
                              _formatDate(e.createdAt),
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 12,
                                color: CkColors.neutral500,
                              ),
                            ),
                          ],
                        ),
                        if (e.comment != null)
                          Text(
                            e.comment!,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 14,
                              fontStyle: FontStyle.italic,
                              color: textColor,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
          ],
        ],
      ),
    );
  }

  String _formatDate(DateTime dt) {
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  Widget _buildCircleButton({
    required IconData icon,
    required VoidCallback onTap,
    required bool isDark,
    Color? color,
    Color? iconColor,
    double size = 40,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(size / 2),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color ?? (isDark ? CkColors.white10 : CkColors.neutral200),
          shape: BoxShape.circle,
        ),
        child: Icon(
          icon,
          size: 20,
          color: iconColor ?? (isDark ? CkColors.neutral0 : CkColors.black87),
        ),
      ),
    );
  }
}
