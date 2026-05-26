class ProjectModel {
  final int id;
  final int businessId;
  final String name;
  final String? description;
  final String status;
  final String priority;
  final String? startDate;
  final String? endDate;
  final int? budgetCents;
  final String? fundingSource;
  final int? walletFundCents;
  final int? estimatedFundCents;
  final int? teamId;
  final int taskCount;
  final int completedTaskCount;

  ProjectModel({
    required this.id,
    required this.businessId,
    required this.name,
    this.description,
    this.status = 'active',
    this.priority = 'medium',
    this.startDate,
    this.endDate,
    this.budgetCents,
    this.fundingSource,
    this.walletFundCents,
    this.estimatedFundCents,
    this.teamId,
    this.taskCount = 0,
    this.completedTaskCount = 0,
  });

  factory ProjectModel.fromJson(Map<String, dynamic> j) => ProjectModel(
        id: j['id'] as int,
        businessId: j['business_id'] as int,
        name: j['name'] as String,
        description: j['description'] as String?,
        status: j['status'] as String? ?? 'active',
        priority: j['priority'] as String? ?? 'medium',
        startDate: j['start_date'] as String?,
        endDate: j['end_date'] as String?,
        budgetCents: (j['budget_cents'] as num?)?.toInt(),
        fundingSource: j['funding_source'] as String?,
        walletFundCents: (j['wallet_fund_cents'] as num?)?.toInt(),
        estimatedFundCents: (j['estimated_fund_cents'] as num?)?.toInt(),
        teamId: j['team_id'] as int?,
        taskCount: j['task_count'] as int? ?? 0,
        completedTaskCount: j['completed_task_count'] as int? ?? 0,
      );

  double get progressPct =>
      taskCount == 0 ? 0 : completedTaskCount / taskCount;

  String get budgetFormatted {
    if (budgetCents == null) return '';
    final dollars = budgetCents! / 100;
    return '\$${dollars.toStringAsFixed(0)}';
  }
}

class ProjectColumnModel {
  final int id;
  final int projectId;
  final String name;
  final String color;
  final int orderIndex;

  ProjectColumnModel({
    required this.id,
    required this.projectId,
    required this.name,
    this.color = '#6B7280',
    this.orderIndex = 0,
  });

  factory ProjectColumnModel.fromJson(Map<String, dynamic> j) =>
      ProjectColumnModel(
        id: j['id'] as int,
        projectId: j['project_id'] as int,
        name: j['name'] as String,
        color: j['color'] as String? ?? '#6B7280',
        orderIndex: j['order_index'] as int? ?? 0,
      );
}

class SubtaskModel {
  final int id;
  final int taskId;
  final String title;
  final bool completed;
  final int orderIndex;

  SubtaskModel({
    required this.id,
    required this.taskId,
    required this.title,
    this.completed = false,
    this.orderIndex = 0,
  });

  factory SubtaskModel.fromJson(Map<String, dynamic> j) => SubtaskModel(
        id: j['id'] as int,
        taskId: j['task_id'] as int,
        title: j['title'] as String,
        completed: j['completed'] as bool? ?? false,
        orderIndex: j['order_index'] as int? ?? 0,
      );
}

class TaskAttachmentModel {
  final int id;
  final int taskId;
  final String url;
  final String? filename;
  final String? createdAt;

  TaskAttachmentModel({
    required this.id,
    required this.taskId,
    required this.url,
    this.filename,
    this.createdAt,
  });

  factory TaskAttachmentModel.fromJson(Map<String, dynamic> j) =>
      TaskAttachmentModel(
        id: j['id'] as int,
        taskId: j['task_id'] as int,
        url: j['url'] as String,
        filename: j['filename'] as String?,
        createdAt: j['created_at'] as String?,
      );
}
