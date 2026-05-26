import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

enum JobStatus {
  notStarted,
  started,
  finished;

  String get label {
    switch (this) {
      case JobStatus.notStarted:
        return 'Not Started';
      case JobStatus.started:
        return 'Started';
      case JobStatus.finished:
        return 'Finished';
    }
  }

  Color get color {
    switch (this) {
      case JobStatus.notStarted:
        return CkColors.warning500;
      case JobStatus.started:
        return CkColors.info500;
      case JobStatus.finished:
        return CkColors.success500;
    }
  }

  Color get backgroundColor {
    switch (this) {
      case JobStatus.notStarted:
        return CkColors.warning50;
      case JobStatus.started:
        return CkColors.primary50;
      case JobStatus.finished:
        return CkColors.success100;
    }
  }

  Color get backgroundColorDark {
    switch (this) {
      case JobStatus.notStarted:
        return CkColors.warning500.withValues(alpha: 0.15);
      case JobStatus.started:
        return CkColors.info500.withValues(alpha: 0.15);
      case JobStatus.finished:
        return CkColors.success500.withValues(alpha: 0.15);
    }
  }

  /// Maps backend status strings to [JobStatus].
  static JobStatus fromBackend(String? value) {
    switch ((value ?? '').toLowerCase()) {
      case 'in_progress':
        return JobStatus.started;
      case 'completed':
        return JobStatus.finished;
      default:
        return JobStatus.notStarted;
    }
  }

  /// Maps [JobStatus] back to the backend status string.
  String get backendValue {
    switch (this) {
      case JobStatus.notStarted:
        return 'pending';
      case JobStatus.started:
        return 'in_progress';
      case JobStatus.finished:
        return 'completed';
    }
  }
}

class Job {
  final String id;
  final String name;
  final String description;
  final JobStatus status;
  final DateTime createdAt;
  final DateTime? dueDate;
  final String? assignedEmployeeName;
  final String? assignedEmployeeImageUrl;
  final String? location;
  final double? latitude;
  final double? longitude;
  final List<String> files;

  const Job({
    required this.id,
    required this.name,
    required this.description,
    required this.status,
    required this.createdAt,
    this.dueDate,
    this.assignedEmployeeName,
    this.assignedEmployeeImageUrl,
    this.location,
    this.latitude,
    this.longitude,
    this.files = const [],
  });

  factory Job.fromSupabaseJson(Map<String, dynamic> json) {
    // Assigned employee from first task_assignment
    String? assignedEmployeeName;
    String? assignedEmployeeImageUrl;
    final assignments = json['task_assignments'];
    if (assignments is List && assignments.isNotEmpty) {
      final emp = assignments.first['employees'];
      if (emp is Map) {
        assignedEmployeeName = emp['name'] as String?;
        assignedEmployeeImageUrl = emp['image'] as String?;
      }
    }

    // Files — stored as a JSON-encoded array of filenames
    List<String> files = [];
    final rawFiles = json['files'];
    if (rawFiles is List) {
      files = rawFiles.map((f) => f.toString()).toList();
    } else if (rawFiles is String && rawFiles.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawFiles);
        if (decoded is List) {
          files = decoded.map((f) => f.toString()).toList();
        }
      } catch (_) {}
    }

    return Job(
      id: (json['id'] as int).toString(),
      name: (json['title'] as String? ?? '').trim(),
      description: (json['description'] as String? ?? '').trim(),
      status: JobStatus.fromBackend(json['status'] as String?),
      createdAt: DateTime.parse(json['created_at'] as String),
      dueDate: json['due_date'] != null
          ? DateTime.tryParse(json['due_date'] as String)
          : null,
      assignedEmployeeName: assignedEmployeeName,
      assignedEmployeeImageUrl: assignedEmployeeImageUrl,
      location: json['address'] as String?,
      latitude: json['latitude'] != null
          ? (json['latitude'] as num).toDouble()
          : null,
      longitude: json['longitude'] != null
          ? (json['longitude'] as num).toDouble()
          : null,
      files: files,
    );
  }

  /// Maps the response from `GET /tasks/` (REST API) to a [Job].
  /// The API may return `id` as int or string and may omit nested joins,
  /// so this is more defensive than [fromSupabaseJson].
  factory Job.fromApiJson(Map<String, dynamic> json) {
    // id can be int or string depending on serializer
    final rawId = json['id'];
    final id = rawId is int ? rawId.toString() : rawId.toString();

    // Assigned employee — present when the backend includes assignments
    String? assignedEmployeeName;
    String? assignedEmployeeImageUrl;
    final assignments = json['task_assignments'];
    if (assignments is List && assignments.isNotEmpty) {
      final first = assignments.first;
      if (first is Map) {
        final emp = first['employees'];
        if (emp is Map) {
          assignedEmployeeName = emp['name']?.toString();
          assignedEmployeeImageUrl = emp['image']?.toString();
        }
        // Fallback: backend may embed employee_name directly
        assignedEmployeeName ??= first['employee_name']?.toString();
      }
    }

    // Files — list or JSON string
    List<String> files = [];
    final rawFiles = json['files'];
    if (rawFiles is List) {
      files = rawFiles.map((f) => f.toString()).toList();
    } else if (rawFiles is String && rawFiles.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawFiles);
        if (decoded is List) {
          files = decoded.map((f) => f.toString()).toList();
        }
      } catch (_) {}
    }

    final createdAtRaw = json['created_at'];
    final createdAt = createdAtRaw != null
        ? DateTime.tryParse(createdAtRaw.toString()) ?? DateTime.now()
        : DateTime.now();

    return Job(
      id: id,
      name: (json['title'] as String? ?? '').trim(),
      description: (json['description'] as String? ?? '').trim(),
      status: JobStatus.fromBackend(json['status'] as String?),
      createdAt: createdAt,
      dueDate: json['due_date'] != null
          ? DateTime.tryParse(json['due_date'].toString())
          : null,
      assignedEmployeeName: assignedEmployeeName,
      assignedEmployeeImageUrl: assignedEmployeeImageUrl,
      location: json['address'] as String?,
      latitude: json['latitude'] != null
          ? (json['latitude'] as num).toDouble()
          : null,
      longitude: json['longitude'] != null
          ? (json['longitude'] as num).toDouble()
          : null,
      files: files,
    );
  }

  static const _sentinel = Object();

  Job copyWith({
    String? id,
    String? name,
    String? description,
    JobStatus? status,
    DateTime? createdAt,
    DateTime? dueDate,
    Object? assignedEmployeeName = _sentinel,
    Object? assignedEmployeeImageUrl = _sentinel,
    String? location,
    double? latitude,
    double? longitude,
    List<String>? files,
  }) {
    return Job(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      dueDate: dueDate ?? this.dueDate,
      assignedEmployeeName: assignedEmployeeName == _sentinel
          ? this.assignedEmployeeName
          : assignedEmployeeName as String?,
      assignedEmployeeImageUrl: assignedEmployeeImageUrl == _sentinel
          ? this.assignedEmployeeImageUrl
          : assignedEmployeeImageUrl as String?,
      location: location ?? this.location,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      files: files ?? this.files,
    );
  }
}
