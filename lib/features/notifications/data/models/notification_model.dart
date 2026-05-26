enum NotificationType {
  info,
  success,
  warning,
  error,
  message,
  booking,
  payment,
  review,
  lead, // Keep for compatibility
  chat, // Keep for compatibility
  alert, // Keep for compatibility
  system, // Keep for compatibility
}

enum NotificationPriority { high, medium, low }

/// Workflow state shared across the team (every device with the same
/// client_id sees the same status). Transitions are intentionally free.
enum NotificationStatus {
  pending,
  verified,
  reviewed,
  attended,
  deleted;

  static NotificationStatus fromString(String? raw) {
    switch ((raw ?? '').toLowerCase()) {
      case 'verified':
        return NotificationStatus.verified;
      case 'reviewed':
        return NotificationStatus.reviewed;
      case 'attended':
        return NotificationStatus.attended;
      case 'deleted':
        return NotificationStatus.deleted;
      case 'pending':
      default:
        return NotificationStatus.pending;
    }
  }

  String get wireValue => name;
}

class NotificationModel {
  final String id;
  final String title;
  final String body;
  final NotificationType type;
  /// Raw category string from backend (may include values outside the enum
  /// like "staff_invite", "scheduled_call"). Use this for deep-linking.
  final String? rawCategory;
  /// Resource IDs for deep-linking: {booking_id, invoice_id, lead_id,
  /// conversation_id, review_id, staff_id, call_id, …}
  final Map<String, dynamic>? metadata;
  /// obo_business_id — tells the frontend whether to open business-mode
  /// screens or client-mode screens.
  final int? oboBusinessId;
  final bool businessBool;
  final NotificationPriority priority;
  final DateTime createdAt;
  final bool isRead;
  final NotificationStatus status;
  final String? actionUrl;
  final Map<String, dynamic>? data;
  final String? userId;

  const NotificationModel({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    this.rawCategory,
    this.metadata,
    this.oboBusinessId,
    this.businessBool = false,
    this.priority = NotificationPriority.medium,
    required this.createdAt,
    this.isRead = false,
    this.status = NotificationStatus.pending,
    this.actionUrl,
    this.data,
    this.userId,
  });

  NotificationModel copyWith({
    String? id,
    String? title,
    String? body,
    NotificationType? type,
    String? rawCategory,
    Map<String, dynamic>? metadata,
    int? oboBusinessId,
    bool? businessBool,
    NotificationPriority? priority,
    DateTime? createdAt,
    bool? isRead,
    NotificationStatus? status,
    String? actionUrl,
    Map<String, dynamic>? data,
    String? userId,
  }) {
    return NotificationModel(
      id: id ?? this.id,
      title: title ?? this.title,
      body: body ?? this.body,
      type: type ?? this.type,
      rawCategory: rawCategory ?? this.rawCategory,
      metadata: metadata ?? this.metadata,
      oboBusinessId: oboBusinessId ?? this.oboBusinessId,
      businessBool: businessBool ?? this.businessBool,
      priority: priority ?? this.priority,
      createdAt: createdAt ?? this.createdAt,
      isRead: isRead ?? this.isRead,
      status: status ?? this.status,
      actionUrl: actionUrl ?? this.actionUrl,
      data: data ?? this.data,
      userId: userId ?? this.userId,
    );
  }

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    // Backend uses `category` (string); fall back to `type` for legacy rows
    final rawCat = (json['category'] ?? json['type'])?.toString();
    // Supabase returns JSONB as a Map directly
    final meta = json['metadata'];
    final parsedMeta = meta is Map
        ? Map<String, dynamic>.from(meta)
        : null;

    return NotificationModel(
      id: json['id'].toString(),
      title: (json['title'] ?? 'Notification').toString(),
      body: (json['body'] ?? json['message'] ?? '').toString(),
      type: _parseNotificationType(rawCat ?? 'info'),
      rawCategory: rawCat,
      metadata: parsedMeta,
      oboBusinessId: (json['obo_business_id'] as num?)?.toInt(),
      businessBool: (json['business_bool'] as bool?) ?? false,
      priority: _parsePriority((json['priority'])?.toString()),
      createdAt:
          DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now(),
      isRead: json['is_read'] ?? false,
      status: NotificationStatus.fromString(json['status']?.toString()),
      actionUrl: json['action_url']?.toString(),
      data: json['data'] as Map<String, dynamic>?,
      userId: json['user_id']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'body': body,
      'type': type.name,
      'priority': priority.name,
      'created_at': createdAt.toIso8601String(),
      'is_read': isRead,
      'status': status.wireValue,
      'action_url': actionUrl,
      'data': data,
      'user_id': userId,
    };
  }

  static NotificationType _parseNotificationType(String type) {
    switch (type.toLowerCase()) {
      case 'success':
        return NotificationType.success;
      case 'warning':
        return NotificationType.warning;
      case 'error':
        return NotificationType.error;
      case 'message':
        return NotificationType.message;
      case 'booking':
        return NotificationType.booking;
      case 'payment':
        return NotificationType.payment;
      case 'review':
        return NotificationType.review;
      case 'lead':
        return NotificationType.lead;
      case 'chat':
        return NotificationType.chat;
      case 'alert':
        return NotificationType.alert;
      case 'system':
        return NotificationType.system;
      default:
        return NotificationType.info;
    }
  }

  static NotificationPriority _parsePriority(String? priority) {
    if (priority == null) return NotificationPriority.medium;
    switch (priority.toLowerCase()) {
      case 'high':
        return NotificationPriority.high;
      case 'low':
        return NotificationPriority.low;
      default:
        return NotificationPriority.medium;
    }
  }

  @override
  String toString() {
    return 'NotificationModel(id: $id, title: $title, type: $type, isRead: $isRead)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is NotificationModel && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}
