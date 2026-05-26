class PeerFeedbackItem {
  final int rating;
  final String? comment;
  final String? createdAt;
  final String evaluatorName;
  final String? taskTitle;

  const PeerFeedbackItem({
    required this.rating,
    required this.evaluatorName,
    this.comment,
    this.createdAt,
    this.taskTitle,
  });

  factory PeerFeedbackItem.fromJson(Map<String, dynamic> json) {
    final evaluator = json['evaluator'] as Map<String, dynamic>?;
    final relatedTask = json['related_task'] as Map<String, dynamic>?;
    return PeerFeedbackItem(
      rating: (json['rating'] as num?)?.toInt() ?? 0,
      comment: (json['comment'] as String?),
      createdAt: json['created_at']?.toString(),
      evaluatorName: (evaluator?['name']?.toString().trim().isNotEmpty ?? false)
          ? evaluator!['name'].toString()
          : 'Compañero',
      taskTitle: relatedTask?['title']?.toString(),
    );
  }
}

class PeerFeedbackSummary {
  final double averageRating;
  final int totalFeedback;
  final Map<int, int> distribution;
  final List<PeerFeedbackItem> recent;

  const PeerFeedbackSummary({
    required this.averageRating,
    required this.totalFeedback,
    required this.distribution,
    required this.recent,
  });

  factory PeerFeedbackSummary.fromJson(Map<String, dynamic> json) {
    final distRaw = json['rating_distribution'] as Map<String, dynamic>?;
    final dist = <int, int>{};
    if (distRaw != null) {
      for (final entry in distRaw.entries) {
        final k = int.tryParse(entry.key);
        final v = (entry.value as num?)?.toInt();
        if (k != null && v != null) dist[k] = v;
      }
    }

    final recentRaw = (json['recent_feedback'] as List?) ?? const [];
    final recent = recentRaw
        .whereType<Map>()
        .map((e) => PeerFeedbackItem.fromJson(e.cast<String, dynamic>()))
        .toList();

    return PeerFeedbackSummary(
      averageRating: (json['average_rating'] as num?)?.toDouble() ?? 0,
      totalFeedback: (json['total_feedback'] as num?)?.toInt() ?? 0,
      distribution: dist,
      recent: recent,
    );
  }
}

class EmployeePerformanceSummary {
  final int employeeId;
  final int businessId;
  final double totalHours;
  final int totalMinutes;
  final int logCount;

  final int tasksTotal;
  final int tasksCompleted;
  final int tasksOverdue;
  final double estimatedHoursTotal;
  final double overtimeHoursTotal;
  final double overdueGapHours;

  final List<Map<String, dynamic>> topTasks;
  final PeerFeedbackSummary? peerFeedback;

  const EmployeePerformanceSummary({
    required this.employeeId,
    required this.businessId,
    required this.totalHours,
    required this.totalMinutes,
    required this.logCount,
    required this.tasksTotal,
    required this.tasksCompleted,
    required this.tasksOverdue,
    required this.estimatedHoursTotal,
    required this.overtimeHoursTotal,
    required this.overdueGapHours,
    required this.topTasks,
    required this.peerFeedback,
  });

  factory EmployeePerformanceSummary.fromJson(Map<String, dynamic> json) {
    final time = json['time'] as Map<String, dynamic>?;
    final tasks = json['tasks'] as Map<String, dynamic>?;

    final topTasksRaw = (tasks?['top_tasks'] as List?) ?? const [];
    final topTasks = topTasksRaw
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();

    final peer = json['peer_feedback'] as Map<String, dynamic>?;

    return EmployeePerformanceSummary(
      employeeId: (json['employee_id'] as num?)?.toInt() ?? 0,
      businessId: (json['business_id'] as num?)?.toInt() ?? 0,
      totalHours: (time?['total_hours'] as num?)?.toDouble() ?? 0,
      totalMinutes: (time?['total_minutes'] as num?)?.toInt() ?? 0,
      logCount: (time?['log_count'] as num?)?.toInt() ?? 0,
      tasksTotal: (tasks?['total_assigned'] as num?)?.toInt() ?? 0,
      tasksCompleted: (tasks?['completed'] as num?)?.toInt() ?? 0,
      tasksOverdue: (tasks?['overdue'] as num?)?.toInt() ?? 0,
      estimatedHoursTotal:
          (tasks?['estimated_hours_total'] as num?)?.toDouble() ?? 0,
      overtimeHoursTotal:
          (tasks?['overtime_hours_total'] as num?)?.toDouble() ?? 0,
      overdueGapHours: (tasks?['overdue_gap_hours'] as num?)?.toDouble() ?? 0,
      topTasks: topTasks,
      peerFeedback: peer == null ? null : PeerFeedbackSummary.fromJson(peer),
    );
  }
}
