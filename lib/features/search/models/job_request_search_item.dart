import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';

class JobRequestSearchItem {
  final int id;
  final String title;
  final String description;
  final String status;
  final DateTime createdAt;
  final int? budgetMinCents;
  final int? budgetMaxCents;
  final JobClient? client;
  final JobOboBusiness? oboBusiness;
  final bool isDirect;
  final List<String> files;
  final int? clientId;

  JobRequestSearchItem({
    required this.id,
    required this.title,
    required this.description,
    required this.status,
    required this.createdAt,
    this.budgetMinCents,
    this.budgetMaxCents,
    this.client,
    this.oboBusiness,
    this.isDirect = false,
    this.files = const [],
    this.clientId,
  });

  /// Builds resolved file URLs for display.
  List<String> get resolvedFileUrls {
    if (files.isEmpty || clientId == null) return const <String>[];
    final storage = Supabase.instance.client.storage.from('client');
    return files.map((f) {
      final buffer = StringBuffer('$clientId/');
      if (oboBusiness != null) buffer.write('business/${oboBusiness!.id}/');
      buffer.write('requests/$id/$f');
      return storage.getPublicUrl(buffer.toString());
    }).toList();
  }

  /// Display name: prefer obo business name, fall back to client name.
  String get displayName {
    if (oboBusiness != null) return oboBusiness!.name;
    if (client != null && client!.name.isNotEmpty) return client!.name;
    return 'Anonymous';
  }

  /// Display image: prefer obo business image, fall back to client image.
  String? get displayImage => oboBusiness?.resolvedImage ?? client?.profileImage;

  /// Whether this request was made on behalf of a business.
  bool get isOnBehalfOfBusiness => oboBusiness != null;

  factory JobRequestSearchItem.fromJson(Map<String, dynamic> json) {
    int? intOrNull(dynamic v) {
      if (v == null) return null;
      if (v is int) return v;
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v);
      return null;
    }

    // obo_business_id can be null, an int, or an expanded object
    final oboRaw = json['obo_business_id'];
    JobOboBusiness? oboBusiness;
    if (oboRaw is Map<String, dynamic> && oboRaw.isNotEmpty) {
      oboBusiness = JobOboBusiness.fromJson(oboRaw);
    }

    return JobRequestSearchItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: (json['title'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      status: (json['status'] ?? 'pending').toString(),
      createdAt:
          DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.now(),
      budgetMinCents: intOrNull(json['budget_min_cents']),
      budgetMaxCents: intOrNull(json['budget_max_cents']),
      isDirect: json['is_direct'] == true,
      client: json['client'] is Map<String, dynamic>
          ? JobClient.fromJson(json['client'])
          : null,
      oboBusiness: oboBusiness,
      clientId: intOrNull(json['client_id']),
      files: _parseFiles(json['files']),
    );
  }

  static List<String> _parseFiles(dynamic raw) {
    if (raw == null) return const <String>[];
    if (raw is List) {
      return raw.map((e) => e.toString()).where((s) => s.trim().isNotEmpty).toList();
    }
    final s = raw.toString().trim();
    if (s.isEmpty) return const <String>[];
    try {
      final decoded = jsonDecode(s);
      if (decoded is List) {
        return decoded.map((e) => e.toString()).where((u) => u.trim().isNotEmpty).toList();
      }
    } catch (_) {}
    return const <String>[];
  }
}

class JobClient {
  final int id;
  final String name;
  final String? profileImage;

  JobClient({required this.id, required this.name, this.profileImage});

  factory JobClient.fromJson(Map<String, dynamic> json) {
    // API may send "name" directly or "first_name" + "last_name"
    String name;
    if (json['name'] != null && json['name'].toString().trim().isNotEmpty) {
      name = json['name'].toString().trim();
    } else {
      final first = (json['first_name'] ?? '').toString().trim();
      final last = (json['last_name'] ?? '').toString().trim();
      name = '$first $last'.trim();
    }

    return JobClient(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: name.isEmpty ? 'Anonymous' : name,
      profileImage: json['profile_image']?.toString(),
    );
  }
}

class JobOboBusiness {
  final int id;
  final String name;
  final String? profileImage;

  JobOboBusiness({required this.id, required this.name, this.profileImage});

  /// Resolved full URL for the profile image.
  String? get resolvedImage {
    if (profileImage == null || profileImage!.isEmpty) return null;
    if (profileImage!.startsWith('http')) return profileImage;
    return 'https://bzndcfewyihbytjpitil.supabase.co/storage/v1/object/public/business/$profileImage';
  }

  factory JobOboBusiness.fromJson(Map<String, dynamic> json) {
    return JobOboBusiness(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: (json['name'] ?? '').toString(),
      profileImage: json['profile_image']?.toString(),
    );
  }
}
