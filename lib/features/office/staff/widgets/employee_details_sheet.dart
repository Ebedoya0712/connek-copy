import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:image_picker/image_picker.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:provider/provider.dart' as p;
import 'package:intl/intl.dart';

import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/app_dialog.dart';

import '../../../../core/network/api_client.dart';
import '../../services/office_staff_service.dart';

import '../models/team_model.dart';
import '../providers/time_tracking_provider.dart';
import '../../widgets/employee_gps_sheet.dart';
import '../providers/activity_feed_provider.dart';
import '../providers/evaluations_provider.dart';
import '../providers/employee_performance_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

bool _isValidUrl(String? url) =>
    url != null &&
    url.isNotEmpty &&
    (url.startsWith('http://') || url.startsWith('https://'));

void showEmployeeDetailsSheet(
  BuildContext context, {
  required int businessId,
  required int employeeId,
  int? evaluatorEmployeeId,
  Map<String, dynamic>? employee,
  EmployeeInfo? employeeInfo,
}) {
  if (employeeId <= 0) return;

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) {
      // This bottom sheet can be opened from routes that are not under
      // StaffManagementPage's MultiProvider, so we scope the required providers here.
      return p.MultiProvider(
        providers: [
          p.ChangeNotifierProvider(create: (_) => TimeTrackingProvider()),
          p.ChangeNotifierProvider(create: (_) => ActivityFeedProvider()),
          p.ChangeNotifierProvider(create: (_) => EvaluationsProvider()),
          p.ChangeNotifierProvider(
            create: (_) => EmployeePerformanceProvider(),
          ),
        ],
        child: _EmployeeDetailsSheet(
          businessId: businessId,
          employeeId: employeeId,
          evaluatorEmployeeId: evaluatorEmployeeId,
          employee: employee,
          employeeInfo: employeeInfo,
        ),
      );
    },
  );
}

class _EmployeeDetailsSheet extends ConsumerStatefulWidget {
  final int businessId;
  final int employeeId;
  final int? evaluatorEmployeeId;
  final Map<String, dynamic>? employee;
  final EmployeeInfo? employeeInfo;

  const _EmployeeDetailsSheet({
    required this.businessId,
    required this.employeeId,
    this.evaluatorEmployeeId,
    this.employee,
    this.employeeInfo,
  });

  @override
  ConsumerState<_EmployeeDetailsSheet> createState() =>
      _EmployeeDetailsSheetState();
}

class _EmployeeDetailsSheetState extends ConsumerState<_EmployeeDetailsSheet> {
  bool _kickoffDone = false;

  int _peerRating = 5;
  final TextEditingController _peerCommentController = TextEditingController();
  bool _peerSubmitting = false;

