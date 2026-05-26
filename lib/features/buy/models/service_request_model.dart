import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';

class ServiceRequest {
  final int id;
  final String title;
  final String role; // Service type
  final double amount;
  final String imageUrl;
  final String status;
  final DateTime createdAt;

  final List<String> fileUrls;
  final int? clientId;
  final int? oboBusinessId;

  // Detailed fields
  final String clientName;
  final String clientIndustry;
  final double rating;
  final String message;
  final String serviceTitle;
  final String servicePriceRange;
  final List<TimelineItem> timeline;
  final List<Quote> proposals;

  ServiceRequest({
    required this.id,
    required this.title,
    required this.role,
    required this.amount,
    required this.imageUrl,
    required this.status,
    required this.createdAt,
    this.fileUrls = const [],
    this.clientId,
    this.oboBusinessId,
    required this.clientName,
    required this.clientIndustry,
    required this.rating,
    required this.message,
    required this.serviceTitle,
    required this.servicePriceRange,
    required this.timeline,
    required this.proposals,
  });

  /// Builds the full Supabase storage URL for a request file.
  /// Path: client/{clientId}/[business/{oboBusinessId}/]requests/{requestId}/{filename}
  String resolveFileUrl(String filename) {
    final buffer = StringBuffer('$clientId/');
    if (oboBusinessId != null) buffer.write('business/$oboBusinessId/');
    buffer.write('requests/$id/$filename');
    return Supabase.instance.client.storage
        .from('client')
        .getPublicUrl(buffer.toString());
  }

  static int? _parseOboBusinessId(dynamic raw) {
    if (raw == null) return null;
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is Map) return (raw['id'] as num?)?.toInt();
    return null;
  }

  static String _resolveCreatorName(Map<String, dynamic> json) {
    // If obo_business_id is an expanded object with a name, use it
    final obo = json['obo_business_id'];
    if (obo is Map && obo['name'] != null) {
      final name = obo['name'].toString().trim();
      if (name.isNotEmpty) return name;
    }
    // Also check a top-level obo_business object
    final oboBiz = json['obo_business'];
    if (oboBiz is Map && oboBiz['name'] != null) {
      final name = oboBiz['name'].toString().trim();
      if (name.isNotEmpty) return name;
    }
    return json['client_name'] ?? 'Client';
  }

  factory ServiceRequest.fromJson(Map<String, dynamic> json) {
    // Helper to safely parse double
    double safeDouble(dynamic val) {
      if (val is int) return val.toDouble();
      if (val is double) return val;
      if (val is String) return double.tryParse(val) ?? 0.0;
      return 0.0;
    }

    double? budgetMaxAmount() {
      final cents = json['budget_max_cents'];
      if (cents is int) return cents / 100.0;
      if (cents is double) return cents / 100.0;
      if (cents is String) {
        final parsed = double.tryParse(cents);
        if (parsed != null) return parsed / 100.0;
      }
      final legacy = json['budget_max'];
      if (legacy == null) return null;
      return safeDouble(legacy);
    }

    List<String> parseFileUrls(dynamic raw) {
      if (raw == null) return const [];
      if (raw is List) {
        return raw
            .map((e) => e.toString())
            .where((s) => s.trim().isNotEmpty)
            .toList();
      }
      final s = raw.toString().trim();
      if (s.isEmpty) return const [];
      try {
        final decoded = jsonDecode(s);
        if (decoded is List) {
          return decoded
              .map((e) => e.toString())
              .where((u) => u.trim().isNotEmpty)
              .toList();
        }
      } catch (_) {}
      return const [];
    }

    return ServiceRequest(
      id: json['id'] ?? 0,
      title: json['title'] ?? json['description'] ?? 'Service Request',
      role: json['services']?['name'] ?? json['service']?['name'] ?? 'Service',
      amount: safeDouble(json['amount'] ?? budgetMaxAmount()),
      imageUrl: _buildServiceImageUrl(json),
      status: json['status'] ?? 'pending',
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      fileUrls: parseFileUrls(json['files']),
      clientId: (json['client_id'] as num?)?.toInt(),
      oboBusinessId: _parseOboBusinessId(json['obo_business_id']),
      clientName: _resolveCreatorName(json),
      clientIndustry: json['client_industry'] ?? 'Industry',
      rating: safeDouble(json['rating'] ?? 5.0),
      message: json['description'] ?? json['message'] ?? '',
      serviceTitle: json['service_title'] ?? '',
      servicePriceRange: json['service_price_range'] ?? '',
      timeline:
          (json['timeline'] as List<dynamic>?)
              ?.map((e) => TimelineItem.fromJson(e))
              .toList() ??
          [],
      proposals: _parseProposals(json['leads']),
    );
  }

  static String _buildServiceImageUrl(Map<String, dynamic> json) {
    const fallback =
        'https://images.unsplash.com/photo-1581579438747-1dc8d17bbce4?ixlib=rb-4.0.3';
    final services = json['services'] as Map?;
    if (services == null) return fallback;
    final filename = services['profile_image'] as String?;
    if (filename == null || filename.isEmpty) return fallback;
    final businessId = services['business_id'];
    final serviceId = services['id'];
    if (businessId == null || serviceId == null) return fallback;
    return Supabase.instance.client.storage
        .from('business')
        .getPublicUrl('$businessId/services/$serviceId/$filename');
  }

  static List<Quote> _parseProposals(dynamic leadsJson) {
    if (leadsJson == null || leadsJson is! List) return [];
    List<Quote> quotes = [];
    for (var lead in leadsJson) {
      if (lead is! Map) continue;

      final dynamic quotesJson = lead['quotes'] ?? lead['quote'];
      if (quotesJson == null) continue;

      if (quotesJson is List) {
        for (final q in quotesJson) {
          if (q is Map<String, dynamic>) {
            quotes.add(Quote.fromJson(q, Map<String, dynamic>.from(lead)));
          } else if (q is Map) {
            quotes.add(
              Quote.fromJson(
                Map<String, dynamic>.from(q),
                Map<String, dynamic>.from(lead),
              ),
            );
          }
        }
      } else if (quotesJson is Map) {
        quotes.add(
          Quote.fromJson(
            Map<String, dynamic>.from(quotesJson),
            Map<String, dynamic>.from(lead),
          ),
        );
      }
    }
    return quotes;
  }
}

