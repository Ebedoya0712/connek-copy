enum SuggestionType { coupon, notification, schedule, marketing }

class ProactiveSuggestion {
  final String id;
  final String title;
  final String description;
  final SuggestionType type;
  final Map<String, dynamic> data;
  final bool isApplied;
  final DateTime createdAt;

  ProactiveSuggestion({
    required this.id,
    required this.title,
    required this.description,
    required this.type,
    this.data = const {},
    this.isApplied = false,
    required this.createdAt,
  });

  factory ProactiveSuggestion.fromJson(Map<String, dynamic> json) {
    return ProactiveSuggestion(
      id: json['id']?.toString() ?? '',
      title: json['title'] ?? '',
      description: json['description'] ?? '',
      type: _parseType(json['type']),
      data: json['data'] ?? {},
      isApplied: json['is_applied'] ?? false,
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
    );
  }

  static SuggestionType _parseType(dynamic type) {
    final typeStr = type?.toString().toLowerCase() ?? '';
    if (typeStr.contains('coupon')) return SuggestionType.coupon;
    if (typeStr.contains('notif')) return SuggestionType.notification;
    if (typeStr.contains('sched')) return SuggestionType.schedule;
    return SuggestionType.marketing;
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'type': type.name,
      'data': data,
      'is_applied': isApplied,
      'created_at': createdAt.toIso8601String(),
    };
  }

  ProactiveSuggestion copyWith({
    String? id,
    String? title,
    String? description,
    SuggestionType? type,
    Map<String, dynamic>? data,
    bool? isApplied,
    DateTime? createdAt,
  }) {
    return ProactiveSuggestion(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      type: type ?? this.type,
      data: data ?? this.data,
      isApplied: isApplied ?? this.isApplied,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