  @override
  void initState() {
    super.initState();

    // Defer provider calls until after the first frame.
    // Calling fetch() methods during build (e.g. from didChangeDependencies)
    // can trigger notifyListeners() while widgets are building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _kickoffDone) return;
      _kickoffDone = true;

      try {
        p.Provider.of<TimeTrackingProvider>(
          context,
          listen: false,
        ).fetchTimeLogs(widget.employeeId);
      } catch (_) {}
      try {
        p.Provider.of<EmployeePerformanceProvider>(
          context,
          listen: false,
        ).fetchSummary(widget.businessId, widget.employeeId);
      } catch (_) {}
      try {
        p.Provider.of<ActivityFeedProvider>(
          context,
          listen: false,
        ).fetchEmployeeActivities(widget.employeeId);
      } catch (_) {}
      try {
        p.Provider.of<EvaluationsProvider>(
          context,
          listen: false,
        ).fetchEmployeeRating(widget.employeeId);
        p.Provider.of<EvaluationsProvider>(
          context,
          listen: false,
        ).fetchEvaluations(widget.employeeId);
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    _peerCommentController.dispose();
    super.dispose();
  }

  Future<void> _submitPeerFeedback() async {
    if (_peerSubmitting) return;

    setState(() {
      _peerSubmitting = true;
    });

    try {
      final api = ref.read(apiClientProvider);
      final comment = _peerCommentController.text.trim();

      final body = <String, dynamic>{
        'business_id': widget.businessId,
        'employee_id': widget.employeeId,
        'rating': _peerRating,
        if (widget.evaluatorEmployeeId != null)
          'evaluator_employee_id': widget.evaluatorEmployeeId,
        if (comment.isNotEmpty) 'comment': comment,
      };

      final response = await api.postUrlEncoded('/peer-feedback', body);

      final ok =
          response != null &&
          (response is Map) &&
          (response['success'] == true || response['data'] != null);

      if (!mounted) return;

      if (ok) {
        _peerCommentController.clear();

        try {
          p.Provider.of<EmployeePerformanceProvider>(
            context,
            listen: false,
          ).fetchSummary(widget.businessId, widget.employeeId);
        } catch (_) {}

        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Feedback enviado.')));
      } else {
        final msg = response is Map
            ? (response['error'] ?? response['message'] ?? 'Error')
            : 'Error';
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('No se pudo enviar: $msg')));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error enviando feedback: $e')));
    } finally {
      if (mounted) {
        setState(() {
          _peerSubmitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final emp = widget.employee;
    final empInfo = widget.employeeInfo;

    final name = (emp?['name'] ?? empInfo?.name ?? 'Empleado').toString();
    final role = (emp?['role'] ?? '').toString();
    final email = (emp?['email'] ?? empInfo?.email ?? '').toString();
    final status = (emp?['status'] ?? '').toString();
    final isBot = (emp?['type'] ?? '') == 'bot';

    final imageUrl = (emp?['image'] ?? empInfo?.profileImage)?.toString();

    final num? priceNum = (() {
      final dynamic p1 = emp?['price'];
      if (p1 is num) return p1;
      final dynamic p2 = empInfo?.price;
      if (p2 is num) return p2;
      return null;
    })();
    final currency = (emp?['currency'] ?? empInfo?.currency ?? 'USD')
        .toString();
    final frequency = (emp?['frequency'] ?? empInfo?.frequency ?? 'hourly')
        .toString();

    final skillsRaw = (emp?['skills'] ?? '').toString().trim();
    final skills = skillsRaw.isEmpty
        ? const <String>[]
        : skillsRaw
              .split(',')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.86,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, scrollController) {
        return Material(
          child: SingleChildScrollView(
            controller: scrollController,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundImage: _isValidUrl(imageUrl)
                          ? NetworkImage(imageUrl!)
                          : null,
                      child: !_isValidUrl(imageUrl)
                          ? Icon(isBot ? HugeIcons.strokeRoundedRobot01 : HugeIcons.strokeRoundedUser)
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (role.trim().isNotEmpty)
                            AppText.muted(role, maxLines: 1),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(HugeIcons.strokeRoundedCancel01),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (status.trim().isNotEmpty) AppBadge.secondary(status),
                    if (isBot) const AppBadge(text: 'Bot'),
                    if (priceNum != null)
                      AppBadge.secondary(
                        frequency == 'hourly'
                            ? '$currency ${priceNum.toString()}/h'
                            : '$currency ${priceNum.toString()} ($frequency)',
                      ),
                  ],
                ),
                const SizedBox(height: 12),

                // Botón GPS en vivo
                GestureDetector(
                  onTap: () => showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    useRootNavigator: true,
                    backgroundColor: Theme.of(context).colorScheme.surface,
                    builder: (_) => DraggableScrollableSheet(
                      initialChildSize: 0.85,
                      minChildSize: 0.5,
                      maxChildSize: 0.95,
                      builder: (_, sc) => EmployeeGpsSheet(
                        employeeId: widget.employeeId,
                        businessId: widget.businessId,
                        employeeName: name,
                        employeeImage: imageUrl,
                        employeeRole: role,
                      ),
                    ),
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: CkColors.success500.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: CkColors.success500.withValues(alpha: 0.25)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(HugeIcons.strokeRoundedLocation01, size: 16, color: CkColors.success500),
                        SizedBox(width: 8),
                        Text(
                          'Ver GPS en vivo',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: CkColors.success500,
                          ),
                        ),
                        SizedBox(width: 4),
                        Icon(HugeIcons.strokeRoundedArrowRight01, size: 16, color: CkColors.success500),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                // ── Action buttons: Message / Call / Delete ──
                Row(
                  children: [
                    Expanded(
                      child: _ActionChip(
                        icon: HugeIcons.strokeRoundedMessage01,
                        label: 'Message',
                        color: CkColors.primary500,
                        onTap: () => showAppDialog(
                          context: context,
                          title: 'Coming Soon',
                          description: 'Messaging staff directly will be available soon.',
                          icon: HugeIcons.strokeRoundedMessage01,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _ActionChip(
                        icon: HugeIcons.strokeRoundedCall,
                        label: 'Call',
                        color: CkColors.success500,
                        onTap: () => showAppDialog(
                          context: context,
                          title: 'Coming Soon',
                          description: 'Calling staff directly will be available soon.',
                          icon: HugeIcons.strokeRoundedCall,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _ActionChip(
                        icon: HugeIcons.strokeRoundedEdit01,
                        label: 'Edit',
                        color: CkColors.warning500,
                        onTap: () => showModalBottomSheet(
                          context: context,
                          isScrollControlled: true,
                          useSafeArea: true,
                          builder: (_) => _EditStaffSheet(
                            staffId: widget.employeeId,
                            initialName: name,
                            initialRole: role,
                            initialImageUrl: imageUrl,
                            initialDescription: (emp?['description'] ?? '').toString(),
                            initialPhone: (emp?['phone'] ?? '').toString(),
                            ref: ref,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _ActionChip(
                        icon: HugeIcons.strokeRoundedDelete01,
                        label: 'Delete',
                        color: CkColors.error500,
                        onTap: () => showAppDialog(
                          context: context,
                          title: 'Delete Staff',
                          description: 'Are you sure you want to remove $name from your team? This cannot be undone.',
                          icon: HugeIcons.strokeRoundedDelete01,
                          okText: 'Delete',
                          cancelText: 'Cancel',
                          destructive: true,
                          okCallback: () async {
                            try {
                              final api = ref.read(apiClientProvider);
                              await api.delete('/staff/${widget.employeeId}');
                            } catch (_) {}
                            if (context.mounted) Navigator.pop(context);
                          },
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                p.Consumer<EmployeePerformanceProvider>(
                  builder: (context, perf, child) {
                    final s = perf.summary;
                    return AppCard(
                      title: 'Horas y cumplimiento',
                      description:
                          'Resumen para decidir bonos y desempeño (estimado vs trabajado).',
                      footer: Align(
                        alignment: Alignment.centerRight,
                        child: AppButton.outline(
                          text: 'Actualizar',
                          icon: HugeIcons.strokeRoundedRefresh,
                          onPressed: perf.isLoading
                              ? null
                              : () => perf.fetchSummary(
                                  widget.businessId,
                                  widget.employeeId,
                                ),
                        ),
                      ),
                      child: perf.isLoading
                          ? const LinearProgressIndicator(minHeight: 2)
                          : (s == null
                                ? Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      AppText.muted(
                                        perf.error ??
                                            'No hay datos suficientes todavía.',
                                      ),
                                    ],
                                  )
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _kv(
                                        'Horas trabajadas',
                                        '${s.totalHours} h',
                                      ),
                                      const SizedBox(height: 6),
                                      _kv('Registros', s.logCount.toString()),
                                      const SizedBox(height: 6),
                                      _kv(
                                        'Tareas asignadas',
                                        s.tasksTotal.toString(),
                                      ),
                                      const SizedBox(height: 6),
                                      _kv(
                                        'Completadas',
                                        s.tasksCompleted.toString(),
                                      ),
                                      const SizedBox(height: 6),
                                      _kv(
                                        'Vencidas',
                                        s.tasksOverdue.toString(),
                                      ),
                                      const SizedBox(height: 6),
                                      _kv(
                                        'Horas incumplidas (vencidas)',
                                        '${s.overdueGapHours} h',
                                      ),
                                      const SizedBox(height: 6),
                                      _kv(
                                        'Horas extra (vs estimado)',
                                        '${s.overtimeHoursTotal} h',
                                      ),
                                      if (s.topTasks.isNotEmpty) ...[
                                        const SizedBox(height: 10),
                                        const Divider(height: 16),
                                        Text(
                                          'Top tareas por horas',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        ...s.topTasks.take(5).map((t) {
                                          final title = (t['title'] ?? 'Tarea')
                                              .toString();
                                          final logged =
                                              (t['logged_hours'] ?? 0)
                                                  .toString();
                                          final est =
                                              (t['estimated_hours'] ?? 0)
                                                  .toString();
                                          final overdue =
                                              (t['is_overdue'] == true)
                                              ? ' • VENCIDA'
                                              : '';
                                          return Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 8,
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  title,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                AppText.muted(
                                                  '$logged h • Est: $est h$overdue',
                                                  maxLines: 1,
                                                ),
                                              ],
                                            ),
                                          );
                                        }),
                                      ],
                                      if (perf.error != null) ...[
                                        const SizedBox(height: 8),
                                        AppText.muted(perf.error!),
                                      ],
                                    ],
                                  )),
                    );
                  },
                ),

                const SizedBox(height: 12),

                p.Consumer<EmployeePerformanceProvider>(
                  builder: (context, perf, child) {
                    final peer = perf.summary?.peerFeedback;

                    return AppCard(
                      title: 'Opiniones del equipo',
                      description:
                          'Lo que opinan otros empleados (peer feedback).',
                      child: perf.isLoading
                          ? const LinearProgressIndicator(minHeight: 2)
                          : (peer == null
                                ? AppText.muted(
                                    'Sin feedback del equipo todavía.',
                                  )
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _kv(
                                        'Promedio',
                                        peer.averageRating.toStringAsFixed(2),
                                      ),
                                      const SizedBox(height: 6),
                                      _kv(
                                        'Total',
                                        peer.totalFeedback.toString(),
                                      ),
                                      const SizedBox(height: 12),
                                      const Divider(height: 16),
                                      Text(
                                        'Dejar feedback',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: AppSelect<int>(
                                              value: _peerRating,
                                              onChanged: (value) {
                                                if (_peerSubmitting) return;
                                                if (value == null) {
                                                  return;
                                                }
                                                setState(() {
                                                  _peerRating = value;
                                                });
                                              },
                                              options: const {
                                                5: '★★★★★ (5)',
                                                4: '★★★★☆ (4)',
                                                3: '★★★☆☆ (3)',
                                                2: '★★☆☆☆ (2)',
                                                1: '★☆☆☆☆ (1)',
                                              },
                                              placeholder: 'Calificación',
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          AppButton.primary(
                                            text: _peerSubmitting
                                                ? 'Enviando'
                                                : 'Enviar',
                                            icon: HugeIcons.strokeRoundedSent,
                                            onPressed: _peerSubmitting
                                                ? null
                                                : _submitPeerFeedback,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      TextField(
                                        controller: _peerCommentController,
                                        enabled: !_peerSubmitting,
                                        decoration: const InputDecoration(
                                          labelText: 'Comentario (opcional)',
                                          border: OutlineInputBorder(),
                                        ),
                                        minLines: 2,
                                        maxLines: 4,
                                      ),
                                      if (peer.recent.isNotEmpty) ...[
                                        const SizedBox(height: 10),
                                        const Divider(height: 16),
                                        ...peer.recent.take(5).map((e) {
                                          final comment = (e.comment ?? '')
                                              .trim();
                                          final task = (e.taskTitle ?? '')
                                              .trim();
                                          final stars = List.filled(
                                            e.rating,
                                            '★',
                                          ).join();
                                          return Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 10,
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '${e.evaluatorName} • $stars',
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                if (task.isNotEmpty)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                          top: 2,
                                                        ),
                                                    child: AppText.muted(
                                                      task,
                                                      maxLines: 1,
                                                    ),
                                                  ),
                                                if (comment.isNotEmpty)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                          top: 2,
                                                        ),
                                                    child: AppText.muted(
                                                      comment,
                                                      maxLines: 2,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          );
                                        }),
                                      ],
                                    ],
                                  )),
                    );
                  },
                ),

                AppCard(
                  title: 'Detalles',
                  description: 'Información del empleado.',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (email.trim().isNotEmpty)
                        _kv('Email', email)
                      else
                        _kv('Email', '—'),
                      if (skills.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _kv('Habilidades', skills.take(8).join(', ')),
                      ],
                      if ((emp?['description'] ?? '')
                          .toString()
                          .trim()
                          .isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: _kv(
                            'Descripción',
                            (emp?['description']).toString(),
                          ),
                        ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                p.Consumer<EvaluationsProvider>(
                  builder: (context, evals, child) {
                    final rating = evals.employeeRating;
                    final avg = rating?.formattedRating;
                    final total = rating?.totalEvaluations;

                    return AppCard(
                      title: 'Opiniones de clientes',
                      description: 'Feedback del cliente sobre el empleado.',
                      footer: Align(
                        alignment: Alignment.centerRight,
                        child: AppButton.outline(
                          text: 'Actualizar',
                          icon: HugeIcons.strokeRoundedRefresh,
                          onPressed: evals.isLoading
                              ? null
                              : () {
                                  evals.fetchEmployeeRating(widget.employeeId);
                                  evals.fetchEvaluations(widget.employeeId);
                                },
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _kv('Promedio', avg ?? '—'),
                          const SizedBox(height: 6),
                          _kv('Total', total?.toString() ?? '—'),
                          if (evals.error != null) ...[
                            const SizedBox(height: 8),
                            AppText.muted(evals.error!),
                          ],
                          if (rating != null &&
                              rating.recentEvaluations.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            const Divider(height: 16),
                            ...rating.recentEvaluations.take(5).map((e) {
                              final who = e.evaluator?.name ?? 'Evaluación';
                              final comment = (e.comment ?? '').trim();
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '$who • ${e.starsDisplay}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    if (comment.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: AppText.muted(
                                          comment,
                                          maxLines: 2,
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ],
                      ),
                    );
                  },
                ),

                const SizedBox(height: 12),

                p.Consumer<TimeTrackingProvider>(
                  builder: (context, tt, child) {
                    return AppCard(
                      title: 'Historial de trabajo',
                      description: 'Últimos registros de tiempo.',
                      footer: Align(
                        alignment: Alignment.centerRight,
                        child: AppButton.outline(
                          text: 'Actualizar',
                          icon: HugeIcons.strokeRoundedRefresh,
                          onPressed: tt.isLoading
                              ? null
                              : () => tt.fetchTimeLogs(widget.employeeId),
                        ),
                      ),
                      child: tt.isLoading
                          ? const LinearProgressIndicator(minHeight: 2)
                          : (tt.timeLogs.isEmpty
                                ? AppText.muted('Sin registros todavía.')
                                : Column(
                                    children: tt.timeLogs.take(8).map((log) {
                                      final title =
                                          log.task?.title ??
                                          'Tarea #${log.taskId}';
                                      final status = log.status;
                                      return Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 10,
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    title,
                                                    style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                  AppText.muted(
                                                    '${log.formattedDuration} • $status',
                                                    maxLines: 1,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    }).toList(),
                                  )),
                    );
                  },
                ),

                const SizedBox(height: 12),

                p.Consumer<TimeTrackingProvider>(
                  builder: (context, tt, child) {
                    final canEstimate =
                        priceNum != null && frequency == 'hourly';

                    if (!canEstimate) {
                      return AppCard(
                        title: 'Historial de pagos',
                        description: 'Se calcula como horas × tarifa.',
                        child: AppText.muted(
                          'Configura una tarifa por hora para ver el detalle.',
                        ),
                      );
                    }

                    if (tt.isLoading) {
                      return AppCard(
                        title: 'Historial de pagos',
                        description: 'Se calcula como horas × tarifa.',
                        child: const LinearProgressIndicator(minHeight: 2),
                      );
                    }

                    if (tt.timeLogs.isEmpty) {
                      return AppCard(
                        title: 'Historial de pagos',
                        description: 'Se calcula como horas × tarifa.',
                        child: AppText.muted('Sin registros todavía.'),
                      );
                    }

                    final hourly = priceNum.toDouble();
                    double totalHours = 0;
                    double totalAmount = 0;
                    for (final log in tt.timeLogs) {
                      final h = log.hoursWorked;
                      totalHours += h;
                      totalAmount += h * hourly;
                    }

                    String fmtMoney(double v) =>
                        '$currency ${v.toStringAsFixed(2)}';

                    return AppCard(
                      title: 'Historial de pagos',
                      description: 'Detalle estimado por registro de tiempo.',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _kv('Tarifa', '$currency ${hourly.toString()}/h'),
                          const SizedBox(height: 6),
                          _kv('Horas totales', totalHours.toStringAsFixed(2)),
                          const SizedBox(height: 6),
                          _kv('Total estimado', fmtMoney(totalAmount)),
                          const SizedBox(height: 10),
                          const Divider(height: 16),
                          ...tt.timeLogs.take(12).map((log) {
                            final title =
                                log.task?.title ?? 'Tarea #${log.taskId}';
                            final day = DateFormat.yMMMd().format(
                              log.startTime,
                            );
                            final hours = log.hoursWorked;
                            final amount = hours * hourly;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  AppText.muted(
                                    '$day • ${hours.toStringAsFixed(2)} h • ${fmtMoney(amount)}',
                                    maxLines: 1,
                                  ),
                                ],
                              ),
                            );
                          }),
                          if (tt.timeLogs.length > 12)
                            AppText.muted('Mostrando los 12 más recientes.'),
                        ],
                      ),
                    );
                  },
                ),

                const SizedBox(height: 12),

                p.Consumer<ActivityFeedProvider>(
                  builder: (context, feed, child) {
                    return AppCard(
                      title: 'Actividad',
                      description: 'Eventos recientes del empleado.',
                      footer: Align(
                        alignment: Alignment.centerRight,
                        child: AppButton.outline(
                          text: 'Actualizar',
                          icon: HugeIcons.strokeRoundedRefresh,
                          onPressed: feed.isLoading
                              ? null
                              : () => feed.fetchEmployeeActivities(
                                  widget.employeeId,
                                ),
                        ),
                      ),
                      child: feed.isLoading
                          ? const LinearProgressIndicator(minHeight: 2)
                          : (feed.activities.isEmpty
                                ? AppText.muted('Sin actividad todavía.')
                                : Column(
                                    children: feed.activities.take(8).map((a) {
                                      return Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 10,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              a.content,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            AppText.muted(
                                              a.activityType,
                                              maxLines: 1,
                                            ),
                                          ],
                                        ),
                                      );
                                    }).toList(),
                                  )),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _kv(String k, String v) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 120, child: AppText.muted(k)),
        Expanded(child: Text(v)),
      ],
    );
  }
}

// ─── Edit staff sheet ─────────────────────────────────────────────────────────

const _kRoles = [
  'Administrador',
  'Supervisor',
  'Vendedor',
  'Técnico',
  'Conductor',
  'Almacén',
  'Colaborador',
];

class _EditStaffSheet extends StatefulWidget {
  final int staffId;
  final String initialName;
  final String initialRole;
  final String? initialImageUrl;
  final String initialDescription;
  final String initialPhone;
  final WidgetRef ref;

  const _EditStaffSheet({
    required this.staffId,
    required this.initialName,
    required this.initialRole,
    required this.ref,
    this.initialImageUrl,
    this.initialDescription = '',
    this.initialPhone = '',
  });

  @override
  State<_EditStaffSheet> createState() => _EditStaffSheetState();
}

class _EditStaffSheetState extends State<_EditStaffSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _phoneCtrl;
  late String _selectedRole;
  Uint8List? _imageBytes;
  String? _imageFileName;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initialName);
    _descCtrl = TextEditingController(text: widget.initialDescription);
    _phoneCtrl = TextEditingController(text: widget.initialPhone);
    _selectedRole = _kRoles.contains(widget.initialRole) ? widget.initialRole : _kRoles.first;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 600,
      maxHeight: 600,
      imageQuality: 80,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    setState(() {
      _imageBytes = bytes;
      _imageFileName = picked.name;
    });
  }

  void _showPhotoOptions() {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Tomar foto'),
              onTap: () { Navigator.pop(context); _pickPhoto(ImageSource.camera); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Elegir de galería'),
              onTap: () { Navigator.pop(context); _pickPhoto(ImageSource.gallery); },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      final service = widget.ref.read(officeStaffServiceProvider);
      final res = await service.updateStaff(
        widget.staffId,
        name: _nameCtrl.text.trim(),
        role: _selectedRole,
        description: _descCtrl.text.trim(),
        phone: _phoneCtrl.text.trim(),
        imageBytes: _imageBytes,
        imageFileName: _imageFileName,
      );
      if (!mounted) return;
      if (res['success'] == true) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Staff actualizado.')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(res['error']?.toString() ?? 'Error al guardar')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasImage = _imageBytes != null;
    final networkImage = widget.initialImageUrl;

    return Padding(
      padding: EdgeInsets.only(
        left: 20, right: 20, top: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom + 32,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('Editar Staff', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(HugeIcons.strokeRoundedCancel01),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // ── Photo picker ──
              Center(
                child: GestureDetector(
                  onTap: _showPhotoOptions,
                  child: Stack(
                    children: [
                      CircleAvatar(
                        radius: 44,
                        backgroundImage: hasImage
                            ? MemoryImage(_imageBytes!) as ImageProvider
                            : (networkImage != null ? NetworkImage(networkImage) : null),
                        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                        child: (!hasImage && networkImage == null)
                            ? const Icon(HugeIcons.strokeRoundedUser, size: 32)
                            : null,
                      ),
                      Positioned(
                        bottom: 0, right: 0,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(HugeIcons.strokeRoundedCamera01, size: 14,
                              color: Theme.of(context).colorScheme.onPrimary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // ── Name ──
              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Nombre', border: OutlineInputBorder()),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'El nombre es requerido' : null,
              ),
              const SizedBox(height: 14),

              // ── Role ──
              DropdownButtonFormField<String>(
                value: _selectedRole,
                decoration: const InputDecoration(labelText: 'Rol', border: OutlineInputBorder()),
                items: _kRoles.map((r) => DropdownMenuItem(value: r, child: Text(r))).toList(),
                onChanged: (v) { if (v != null) setState(() => _selectedRole = v); },
              ),
              const SizedBox(height: 14),

              // ── Phone ──
              TextFormField(
                controller: _phoneCtrl,
                decoration: const InputDecoration(labelText: 'Teléfono', border: OutlineInputBorder()),
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 14),

              // ── Description ──
              TextFormField(
                controller: _descCtrl,
                decoration: const InputDecoration(labelText: 'Descripción', border: OutlineInputBorder()),
                maxLines: 3,
              ),
              const SizedBox(height: 24),

              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _loading ? null : _save,
                  child: _loading
                      ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Guardar'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Action chip button ───────────────────────────────────────────────────────

class _ActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ActionChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: isDark ? 0.12 : 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