class Quote {
  final int id;
  final int leadId;
  final int? requestId;
  final int? businessId;
  final int? serviceId;
  final double amount;
  final String description;
  final String status;
  final String businessName;
  final String? businessImageUrl;
  final DateTime? expiring;

  Quote({
    required this.id,
    required this.leadId,
    this.requestId,
    this.businessId,
    this.serviceId,
    required this.amount,
    required this.description,
    required this.status,
    required this.businessName,
    this.businessImageUrl,
    this.expiring,
  });

  factory Quote.fromJson(Map<String, dynamic> json, Map<String, dynamic> lead) {
    final business = lead['business'] as Map? ?? {};

    double safeAmount(dynamic val) {
      if (val == null) return 0.0;
      if (val is int) return val / 100.0;
      if (val is double) return val / 100.0;
      if (val is String) return (double.tryParse(val) ?? 0.0) / 100.0;
      return 0.0;
    }

    // Build business profile image URL: business/{id}/{filename}
    String? buildBusinessImageUrl() {
      final filename = business['profile_image'] as String?;
      final bizId = business['id'];
      if (filename == null || filename.isEmpty || bizId == null) return null;
      return Supabase.instance.client.storage
          .from('business')
          .getPublicUrl('$bizId/$filename');
    }

    return Quote(
      id: json['id'] ?? 0,
      leadId: lead['id'] ?? json['lead_id'] ?? 0,
      requestId: (lead['request_id'] as int?) ?? (json['request_id'] as int?),
      businessId: (lead['business_id'] as int?) ?? (business['id'] as int?),
      serviceId: (lead['service_id'] as int?) ?? (json['service_id'] as int?),
      amount: safeAmount(json['amountCents'] ?? json['amount_cents']),
      description: json['description'] ?? '',
      status: json['status'] ?? 'pending',
      businessName: business['name'] as String? ?? 'Unknown Business',
      businessImageUrl: buildBusinessImageUrl(),
      expiring: DateTime.tryParse(json['expiring'] ?? ''),
    );
  }
}

class TimelineItem {
  final String title;
  final DateTime time;
  final bool isCompleted;

  TimelineItem({
    required this.title,
    required this.time,
    required this.isCompleted,
  });

  factory TimelineItem.fromJson(Map<String, dynamic> json) {
    return TimelineItem(
      title: json['title'] ?? '',
      time: DateTime.tryParse(json['time'] ?? '') ?? DateTime.now(),
      isCompleted: json['is_completed'] ?? false,
    );
  }
}
