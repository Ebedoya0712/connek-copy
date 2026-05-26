import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:http/http.dart' as http;
import '../../../../core/models/accounts_model.dart';
import '../../../../features/auth/providers/accounts_provider.dart';
import '../../../settings/providers/profile_provider.dart';
import '../../../leads/services/leads_service.dart';
import '../../../leads/models/lead_model.dart';
import '../../../../core/network/api_client.dart';
import '../../../../features/auth/providers/auth_provider.dart';
import '../../../../core/network/websocket_client.dart';
import '../../services/accounting_service.dart';

// UI navigation state for the Business section (used by AppLayout header + page).
final businessTabIndexProvider = StateProvider<int>((ref) => 0);

// --- Models ---

class BusinessDashboardData {
  final int totalRequests;
  final double monthEarnings;
  final List<double> activityChart;
  final List<Lead> recentLeads;
  final List<Map<String, dynamic>> employees;
  final List<Map<String, dynamic>> services;
  final List<Map<String, dynamic>> clients;
  final List<Map<String, dynamic>> quotes;
  final List<Map<String, dynamic>>? invoices;
  final List<Map<String, dynamic>>? materialInvoices; // Added materialInvoices
  final List<Map<String, dynamic>> reviews;
  final List<Map<String, dynamic>> events; // Added events
  final Map<String, dynamic>? businessProfile;

  BusinessDashboardData({
    required this.totalRequests,
    required this.monthEarnings,
    required this.activityChart,
    required this.recentLeads,
    required this.employees,
    required this.services,
    required this.clients,
    required this.quotes,
    this.invoices = const [],
    this.materialInvoices = const [], // Added
    required this.reviews,
    required this.events, // Added
    this.businessProfile,
  });

  factory BusinessDashboardData.empty() {
    return BusinessDashboardData(
      totalRequests: 0,
      monthEarnings: 0.0,
      activityChart: [0, 0, 0, 0, 0, 0, 0],
      recentLeads: [],
      employees: [],
      services: [],
      clients: [],
      quotes: [],
      invoices: [],
      materialInvoices: [], // Added
      reviews: [],
      events: [], // Added
      businessProfile: null,
    );
  }
}

// --- Repository ---

class BusinessRepository {
  final SupabaseClient _supabase;
  final ApiClient _apiService;
  final AccountingService _accountingService;
  final MaxVSocketsClient _socketsClient;

  BusinessRepository(
    this._supabase,
    this._apiService,
    this._accountingService,
    this._socketsClient,
  );

  // Helper to resolve URL
  String? _resolveUrl(String? path, String bucket) {
    if (path == null || path.isEmpty) return null;
    if (path.startsWith('http')) return path;
    return _supabase.storage.from(bucket).getPublicUrl(path);
  }

  // --- Likes ---
  Future<Map<String, dynamic>> getBusinessLikeStatus(
    int businessId,
    String? userId,
  ) async {
    try {
      // 1. Get Count
      final countRes = await _supabase
          .from('business_likes')
          .count()
          .eq('business_id', businessId);

      final count = countRes;

      // 2. Check if liked by user
      bool isLiked = false;
      if (userId != null) {
        // We need client_id corresponding to user_id usually,
        // or business_likes might use user_id directly?
        // Let's assume business_likes uses client_id like review_likes.
        // We need to fetch client_id from user_id first IF table relies on client_id.
        // Or we can try to join.
        // Simpler: Fetch client first (usually cached in ProfileRepository/Provider).
        // But here in Repo we might just use user_id if table supports it.
        // Only Reviews used client_id.
        // Let's assume business_likes uses 'user_id' for simplicity or 'client_id'.
        // I will try to fetch client_id if needed.

        final clientRes = await _supabase
            .from('clients')
            .select('id')
            .eq('user_id', userId)
            .maybeSingle();
        if (clientRes != null) {
          final clientId = clientRes['id'];
          final like = await _supabase
              .from('business_likes')
              .select()
              .eq('business_id', businessId)
              .eq('client_id', clientId)
              .maybeSingle();
          isLiked = like != null;
        }
      }

      return {'count': count, 'isLiked': isLiked};
    } catch (e) {
      // Logic for fallback/error
      return {'count': 0, 'isLiked': false};
    }
  }

  Future<bool> toggleBusinessLike(int businessId, String userId) async {
    try {
      // Get client_id
      final clientRes = await _supabase
          .from('clients')
          .select('id')
          .eq('user_id', userId)
          .single();
      final clientId = clientRes['id'];

      // API Call
      final body = {
        'client_id': clientId,
        'target_type': 'business',
        'target_id': businessId,
      };

      final response = await _apiService.post('/likes/toggle', body: body);

      if (response != null && response is Map && response['success'] == true) {
        final data = response['data'];
        if (data != null && data['liked'] is bool) {
          return data['liked'];
        }
      }
      return false; // Fallback or assume false
    } catch (e) {
      debugPrint('Error toggling like: $e');
      // Fallback to direct DB if API fails?
      // For now, let's stick to API as we just implemented it.
      // But if we want robustness, we could keep the old logic as fallback.
      // Given I am "fixing" it to use API, I will rely on API.
      return false;
    }
  }

  // --- Events ---
  Future<List<Map<String, dynamic>>> getEvents(int businessId) async {
    try {
      final response = await _apiService.get('/events/business/$businessId');
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is List) {
          final events = data
              .whereType<Map>()
              .map((m) => Map<String, dynamic>.from(m))
              .toList();
          if (events.isNotEmpty) return events;
        }
      }

      // Direct DB
      final data = await _supabase
          .from('events')
          .select()
          .eq('business_id', businessId)
          .order('start_date', ascending: true);

      final events = List<Map<String, dynamic>>.from(data);
      if (events.isNotEmpty) return events;

      return [];
    } catch (e) {
      debugPrint('⚠️ Error fetching events (might not exist): $e');
      return [];
    }
  }

  Future<Map<String, dynamic>?> getBusinessById(int businessId) async {
    try {
      final response = await _apiService.get('/business/full/$businessId');
      if (response != null &&
          response['success'] == true &&
          response['data'] != null) {
        return Map<String, dynamic>.from(response['data']);
      }
      return null;
    } catch (e) {
      debugPrint('Error fetching business by ID: $e');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> getStaff(int businessId) async {
    try {
      final response = await _apiService.get(
        '/staff/',
        queryParameters: {'business_id': businessId},
      );
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        }
      }
    } catch (e) {
      debugPrint('❌ API fetch failed for staff: $e');
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> getTeams(int businessId) async {
    try {
      final response = await _apiService.get('/teams?business_id=$businessId');
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is List && data.isNotEmpty) {
          return List<Map<String, dynamic>>.from(data);
        }
      }
    } catch (e) {
      debugPrint('⚠️ API fetch failed for teams: $e — trying Direct DB...');
    }

    // Supabase fallback
    try {
      final db = Supabase.instance.client;
      final rows = await db
          .from('teams')
          .select('*')
          .eq('business_id', businessId);
      return List<Map<String, dynamic>>.from(rows as List);
    } catch (e) {
      debugPrint('Error fetching teams from Supabase: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>?> createEmployee(
    Map<String, dynamic> payload,
  ) async {
    try {
      final response = await _apiService.post(
        '/employees/create',
        body: payload,
      );
      if (response != null && response['success'] == true) {
        return response['data'];
      }
      return null;
    } catch (e) {
      debugPrint('Error creating employee: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> createEmployeeWithUser(
    Map<String, dynamic> payload,
  ) async {
    try {
      final response = await _apiService.post(
        '/employees/create-with-user',
        body: payload,
      );
      if (response != null && response['success'] == true) {
        return response['data'];
      }
      return null;
    } catch (e) {
      debugPrint('Error creating employee with user: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> updateEmployee(
    int id,
    Map<String, dynamic> payload,
  ) async {
    try {
      final response = await _apiService.put('/employees/$id', body: payload);
      if (response != null && response['success'] == true) {
        return response['data'];
      }
      return null;
    } catch (e) {
      debugPrint('Error updating employee: $e');
      return null;
    }
  }

  Future<bool> deleteEmployee(int id) async {
    try {
      final response = await _apiService.delete('/employees/$id');
      if (response != null && response['success'] == true) {
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('Error deleting employee: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> getServices(int businessId) async {
    // Supabase direct first (always fast)
    try {
      final data = await _supabase
          .from('services')
          .select()
          .eq('business_id', businessId);
      debugPrint('✅ Resolved services for $businessId via Direct DB');
      return List<Map<String, dynamic>>.from(data);
    } catch (dbError) {
      debugPrint('⚠️ DB fetch failed for services: $dbError — trying API...');
    }
    // API fallback. The services router is mounted at /business/services and
    // exposes GET ""?business_id=X — there's no /services/business/:id route.
    try {
      final response = await _apiService.get('/business/services?business_id=$businessId');
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        }
      }
    } catch (e) {
      debugPrint('❌ API also failed for services ($businessId): $e');
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> getClients(int businessId) async {
    int? toInt(dynamic v) {
      if (v == null) return null;
      if (v is int) return v;
      return int.tryParse(v.toString());
    }

    // Flattens a business_client item: if it has a nested 'client' map, merge
    // those fields into the top level so the widget can access first_name, etc.
    Map<String, dynamic> flatten(dynamic item) {
      final map = Map<String, dynamic>.from(item as Map);
      final nested = map['client'];
      if (nested is Map) {
        final result = <String, dynamic>{};
        result.addAll(Map<String, dynamic>.from(nested));
        map.forEach((k, v) {
          if (k != 'client') result[k] = v;
        });
        return result;
      }
      return map;
    }

    // Supabase direct first (always fast)
    try {
      final merged = <int, Map<String, dynamic>>{};

      // 1. Manually added business_clients — newest first.
      final bcLinks = await _supabase
          .from('business_clients')
          .select(
            'id, client_id, client(id, first_name, last_name, email, phone, photo_id)',
          )
          .eq('business_id', businessId)
          .order('id', ascending: false);
      for (final row in (bcLinks as List)) {
        final nested = row['client'];
        final cid = nested != null
            ? toInt(nested['id'])
            : toInt(row['client_id']);
        if (cid == null) continue;
        final flat = nested != null
            ? {
                ...Map<String, dynamic>.from(nested as Map),
                'business_client_id': row['id'],
              }
            : Map<String, dynamic>.from(row as Map);
        merged[cid] = flat;
      }

      // 2. Clients from leads → requests → client
      final leadsRows = await _supabase
          .from('leads')
          .select(
            'id, requests(id, client(id, first_name, last_name, email, phone, photo_id))',
          )
          .eq('business_id', businessId);
      for (final lead in (leadsRows as List)) {
        final req = lead['requests'];
        if (req == null) continue;
        final client = req['client'];
        if (client == null) continue;
        final cid = toInt(client['id']);
        if (cid == null || merged.containsKey(cid)) continue;
        merged[cid] = Map<String, dynamic>.from(client as Map);
      }

      debugPrint(
        '✅ Resolved ${merged.length} clients for $businessId (bc + leads).',
      );
      return merged.values.toList();
    } catch (dbError) {
      debugPrint('⚠️ DB fetch failed for clients: $dbError — trying API...');
    }

    // API fallback
    try {
      final response = await _apiService.get('/business/$businessId/clients');
      List<dynamic>? rawList;
      if (response is List) {
        rawList = response;
      } else if (response is Map) {
        if (response['success'] == true) {
          final data = response['data'];
          if (data is List) rawList = data;
        }
        rawList ??= (response['data'] ?? response['clients']) is List
            ? response['data'] ?? response['clients']
            : null;
      }
      if (rawList != null) return rawList.map(flatten).toList();
    } catch (e) {
      debugPrint('❌ API also failed for clients ($businessId): $e');
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> getReviews(int businessId) async {
    try {
      final response = await _apiService.get('/business/reviews/$businessId');
      if (response is List) {
        return List<Map<String, dynamic>>.from(response);
      }
      if (response is Map) {
        final data = response['data'] ?? response['reviews'];
        if (data is List) return List<Map<String, dynamic>>.from(data);
      }
      return [];
    } catch (e) {
      debugPrint('❌ Failed to fetch reviews for business $businessId: $e');
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getServiceReviews(int serviceId) async {
    try {
      final response = await _apiService.get(
        '/social/reviews/service/$serviceId',
      );
      if (response is List) return List<Map<String, dynamic>>.from(response);
      if (response is Map) {
        final data = response['data'] ?? response['reviews'];
        if (data is List) return List<Map<String, dynamic>>.from(data);
      }
      return [];
    } catch (e) {
      debugPrint('Error fetching service reviews: $e');
      // Fallback to Direct DB
      try {
        final data = await _supabase
            .from('service_reviews')
            .select('*, client(*)')
            .eq('service_id', serviceId)
            .order('created_at', ascending: false);
        return (data as List).map((i) => Map<String, dynamic>.from(i)).toList();
      } catch (_) {
        return [];
      }
    }
  }

  Future<List<Map<String, dynamic>>> getEventReviews(int eventId) async {
    try {
      final response = await _apiService.get('/social/reviews/event/$eventId');
      if (response is List) return List<Map<String, dynamic>>.from(response);
      if (response is Map) {
        final data = response['data'] ?? response['reviews'];
        if (data is List) return List<Map<String, dynamic>>.from(data);
      }
      return [];
    } catch (e) {
      debugPrint('Error fetching event reviews: $e');
      try {
        final data = await _supabase
            .from('event_reviews')
            .select('*, client(*)')
            .eq('event_id', eventId)
            .order('created_at', ascending: false);
        return (data as List).map((i) => Map<String, dynamic>.from(i)).toList();
      } catch (_) {
        return [];
      }
    }
  }

  Future<Map<String, dynamic>?> createBusinessReview({
    required int clientId,
    required int businessId,
    int? employeeId,
    required int rating,
    required String content,
  }) async {
    try {
      // 1. Try API
      final response = await _apiService.post(
        '/social/reviews/create',
        body: {
          'client_id': clientId,
          'business_id': businessId,
          if (employeeId != null) 'employee_id': employeeId,
          'rating': rating,
          'content': content,
        },
      );
      if (response != null && response is Map) {
        final payload = response['data'] ?? response;
        if (payload is Map && payload.containsKey('id')) {
          return Map<String, dynamic>.from(payload);
        }
      }
      // Fall through to DB if API didn't return a usable object
    } catch (_) {}
    try {
      // Fallback to Supabase Direct (DB column is review_business_id)
      final res = await _supabase
          .from('reviews')
          .insert({
            'client_id': clientId,
            'review_business_id': businessId,
            if (employeeId != null) 'employee_id': employeeId,
            'rating': rating,
            'content': content,
          })
          .select('*, client(*)')
          .maybeSingle();
      if (res != null) return Map<String, dynamic>.from(res);
    } catch (dbError) {
      debugPrint(
        '⚠️ Direct DB create business review failed with review_business_id: $dbError',
      );
      try {
        final res = await _supabase
            .from('reviews')
            .insert({
              'client_id': clientId,
              'business_id': businessId,
              if (employeeId != null) 'employee_id': employeeId,
              'rating': rating,
              'content': content,
            })
            .select('*, client(*)')
            .maybeSingle();
        if (res != null) return Map<String, dynamic>.from(res);
      } catch (dbError2) {
        debugPrint(
          '❌ Direct DB create business review failed with business_id: $dbError2',
        );
      }
    }
    return null;
  }

  Future<Map<String, dynamic>?> createServiceReview({
    required int clientId,
    required int serviceId,
    required int rating,
    required String content,
  }) async {
    try {
      final response = await _apiService.post(
        '/social/reviews/service/create',
        body: {
          'client_id': clientId,
          'service_id': serviceId,
          'rating': rating,
          'content': content,
        },
      );
      if (response != null && response is Map) {
        final payload = response['data'] ?? response;
        if (payload is Map && payload.containsKey('id')) {
          return Map<String, dynamic>.from(payload);
        }
      }
    } catch (_) {}
    try {
      final res = await _supabase
          .from('service_reviews')
          .insert({
            'client_id': clientId,
            'service_id': serviceId,
            'rating': rating,
            'content': content,
          })
          .select('*, client(*)')
          .maybeSingle();
      if (res != null) return Map<String, dynamic>.from(res);
    } catch (dbError) {
      debugPrint('❌ Direct DB create service review failed: $dbError');
    }
    return null;
  }

  Future<Map<String, dynamic>?> createEventReview({
    required int clientId,
    required int eventId,
    required int rating,
    required String content,
  }) async {
    try {
      final response = await _apiService.post(
        '/social/reviews/event/create',
        body: {
          'client_id': clientId,
          'event_id': eventId,
          'rating': rating,
          'content': content,
        },
      );
      if (response != null && response is Map) {
        final payload = response['data'] ?? response;
        if (payload is Map && payload.containsKey('id')) {
          return Map<String, dynamic>.from(payload);
        }
      }
    } catch (_) {}
    try {
      final res = await _supabase
          .from('event_reviews')
          .insert({
            'client_id': clientId,
            'event_id': eventId,
            'rating': rating,
            'content': content,
          })
          .select('*, client(*)')
          .maybeSingle();
      if (res != null) return Map<String, dynamic>.from(res);
    } catch (dbError) {
      debugPrint('❌ Direct DB create event review failed: $dbError');
    }
    return null;
  }

  Future<bool> updateLeadStatus(int leadId, String status) async {
    try {
      final response = await _apiService.put(
        '/leads/$leadId',
        body: {'status': status},
      );
      if (response != null && response['success'] == true) return true;
      throw Exception(response?['error'] ?? 'API Error');
    } catch (e) {
      debugPrint('⚠️ API update lead status failed. Trying Direct DB... $e');
      try {
        await _supabase
            .from('leads')
            .update({'status': status})
            .eq('id', leadId);
        return true;
      } catch (dbError) {
        debugPrint('❌ Direct DB update lead status failed: $dbError');
        return false;
      }
    }
  }

  Future<bool> updateLeadField(int leadId, Map<String, dynamic> fields) async {
    try {
      final response = await _apiService.put('/leads/$leadId', body: fields);
      if (response != null && response['success'] == true) return true;
      throw Exception(response?['error'] ?? 'API Error');
    } catch (e) {
      debugPrint('⚠️ API update lead fields failed. Trying Direct DB... $e');
      try {
        await _supabase.from('leads').update(fields).eq('id', leadId);
        return true;
      } catch (dbError) {
        debugPrint('❌ Direct DB update lead fields failed: $dbError');
        return false;
      }
    }
  }

  Future<Map<String, dynamic>?> createLead(Map<String, dynamic> data) async {
    // 1) Try API first.
    try {
      final response = await _apiService.post(
        '/leads/create-direct',
        body: data,
      );
      if (response != null && response['success'] == true) {
        final payload = response['data'];
        if (payload is Map) return Map<String, dynamic>.from(payload);
      }
    } catch (e) {
      debugPrint('⚠️ API create lead failed, falling back to direct DB: $e');
    }

    // 2) Fallback: create request + lead directly in Supabase.
    try {
      final businessId = data['business_id'];
      if (businessId == null) {
        debugPrint('❌ createLead fallback: missing business_id');
        return null;
      }

      // Create or find a "guest" client row for this lead. Many backends require
      // an existing client_id to attach to a request. We try to find one by email
      // or phone, otherwise insert a minimal client.
      int? clientId;
      final email = (data['email'] as String?)?.trim();
      final phone = (data['phone'] as String?)?.trim();

      try {
        if (email != null && email.isNotEmpty) {
          final found = await _supabase
              .from('client')
              .select('id')
              .eq('email', email)
              .maybeSingle();
          if (found != null) clientId = (found['id'] as num).toInt();
        }
        if (clientId == null && phone != null && phone.isNotEmpty) {
          final found = await _supabase
              .from('client')
              .select('id')
              .eq('phone', phone)
              .maybeSingle();
          if (found != null) clientId = (found['id'] as num).toInt();
        }
      } catch (_) {}

      // Create minimal client row if needed.
      if (clientId == null) {
        try {
          final created = await _supabase.from('client').insert({
            'first_name': data['first_name'] ?? 'Lead',
            if (data['last_name'] != null) 'last_name': data['last_name'],
            if (email != null && email.isNotEmpty) 'email': email,
            if (phone != null && phone.isNotEmpty) 'phone': phone,
            'is_guest': true,
          }).select('id').single();
          clientId = (created['id'] as num).toInt();
        } catch (e) {
          debugPrint('❌ createLead fallback: could not create client: $e');
          return null;
        }
      }

      // Create the request row.
      final reqRow = await _supabase.from('requests').insert({
        'client_id': clientId,
        'is_direct': true,
        'obo_business_id': businessId,
        if (data['service_id'] != null) 'service_id': data['service_id'],
        'description': data['description'] ?? 'Lead manual',
        'status': 'pending',
      }).select('id').single();
      final requestId = (reqRow['id'] as num).toInt();

      // Create the lead row.
      final leadRow = await _supabase.from('leads').insert({
        'business_id': businessId,
        'request_id': requestId,
        'status': 'pending',
      }).select().single();

      return Map<String, dynamic>.from(leadRow);
    } catch (e) {
      debugPrint('❌ createLead direct DB also failed: $e');
      return null;
    }
  }

  /// One-shot invoice from a lead: creates a quote, marks lead as sold.
  Future<Map<String, dynamic>?> quickInvoiceLead({
    required int leadId,
    required double amount,
    String? description,
    String? dueDate,
    String currency = 'CAD',
  }) async {
    try {
      final response = await _apiService.post(
        '/leads/$leadId/invoice',
        body: {
          'amount': amount,
          if (description != null && description.isNotEmpty) 'description': description,
          if (dueDate != null) 'due_date': dueDate,
          'currency': currency,
        },
      );
      if (response != null && response['success'] == true) {
        final payload = response['data'];
        if (payload is Map) return Map<String, dynamic>.from(payload);
      }
      return null;
    } catch (e) {
      debugPrint('❌ API quick invoice lead failed: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> getLeadById(int leadId) async {
    try {
      final response = await _apiService.get('/leads/$leadId');
      if (response != null && response['success'] == true) {
        final payload = response['data'];
        if (payload is Map) return Map<String, dynamic>.from(payload);
      }
      return null;
    } catch (e) {
      debugPrint('⚠️ API get lead failed. Trying Direct DB... $e');
      try {
        final res = await _supabase
            .from('leads')
            .select('*, requests(*, client(*))')
            .eq('id', leadId)
            .maybeSingle();
        return res == null ? null : Map<String, dynamic>.from(res);
      } catch (dbError) {
        debugPrint('❌ Direct DB get lead failed: $dbError');
        return null;
      }
    }
  }

  /// Returns null on success, or the error message on failure.
  Future<String?> deleteLead(int leadId) async {
    try {
      final response = await _apiService.delete('/leads/$leadId');
      if (response != null && response['success'] == true) return null;
      return response?['error']?.toString() ?? 'Unknown error';
    } catch (e) {
      debugPrint('⚠️ API delete lead failed: $e');
      return e.toString();
    }
  }

  Future<bool> completeLead(int leadId) async {
    try {
      final response = await _apiService.put('/leads/$leadId/complete');
      return response != null && response['success'] == true;
    } catch (e) {
      debugPrint(
        '⚠️ API complete lead failed. Falling back to status update... $e',
      );
      return updateLeadField(leadId, {'status': 'completed'});
    }
  }

  // --- Quotes ---

  Future<List<Map<String, dynamic>>> getQuotes(int businessId) async {
    // Supabase direct first (always fast)
    try {
      // Fetch leads for this business first to avoid relation join errors
      final leadsData = await _supabase
          .from('leads')
          .select('id')
          .eq('business_id', businessId);
      final leadIds = (leadsData as List).map((e) => e['id']).toList();
      if (leadIds.isEmpty) return [];

      final data = await _supabase
          .from('quote')
          .select('*')
          .filter('lead_id', 'in', leadIds);

      return (data as List).map((item) {
        final row = Map<String, dynamic>.from(item);
        if (row.containsKey('amount_cents') &&
            !row.containsKey('amountCents')) {
          row['amountCents'] = row['amount_cents'];
        }
        return row;
      }).toList();
    } catch (dbError) {
      debugPrint('⚠️ DB fetch failed for quotes: $dbError — trying API...');
    }
    // API fallback
    try {
      final response = await _apiService.get('/quotes/business/$businessId');
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is List) return List<Map<String, dynamic>>.from(data);
      }
    } catch (e) {
      debugPrint('❌ API also failed for quotes: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> createQuote(Map<String, dynamic> data) async {
    try {
      final response = await _apiService.post('/quotes/create', body: data);
      if (response != null && response['success'] == true) {
        final quote = response['data'] as Map<String, dynamic>;

        // --- AUTOMATION: Recording accounting and inventory ---
        _recordAccountingSale(quote, data);
        _deductInventoryStock(data['items']);

        return quote;
      }
      debugPrint('❌ API create quote failed: $response');
      throw Exception(response?['error'] ?? 'API Error');
    } catch (e) {
      debugPrint('⚠️ API create quote error: $e. Trying Direct DB...');
      try {
        final dbData = Map<String, dynamic>.from(data);
        if (dbData.containsKey('amountCents') &&
            !dbData.containsKey('amount_cents')) {
          dbData['amount_cents'] = dbData['amountCents'];
          dbData.remove('amountCents');
        }
        if (dbData.containsKey('taxAmountCents') &&
            !dbData.containsKey('tax_amount_cents')) {
          dbData['tax_amount_cents'] = dbData['taxAmountCents'];
          dbData.remove('taxAmountCents');
        }

        // Convert 'items' → 'line_items' JSONB; remove fields that don't exist as columns
        final rawItems = dbData.remove('items');
        if (rawItems is List && rawItems.isNotEmpty) {
          dbData['line_items'] = rawItems.map((e) {
            final unitPrice = (e['unit_price'] ?? e['price'] ?? 0) as num;
            final qty = (e['quantity'] ?? e['qty'] ?? 1) as num;
            return {
              'description': e['description'] ?? e['title'] ?? '',
              'quantity': qty,
              'unit_price': unitPrice,
              'total_price': e['total_price'] ?? unitPrice * qty,
            };
          }).toList();
        }
        // Remove API-only / camelCase fields not present in DB table
        dbData.remove('service_id');
        dbData.remove('isTaxApplied');
        dbData.remove('isFiscal');

        dbData['status'] = dbData['status'] ?? 'pending';
        final res = await _supabase
            .from('quote')
            .insert(dbData)
            .select()
            .single();

        final result = Map<String, dynamic>.from(res);
        if (result.containsKey('amount_cents') &&
            !result.containsKey('amountCents')) {
          result['amountCents'] = result['amount_cents'];
        }

        // --- AUTOMATION: Recording accounting and inventory ---
        _recordAccountingSale(result, data);
        _deductInventoryStock(data['items']);

        return result;
      } catch (dbError) {
        debugPrint('❌ Direct DB create quote failed: $dbError');
        return null;
      }
    }
  }

  /// Automated helper to record accounting entry after a quote/invoice is created
  void _recordAccountingSale(
    Map<String, dynamic> quote,
    Map<String, dynamic> originalData,
  ) async {
    try {
      final documentType =
          originalData['document_type'] ?? quote['document_type'];
      // Only record in accounting if it's an "invoice" (factura), not a "quote" (estimacion)
      if (documentType != 'factura') return;

      final leadId = quote['lead_id'];
      if (leadId == null) return;

      // We need business_id. We fetch it from the lead.
      final leadRes = await _supabase
          .from('leads')
          .select('business_id')
          .eq('id', leadId)
          .maybeSingle();
      final businessId = leadRes?['business_id'];
      if (businessId == null) return;

      final amountCents = quote['amountCents'] ?? quote['amount_cents'] ?? 0;
      final amount = amountCents / 100.0;
      final taxAmountCents =
          quote['taxAmountCents'] ?? originalData['taxAmountCents'] ?? 0;
      final taxAmount = taxAmountCents / 100.0;
      final ncf = quote['ncf'] ?? originalData['ncf'];
      final quoteId = quote['id'];
      final invoiceNumber = 'INV-${quoteId.toString().padLeft(6, '0')}';

      await _accountingService.recordSale(
        businessId: businessId,
        amount: amount,
        taxAmount: taxAmount,
        invoiceNumber: invoiceNumber,
        ncf: ncf,
      );
      debugPrint(
        '✅ Automated accounting entry created for invoice $invoiceNumber',
      );
    } catch (e) {
      debugPrint('❌ Failed to create automated accounting entry: $e');
    }
  }

  /// Automated helper to deduct stock from resources after a sale
  void _deductInventoryStock(dynamic items) async {
    if (items == null || items is! List) return;
    try {
      for (final item in items) {
        if (item is! Map) continue;
        final type = item['type']?.toString().toLowerCase();
        final resourceId = item['resourceId'];
        final qty = (item['qty'] ?? 0) as num;

        // Only deduct for material/inventory types with valid resourceId
        if (resourceId != null &&
            (type == 'material' || type == 'insumo' || type == 'inventario')) {
          final resId = resourceId is int
              ? resourceId
              : int.tryParse(resourceId.toString());
          if (resId == null) continue;

          // Perform atomic decrement if possible, or just update
          // Here we fetch current stock and subtract to be safe, though a raw SQL decrement would be better
          final current = await _supabase
              .from('resources')
              .select('stock_quantity, name')
              .eq('id', resId)
              .single();
          final currentStock = (current['stock_quantity'] ?? 0) as num;
          final name = current['name'] ?? 'Recurso';

          final newStock = currentStock - qty;
          await _supabase
              .from('resources')
              .update({'stock_quantity': newStock})
              .eq('id', resId);

          debugPrint(
            '📦 Inventory: Deducted $qty from $name (New stock: $newStock)',
          );
        }
      }
    } catch (e) {
      debugPrint('❌ Failed to deduct inventory: $e');
    }
  }

  Future<Map<String, dynamic>?> updateQuote(
    int quoteId,
    Map<String, dynamic> data,
  ) async {
    try {
      final response = await _apiService.put('/quotes/$quoteId', body: data);
      if (response != null && response['success'] == true) {
        final result = response['data'];
        _deductInventoryStock(data['items']);
        return result;
      }
      throw Exception('API Error');
    } catch (e) {
      debugPrint('⚠️ API update quote failed. Trying Direct DB...');
      try {
        final dbData = Map<String, dynamic>.from(data);

        // Normalise camelCase → snake_case amounts
        if (dbData.containsKey('amountCents') &&
            !dbData.containsKey('amount_cents')) {
          dbData['amount_cents'] = dbData.remove('amountCents');
        }
        if (dbData.containsKey('taxAmountCents') &&
            !dbData.containsKey('tax_amount_cents')) {
          dbData['tax_amount_cents'] = dbData.remove('taxAmountCents');
        }

        // Convert 'items' → 'line_items' JSONB
        final rawItems = dbData.remove('items');
        if (rawItems is List && rawItems.isNotEmpty) {
          dbData['line_items'] = rawItems.map((e) {
            final unitPrice = (e['unit_price'] ?? e['price'] ?? 0) as num;
            final qty = (e['quantity'] ?? e['qty'] ?? 1) as num;
            return {
              'description': e['description'] ?? e['title'] ?? '',
              'quantity': qty,
              'unit_price': unitPrice,
              'total_price': e['total_price'] ?? unitPrice * qty,
            };
          }).toList();
        }

        // Remove API-only or null fields that would break the DB update
        dbData.remove('service_id');
        dbData.remove('isTaxApplied');
        dbData.remove('isFiscal');
        dbData.removeWhere((_, v) => v == null);

        final res = await _supabase
            .from('quote')
            .update(dbData)
            .eq('id', quoteId)
            .select()
            .single();

        _deductInventoryStock(rawItems);
        return Map<String, dynamic>.from(res);
      } catch (dbError) {
        debugPrint('❌ Direct DB update quote failed: $dbError');
        return null;
      }
    }
  }

  Future<Map<String, dynamic>?> getFullQuote(int quoteId) async {
    try {
      final response = await _apiService.get('/quotes/full/$quoteId');
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is Map<String, dynamic>) return data;
        if (data is Map) return Map<String, dynamic>.from(data);
      }
      throw Exception('API Error');
    } catch (e) {
      debugPrint('Error fetching full quote via API: $e. Trying Direct DB...');
      try {
        // Fallback: build the full quote data from DB
        final res = await _supabase
            .from('quote')
            .select('''
                *,
                leads!inner (
                    id, 
                    business_id,
                    business (
                        *
                    ),
                    requests (
                        client (
                            *
                        )
                    )
                )
            ''')
            .eq('id', quoteId)
            .maybeSingle();

        if (res == null) return null;

        final map = Map<String, dynamic>.from(res);

        // Clean up amount format
        if (map.containsKey('amount_cents') &&
            !map.containsKey('amountCents')) {
          map['amountCents'] = map['amount_cents'];
        }

        // Structure to match API response expectations if possible, or let UI handle it
        // (The UI in business_invoice_details_sheet handles nested 'client' and 'business' objects)
        final leads = map['leads'];
        if (leads is Map) {
          // Extract business
          final business = leads['business'];
          if (business != null) {
            map['business'] = business;
          }
          // Extract client
          final requests = leads['requests'];
          if (requests is Map) {
            map['client'] = requests['client'];
          } else if (requests is List && requests.isNotEmpty) {
            map['client'] = requests.first['client'];
          }
        }

        return map;
      } catch (dbError) {
        debugPrint('❌ Direct DB fetch full quote failed: $dbError');
        return null;
      }
    }
  }

  /// Marks an invoice as paid and saves payment metadata
  Future<bool> markInvoicePaidExternal(
    int invoiceId,
    Map<String, dynamic> paymentData,
  ) async {
    final payload = {'status': 'paid', 'paid': true, ...paymentData};
    try {
      final response = await _apiService.put(
        '/invoices/$invoiceId',
        body: payload,
      );
      if (response != null && response['success'] == true) return true;
      // Fallback: direct DB
      final _ = await _supabase
          .from('invoices')
          .update(payload)
          .eq('id', invoiceId)
          .select()
          .single();
      return true;
    } catch (e) {
      try {
        await _supabase.from('invoices').update(payload).eq('id', invoiceId);
        return true;
      } catch (e2) {
        debugPrint('Error marking invoice paid: $e2');
        return false;
      }
    }
  }

  Future<Map<String, dynamic>?> getAcceptedQuoteForRequestId(
    int requestId,
  ) async {
    try {
      final response = await _apiService.get(
        '/quotes/accepted-quote-for-request-id/$requestId',
      );
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is Map<String, dynamic>) return data;
        if (data is Map) return Map<String, dynamic>.from(data);
      }
      return null;
    } catch (e) {
      debugPrint('Error fetching accepted quote for request: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> getAcceptedQuoteForLeadId(int leadId) async {
    try {
      final response = await _apiService.get(
        '/quotes/accepted-quote-for-lead-id/$leadId',
      );
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is Map<String, dynamic>) return data;
        if (data is Map) return Map<String, dynamic>.from(data);
      }
      return null;
    } catch (e) {
      debugPrint('Error fetching accepted quote for lead: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> createQuoteFromBooking({
    required int leadId,
    required int bookingId,
    required int amountCents,
    required String description,
    DateTime? expiring,
  }) async {
    try {
      final fields = <String, dynamic>{
        'lead_id': leadId,
        'booking_id': bookingId,
        'amountCents': amountCents,
        'description': description,
      };
      if (expiring != null) {
        fields['expiring'] = expiring.toIso8601String();
      }
      final response = await _apiService.post(
        '/quotes/create-from-booking',
        body: fields,
      );
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is Map<String, dynamic>) return data;
        if (data is Map) return Map<String, dynamic>.from(data);
      }
      throw Exception('API Error');
    } catch (e) {
      debugPrint('Error creating quote from booking: $e. Trying Direct DB...');
      try {
        final dbData = <String, dynamic>{
          'lead_id': leadId,
          'booking_id': bookingId,
          'amount_cents': amountCents, // Use DB column name
          'description': description,
          'status': 'pending', // Default status
        };
        if (expiring != null) {
          dbData['expiring'] = expiring.toIso8601String();
        }

        final res = await _supabase
            .from('quote')
            .insert(dbData)
            .select()
            .single();

        final result = Map<String, dynamic>.from(res);
        if (result.containsKey('amount_cents') &&
            !result.containsKey('amountCents')) {
          result['amountCents'] = result['amount_cents'];
        }
        return result;
      } catch (dbError) {
        debugPrint('❌ Direct DB create quote from booking failed: $dbError');
        return null;
      }
    }
  }

  Future<bool> deleteQuote(int quoteId) async {
    try {
      final response = await _apiService.delete('/quotes/$quoteId');
      if (response != null && response['success'] == true) return true;
      throw Exception('API Error');
    } catch (e) {
      debugPrint('⚠️ API delete quote failed. Trying Direct DB...');
      try {
        await _supabase.from('quote').delete().eq('id', quoteId);
        return true;
      } catch (dbError) {
        debugPrint('❌ Direct DB delete quote failed: $dbError');
        return false;
      }
    }
  }

  Future<String?> getQuotePdfUrl(int quoteId) async {
    return '${_apiService.baseUrl}/quotes/$quoteId/pdf';
  }

  Future<Uint8List?> getQuotePdfBytes(int quoteId) async {
    try {
      return await _apiService.getBytes('/quotes/$quoteId/pdf');
    } catch (e) {
      debugPrint('Error getting PDF bytes: $e');
      return null;
    }
  }

  Future<Uint8List?> getInvoicePdfBytes(int businessId, int invoiceId) async {
    try {
      return await _apiService.getBytes(
        '/business/$businessId/invoices/$invoiceId/pdf',
      );
    } catch (e) {
      debugPrint('Error getting invoice PDF: $e');
      return null;
    }
  }

  // ── Invoices (own table) ──────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getInvoices(int businessId) async {
    try {
      debugPrint(
        '🔍 getInvoices: querying table "invoices" WHERE business_id=$businessId',
      );
      // Try with client join first
      List<Map<String, dynamic>> list;
      try {
        final data = await _supabase
            .from('invoices')
            .select(
              '*, client:client_id(id, first_name, last_name, email, phone, photo_id)',
            )
            .eq('business_id', businessId)
            .order('created_at', ascending: false);
        list = List<Map<String, dynamic>>.from(data as List);
      } catch (_) {
        // Join failed (RLS on client table?) — fetch without join
        debugPrint('⚠️ getInvoices: join failed, fetching without client join');
        final data = await _supabase
            .from('invoices')
            .select('*')
            .eq('business_id', businessId)
            .order('created_at', ascending: false);
        list = List<Map<String, dynamic>>.from(data as List);
      }

      // For invoices with client_id but no client data, fetch client names
      final needsClient = list
          .where((inv) => inv['client_id'] != null && inv['client'] == null)
          .toList();
      if (needsClient.isNotEmpty) {
        final clientIds = needsClient
            .map((inv) => inv['client_id'])
            .toSet()
            .toList();
        try {
          final clients = await _supabase
              .from('client')
              .select('id, first_name, last_name, email, phone, photo_id')
              .inFilter('id', clientIds);
          final clientMap = <int, Map<String, dynamic>>{};
          for (final c in (clients as List)) {
            clientMap[(c['id'] as num).toInt()] = Map<String, dynamic>.from(c);
          }
          for (final inv in list) {
            final cid = inv['client_id'];
            if (cid != null &&
                inv['client'] == null &&
                clientMap.containsKey((cid as num).toInt())) {
              inv['client'] = clientMap[(cid).toInt()];
            }
          }
        } catch (e) {
          debugPrint('⚠️ getInvoices: client lookup failed: $e');
        }
      }

      debugPrint('✅ getInvoices: Got ${list.length} rows');
      for (final inv in list) {
        final c = inv['client'];
        final cName = c is Map
            ? '${c['first_name'] ?? ''} ${c['last_name'] ?? ''}'.trim()
            : 'Sin cliente';
        debugPrint(
          '   📄 id=${inv['id']} status=${inv['status']} client=$cName amount=${inv['amount_cents']}',
        );
      }
      return list;
    } catch (e) {
      debugPrint('❌ getInvoices FAILED: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>?> createInvoice(Map<String, dynamic> data) async {
    try {
      final res = await _socketsClient.sendRpc('create_invoice', data);
      if (res['status'] == 'success') {
        return res['data'] as Map<String, dynamic>?;
      }
      throw Exception(res['error'] ?? 'API Error via Sockets');
    } catch (e) {
      debugPrint('Error creating invoice via RPC, trying Direct DB: $e');
      try {
        final res = await _supabase
            .from('invoices')
            .insert(data)
            .select()
            .single();
        return res;
      } catch (dbError) {
        debugPrint('Direct DB Error creating invoice: $dbError');
        return null;
      }
    }
  }

  Future<Map<String, dynamic>?> updateInvoice(
    int invoiceId,
    Map<String, dynamic> data,
  ) async {
    try {
      final res = await _supabase
          .from('invoices')
          .update(data)
          .eq('id', invoiceId)
          .select()
          .single();
      return res;
    } catch (e) {
      debugPrint('Error updating invoice: $e');
      return null;
    }
  }

  Future<bool> deleteInvoice(int invoiceId) async {
    try {
      await _supabase.from('invoices').delete().eq('id', invoiceId);
      return true;
    } catch (e) {
      debugPrint('Error deleting invoice: $e');
      return false;
    }
  }

  // --- Business Mutations ---

  Future<Map<String, dynamic>?> createBusiness(
    Map<String, dynamic> businessData,
  ) async {
    try {
      final response = await _apiService.post(
        '/business/new',
        body: businessData,
        timeout: const Duration(seconds: 120),
      );

      // Log raw response for debugging in dev
      debugPrint('📥 createBusiness raw response: $response');

      if (response == null) {
        throw Exception('El servidor devolvió una respuesta vacía');
      }

      // Case 1: Standard wrapper {"success": true, "data": {...}}
      if (response is Map && response['success'] == true) {
        return response['data'] as Map<String, dynamic>?;
      }

      // Case 2: Direct object return (resilience for new JSON-only endpoint)
      if (response is Map &&
          (response.containsKey('id') || response.containsKey('business_id'))) {
        return response as Map<String, dynamic>;
      }

      // Case 3: Error wrapped in response
      if (response is Map && response.containsKey('error')) {
        throw Exception(response['error']);
      }

      // Case 4: Unknown format but not null
      if (response is Map) {
        return response as Map<String, dynamic>;
      }

      return null;
    } catch (e) {
      debugPrint('❌ Error in createBusiness: $e');
      rethrow;
    }
  }

  Future<bool> deleteBusiness(int businessId, int clientId) async {
    try {
      final response = await _apiService.delete(
        '/business/$businessId?client_id=$clientId',
      );
      return response != null && response['success'] == true;
    } catch (e) {
      debugPrint('Error deleting business: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> updateBusiness(
    int businessId,
    Map<String, dynamic> data,
  ) async {
    try {
      final response = await _apiService.put(
        '/business/$businessId',
        body: data,
      );
      if (response != null && response['success'] == true) {
        return response['data'];
      }
      return null;
    } catch (e) {
      debugPrint('Error updating business: $e');
      return null;
    }
  }

  // --- Services Mutations ---

  Future<Map<String, dynamic>?> createService(
    Map<String, dynamic> serviceData, {
    http.MultipartFile? profileImage,
    List<http.MultipartFile>? images,
  }) async {
    try {
      // The services router is mounted at /business/services in main.py.
      // Posting to /services/create returns 404, which the catch below
      // swallows into `null` and the publish-service sheet just sits
      // there with a spinner — exactly the symptom users hit.
      final response = await _apiService.postForm(
        '/business/services/create',
        fields: serviceData,
        files: [
          if (profileImage != null) profileImage,
          if (images != null) ...images,
        ],
      );
      if (response != null && response['success'] == true) {
        return response['data'];
      }
      return null;
    } catch (e) {
      debugPrint('Error creating service: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> updateService(
    int serviceId,
    Map<String, dynamic> serviceData, {
    http.MultipartFile? profileImage,
    List<http.MultipartFile>? images,
  }) async {
    try {
      final response = await _apiService.putForm(
        '/business/services/$serviceId',
        fields: serviceData,
        files: [
          if (profileImage != null) profileImage,
          if (images != null) ...images,
        ],
      );
      if (response != null && response['success'] == true) {
        return response['data'];
      }
      return null;
    } catch (e) {
      debugPrint('Error updating service: $e');
      return null;
    }
  }

  Future<bool> deleteService(int serviceId) async {
    try {
      final response = await _apiService.delete('/business/services/$serviceId');
      return response != null && response['success'] == true;
    } catch (e) {
      debugPrint('Error deleting service: $e');
      return false;
    }
  }

  // --- Employees Mutations ---

  // --- Business Clients Mutations ---

  Future<Map<String, dynamic>?> createBusinessClient(
    Map<String, dynamic> data,
  ) async {
    try {
      final response = await _apiService.post(
        '/business/business-clients/create',
        body: data,
      );
      if (response != null && response['success'] == true) {
        return response['data'];
      }
      throw Exception(response?['error'] ?? 'API Error');
    } catch (e) {
      debugPrint(
        '⚠️ API create business client failed: $e. Trying Direct DB...',
      );
      try {
        final email = data['email']?.toString().trim() ?? '';
        int? clientId;

        // 1. Look up existing client by email to avoid duplicates
        if (email.isNotEmpty) {
          final existing = await _supabase
              .from('client')
              .select('id')
              .eq('email', email)
              .maybeSingle();
          if (existing != null) {
            clientId = existing['id'] as int;
            debugPrint('✅ Found existing client id=$clientId for email=$email');
          }
        }

        // 2. If not found, create a new client record
        if (clientId == null) {
          final clientRow = await _supabase
              .from('client')
              .insert({
                'first_name': data['first_name'] ?? '',
                'last_name': data['last_name'] ?? '',
                'email': email,
                'phone': data['phone'] ?? '',
              })
              .select()
              .single();
          clientId = clientRow['id'] as int;
          debugPrint('✅ Created new client id=$clientId');
        }

        // 3. Link to business without requiring a DB unique constraint.
        final businessId = data['business_id'];
        final existingLink = await _supabase
            .from('business_clients')
            .select('id')
            .eq('business_id', businessId)
            .eq('client_id', clientId)
            .maybeSingle();

        if (existingLink == null) {
          final linkData = <String, dynamic>{
            'business_id': businessId,
            'client_id': clientId,
          };
          for (final field in [
            'company',
            'source',
            'satisfaction_score',
            'tags',
            'follow_up_date',
            'social_links',
            'custom_fields',
            'greg_summary',
          ]) {
            if (data[field] != null) linkData[field] = data[field];
          }
          await _supabase.from('business_clients').insert(linkData);
        }

        debugPrint('✅ Business client linked via Direct DB');
        return {
          'id': clientId,
          'first_name': data['first_name'],
          'last_name': data['last_name'],
          'email': email,
          'phone': data['phone'],
        };
      } catch (dbError) {
        debugPrint('❌ Direct DB create business client failed: $dbError');
        return null;
      }
    }
  }

  Future<bool> deleteBusinessClient(int id) async {
    try {
      final response = await _apiService.delete('/business/clients/$id');
      if (response != null && response['success'] == true) return true;
      throw Exception('API Error');
    } catch (e) {
      debugPrint(
        '⚠️ API delete business client failed: $e. Trying Direct DB...',
      );
      try {
        // Prefer deleting by link id, then fallback by client_id.
        final byLink = await _supabase
            .from('business_clients')
            .delete()
            .eq('id', id)
            .select('id');
        final byLinkRows = byLink as List;
        if (byLinkRows.isEmpty) {
          await _supabase.from('business_clients').delete().eq('client_id', id);
        }
        debugPrint('✅ Business client link deleted via Direct DB');
        return true;
      } catch (dbError) {
        debugPrint('❌ Direct DB delete business client failed: $dbError');
        return false;
      }
    }
  }

  Future<Map<String, dynamic>?> updateBusinessClient(
    int id,
    Map<String, dynamic> data,
  ) async {
    try {
      final response = await _apiService.put(
        '/business/clients/$id',
        body: data,
      );
      if (response != null && response['success'] == true) {
        return response['data'];
      }
      throw Exception('API Error');
    } catch (e) {
      debugPrint('⚠️ API update business client failed. Trying Direct DB...');
      try {
        final dynamic rawClientId = data['client_id'] ?? data['id'] ?? id;
        final clientId = rawClientId is int
            ? rawClientId
            : int.tryParse(rawClientId.toString());
        if (clientId == null) {
          throw Exception('Missing valid client_id for fallback update');
        }

        // Update the client record (personal/contact fields).
        final clientData = <String, dynamic>{};
        for (final f in [
          'first_name',
          'last_name',
          'email',
          'phone',
          'city',
          'country',
          'address',
          'instagram',
          'linkedin',
          'website',
          'preferred_language',
          'dob',
        ]) {
          if (data[f] != null) clientData[f] = data[f];
        }
        Map<String, dynamic>? res;
        if (clientData.isNotEmpty) {
          res = await _supabase
              .from('client')
              .update(clientData)
              .eq('id', clientId)
              .select()
              .single();
        }

        // Update business_clients record (CRM fields).
        final bcData = <String, dynamic>{};
        for (final f in [
          'company',
          'source',
          'satisfaction_score',
          'tags',
          'follow_up_date',
          'social_links',
          'custom_fields',
          'greg_summary',
          'obo_business_id',
        ]) {
          if (data[f] != null) bcData[f] = data[f];
        }
        if (bcData.isNotEmpty) {
          await _supabase.from('business_clients').update(bcData).eq('id', id);
        }

        debugPrint('✅ Business client updated via Direct DB');
        return res ?? {};
      } catch (dbError) {
        debugPrint('❌ Direct DB update business client failed: $dbError');
        return null;
      }
    }
  }

  // --- Client Projects ---

  Future<List<Map<String, dynamic>>> getClientProjects(
    int businessId,
    int businessClientId,
  ) async {
    try {
      final response = await _apiService.get(
        '/projects?business_id=$businessId&business_client_id=$businessClientId',
      );
      if (response != null && response['success'] == true) {
        return List<Map<String, dynamic>>.from(response['data'] ?? []);
      }
      throw Exception('API Error');
    } catch (e) {
      debugPrint('⚠️ API getClientProjects failed: $e. Trying Direct DB...');
      try {
        final res = await _supabase
            .from('projects')
            .select('*')
            .eq('business_id', businessId)
            .eq('business_client_id', businessClientId)
            .order('created_at', ascending: false);
        return List<Map<String, dynamic>>.from(res as List);
      } catch (dbError) {
        debugPrint('❌ Direct DB getClientProjects failed: $dbError');
        return [];
      }
    }
  }

  Future<Map<String, dynamic>?> createClientProject(
    Map<String, dynamic> data,
  ) async {
    try {
      final response = await _apiService.post('/projects', body: data);
      if (response != null && response['success'] == true) {
        return response['data'] as Map<String, dynamic>?;
      }
      throw Exception('API Error');
    } catch (e) {
      debugPrint('⚠️ API createClientProject failed: $e. Trying Direct DB...');
      try {
        final res = await _supabase
            .from('projects')
            .insert(data)
            .select()
            .single();
        return res;
      } catch (dbError) {
        debugPrint('❌ Direct DB createClientProject failed: $dbError');
        return null;
      }
    }
  }

  Future<Map<String, dynamic>?> updateClientProject(
    int projectId,
    Map<String, dynamic> data,
  ) async {
    try {
      final response = await _apiService.put(
        '/projects/$projectId',
        body: data,
      );
      if (response != null && response['success'] == true) {
        return response['data'] as Map<String, dynamic>?;
      }
      throw Exception('API Error');
    } catch (e) {
      debugPrint('⚠️ API updateClientProject failed: $e. Trying Direct DB...');
      try {
        final res = await _supabase
            .from('projects')
            .update(data)
            .eq('id', projectId)
            .select()
            .single();
        return res;
      } catch (dbError) {
        debugPrint('❌ Direct DB updateClientProject failed: $dbError');
        return null;
      }
    }
  }

  Future<bool> deleteClientProject(int projectId) async {
    try {
      final response = await _apiService.delete('/projects/$projectId');
      if (response != null && response['success'] == true) return true;
      throw Exception('API Error');
    } catch (e) {
      debugPrint('⚠️ API deleteClientProject failed: $e. Trying Direct DB...');
      try {
        await _supabase.from('projects').delete().eq('id', projectId);
        return true;
      } catch (dbError) {
        debugPrint('❌ Direct DB deleteClientProject failed: $dbError');
        return false;
      }
    }
  }

  Future<List<Map<String, dynamic>>> getProjectMilestones(int projectId) async {
    try {
      final response = await _apiService.get('/projects/$projectId/milestones');
      if (response != null && response['success'] == true) {
        return List<Map<String, dynamic>>.from(response['data'] ?? []);
      }
      throw Exception('API Error');
    } catch (e) {
      debugPrint('⚠️ API getProjectMilestones failed: $e. Trying Direct DB...');
      try {
        final res = await _supabase
            .from('project_milestones')
            .select('*')
            .eq('project_id', projectId)
            .order('sort_order')
            .order('created_at');
        return List<Map<String, dynamic>>.from(res as List);
      } catch (dbError) {
        debugPrint('❌ Direct DB getProjectMilestones failed: $dbError');
        return [];
      }
    }
  }

  Future<Map<String, dynamic>?> createMilestone(
    int projectId,
    Map<String, dynamic> data,
  ) async {
    try {
      final response = await _apiService.post(
        '/projects/$projectId/milestones',
        body: data,
      );
      if (response != null && response['success'] == true) {
        return response['data'] as Map<String, dynamic>?;
      }
      throw Exception('API Error');
    } catch (e) {
      debugPrint('⚠️ API createMilestone failed: $e. Trying Direct DB...');
      try {
        final row = {'project_id': projectId, ...data};
        final res = await _supabase
            .from('project_milestones')
            .insert(row)
            .select()
            .single();
        return res;
      } catch (dbError) {
        debugPrint('❌ Direct DB createMilestone failed: $dbError');
        return null;
      }
    }
  }

  Future<Map<String, dynamic>?> toggleMilestone(
    int projectId,
    int milestoneId,
    bool currentValue,
  ) async {
    try {
      final response = await _apiService.patch(
        '/projects/$projectId/milestones/$milestoneId/toggle',
        body: {},
      );
      if (response != null && response['success'] == true) {
        return response['data'] as Map<String, dynamic>?;
      }
      throw Exception('API Error');
    } catch (e) {
      debugPrint('⚠️ API toggleMilestone failed: $e. Trying Direct DB...');
      try {
        final newVal = !currentValue;
        final updateData = <String, dynamic>{'is_completed': newVal};
        if (newVal) {
          updateData['completed_at'] = DateTime.now().toUtc().toIso8601String();
        } else {
          updateData['completed_at'] = null;
        }
        final res = await _supabase
            .from('project_milestones')
            .update(updateData)
            .eq('id', milestoneId)
            .select()
            .single();
        return res;
      } catch (dbError) {
        debugPrint('❌ Direct DB toggleMilestone failed: $dbError');
        return null;
      }
    }
  }

  Future<bool> deleteMilestone(int projectId, int milestoneId) async {
    try {
      final response = await _apiService.delete(
        '/projects/$projectId/milestones/$milestoneId',
      );
      if (response != null && response['success'] == true) return true;
      throw Exception('API Error');
    } catch (e) {
      debugPrint('⚠️ API deleteMilestone failed: $e. Trying Direct DB...');
      try {
        await _supabase
            .from('project_milestones')
            .delete()
            .eq('id', milestoneId);
        return true;
      } catch (dbError) {
        debugPrint('❌ Direct DB deleteMilestone failed: $dbError');
        return false;
      }
    }
  }

  Future<List<Map<String, dynamic>>> getPaymentMethodsForBusiness(
    int businessId,
    int clientId,
  ) async {
    try {
      final response = await _apiService.get(
        '/payments/methods?client_id=$clientId&business_id=$businessId',
      );
      if (response != null && response['success'] == true) {
        return List<Map<String, dynamic>>.from(response['data']);
      }
      return [];
    } catch (e) {
      debugPrint('Error fetching payment methods: $e');
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getBusinessTransactions(
    int businessId, {
    int? clientId,
  }) async {
    try {
      final response = await _apiService.get(
        '/payments/transactions/business/$businessId',
        queryParameters: {'client_id': clientId},
      );
      if (response != null && response['success'] == true) {
        return List<Map<String, dynamic>>.from(response['data']);
      }
      return [];
    } catch (e) {
      debugPrint('Error fetching business transactions: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>?> createBusinessStripeCustomer(
    int businessId,
  ) async {
    try {
      final response = await _apiService.post(
        '/business/$businessId/stripe-customer',
      );
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is Map<String, dynamic>) return data;
        if (data is Map) return Map<String, dynamic>.from(data);
      }
      return null;
    } catch (e) {
      debugPrint('Error creating business Stripe customer: $e');
      return null;
    }
  }

  // --- Resources ---
  Future<List<Map<String, dynamic>>> getResources(int businessId) async {
    // Try Supabase directly first — avoids backend 400 errors.
    try {
      final res = await _supabase
          .from('resources')
          .select()
          .eq('business_id', businessId)
          .order('name');
      return List<Map<String, dynamic>>.from(res as List);
    } catch (e) {
      debugPrint('Supabase getResources error, trying API: $e');
    }
    // Fallback to backend API
    try {
      final response = await _apiService.get('/resources/business/$businessId');
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        }
      }
      return [];
    } catch (e) {
      debugPrint('Error fetching resources: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>?> getActiveResourceAssignment(
    int resourceId,
  ) async {
    try {
      final response = await _apiService.get(
        '/resources/$resourceId/assignment/active',
      );
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data == null) return null;
        return Map<String, dynamic>.from(data);
      }
      return null;
    } catch (e) {
      debugPrint('Error fetching active resource assignment: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> assignResource({
    required int businessId,
    required int resourceId,
    required String assigneeType,
    required int assigneeId,
    int? assignedBy,
    String? notes,
  }) async {
    // Try Supabase directly first
    try {
      final res = await _supabase
          .from('resource_assignments')
          .upsert({
            'business_id': businessId,
            'resource_id': resourceId,
            'assignee_type': assigneeType,
            'assignee_id': assigneeId,
            if (assignedBy != null) 'assigned_by': assignedBy,
            if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
            'assigned_at': DateTime.now().toIso8601String(),
          })
          .select()
          .maybeSingle();
      return res != null ? Map<String, dynamic>.from(res) : {};
    } catch (e) {
      debugPrint('Supabase assignResource error, trying API: $e');
    }
    // Fallback to backend API
    try {
      final response = await _apiService.post(
        '/resources/$resourceId/assign',
        body: {
          'business_id': businessId,
          'assignee_type': assigneeType,
          'assignee_id': assigneeId,
          if (assignedBy != null) 'assigned_by': assignedBy,
          if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        },
      );

      if (response != null && response['success'] == true) {
        return Map<String, dynamic>.from(response['data']);
      }
      return null;
    } catch (e) {
      debugPrint('Error assigning resource: $e');
      return null;
    }
  }

  Future<bool> unassignResource({
    required int businessId,
    required int resourceId,
    int? unassignedBy,
    String? notes,
  }) async {
    try {
      final response = await _apiService.post(
        '/resources/$resourceId/unassign',
        body: {
          'business_id': businessId,
          if (unassignedBy != null) 'unassigned_by': unassignedBy,
          if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        },
      );
      return response != null && response['success'] == true;
    } catch (e) {
      debugPrint('Error unassigning resource: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> getResourceUsageLogs(
    int resourceId,
  ) async {
    try {
      final response = await _apiService.get('/resources/$resourceId/usage');
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        }
      }
      return [];
    } catch (e) {
      debugPrint('Error fetching resource usage logs: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>?> checkOutResource({
    required int businessId,
    required int resourceId,
    String? notes,
  }) async {
    try {
      final response = await _apiService.post(
        '/resources/$resourceId/check-out',
        body: {
          'business_id': businessId,
          if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        },
      );
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data == null) return null;
        return Map<String, dynamic>.from(data);
      }
      return null;
    } catch (e) {
      debugPrint('Error checking-out resource: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> checkInResource({
    required int businessId,
    required int resourceId,
    String? notes,
  }) async {
    try {
      final response = await _apiService.post(
        '/resources/$resourceId/check-in',
        body: {
          'business_id': businessId,
          if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        },
      );
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data == null) return null;
        return Map<String, dynamic>.from(data);
      }
      return null;
    } catch (e) {
      debugPrint('Error checking-in resource: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> createResource(
    Map<String, dynamic> data,
  ) async {
    try {
      final response = await _apiService.post('/resources/create', body: data);
      if (response != null && response['success'] == true) {
        return response['data'];
      }
      return null;
    } catch (e) {
      debugPrint('Error creating resource: $e');
      return null;
    }
  }

  // --- OPS: Material Invoices ---
  Future<List<Map<String, dynamic>>> getMaterialInvoices(int businessId) async {
    try {
      final response = await _apiService.get(
        '/ops/material-invoices?business_id=$businessId',
      );
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is List) return List<Map<String, dynamic>>.from(data);
      }
      return [];
    } catch (e) {
      debugPrint('Error fetching material invoices: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>?> createMaterialInvoice(
    Map<String, dynamic> data,
  ) async {
    try {
      final response = await _apiService.post(
        '/ops/material-invoices',
        body: data,
      );
      if (response != null && response['success'] == true) {
        final payload = response['data'];
        if (payload == null) return null;
        return Map<String, dynamic>.from(payload);
      }
      return null;
    } catch (e) {
      debugPrint('Error creating material invoice: $e');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> getMaterialInvoiceItems({
    required int businessId,
    required int invoiceId,
  }) async {
    try {
      final response = await _apiService.get(
        '/ops/material-invoices/$invoiceId/items?business_id=$businessId',
      );
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is List) return List<Map<String, dynamic>>.from(data);
      }
      return [];
    } catch (e) {
      debugPrint('Error fetching invoice items: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>?> addMaterialInvoiceItem({
    required int invoiceId,
    required Map<String, dynamic> data,
  }) async {
    try {
      final response = await _apiService.post(
        '/ops/material-invoices/$invoiceId/items',
        body: data,
      );
      if (response != null && response['success'] == true) {
        final payload = response['data'];
        if (payload == null) return null;
        return Map<String, dynamic>.from(payload);
      }
      return null;
    } catch (e) {
      debugPrint('Error adding invoice item: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> linkMaterialInvoiceItem({
    required int itemId,
    required int businessId,
    int? resourceId,
  }) async {
    try {
      final response = await _apiService.post(
        '/ops/material-invoice-items/$itemId/link',
        body: {
          'business_id': businessId,
          if (resourceId != null) 'resource_id': resourceId,
        },
      );
      if (response != null && response['success'] == true) {
        final payload = response['data'];
        if (payload == null) return null;
        return Map<String, dynamic>.from(payload);
      }
      return null;
    } catch (e) {
      debugPrint('Error linking invoice item: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> updateResource(
    int id,
    Map<String, dynamic> data,
  ) async {
    try {
      final response = await _apiService.put('/resources/$id', body: data);
      if (response != null && response['success'] == true) {
        return response['data'];
      }
      return null;
    } catch (e) {
      debugPrint('Error updating resource: $e');
      return null;
    }
  }

  Future<bool> deleteResource(int id) async {
    try {
      final response = await _apiService.delete('/resources/$id');
      if (response != null && response['success'] == true) return true;
      return false;
    } catch (e) {
      debugPrint('Error deleting resource: $e');
      return false;
    }
  }

  Future<bool> createEvent(Map<String, dynamic> data) async {
    try {
      final response = await _apiService.post(
        '/events/create',
        body: data,
        // files: ... add later if we support image upload in UI
      );
      if (response != null && response['success'] == true) {
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('Error creating event: $e');
      return false;
    }
  }

  Future<bool> updateEvent(int eventId, Map<String, dynamic> data) async {
    try {
      // Backend update is PUT /events/{id}
      final response = await _apiService.put('/events/$eventId', body: data);
      if (response != null && response['success'] == true) {
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('Error updating event: $e');
      return false;
    }
  }

  Future<bool> deleteEvent(int eventId, int businessId) async {
    try {
      // Backend delete is DELETE /events/{id}?business_id=...
      // Or pass business_id in body? My backend delete router expects query param?
      // Let's check backend router:
      // function delete_event(event_id: int, business_id: int, ...)
      // Since it's a GET param usually for DELETE unless specified Body.
      // FastAPI defaults top-level args to Query if not simple types?
      // Let's assume Query param.
      // ApiClient delete supports body.
      // I'll assume I can pass qparams in URL.

      final response = await _apiService.delete(
        '/events/$eventId?business_id=$businessId',
      );
      if (response != null && response['success'] == true) {
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('Error deleting event: $e');
      return false;
    }
  }

  /// Generates a share link that a prospective client can open in a browser
  /// to self-register as a contact for [businessId].
  Future<String?> generateClientShareLink(int businessId) async {
    try {
      final response = await _apiService.post(
        '/business/clients/share-link?business_id=$businessId',
        body: {},
      );
      if (response != null && response['success'] == true) {
        return response['data']?['url'] as String?;
      }
      return null;
    } catch (e) {
      debugPrint('Error generating share link: $e');
      return null;
    }
  }
}

// --- Provider ---

final businessRepositoryProvider = Provider<BusinessRepository>((ref) {
  final apiService = ref.watch(apiClientProvider);
  final accountingService = ref.watch(accountingServiceProvider);
  final socketsClient = ref.watch(maxVSocketsProvider);
  return BusinessRepository(
    Supabase.instance.client,
    apiService,
    accountingService,
    socketsClient,
  );
});

final businessProvider =
    AsyncNotifierProvider<BusinessNotifier, BusinessDashboardData>(
      BusinessNotifier.new,
    );

class BusinessNotifier extends AsyncNotifier<BusinessDashboardData> {
  SupabaseClient get _supabase => Supabase.instance.client;
  BusinessRepository? _repository;
  LeadsService? _leadsService;
  RealtimeChannel? _leadsSubscription;
  RealtimeChannel? _employeesSubscription;
  RealtimeChannel? _eventsSubscription;

  String? _extractMissingColumn(Object error) {
    final msg = error.toString();
    final regex = RegExp(r"'([a-zA-Z0-9_]+)' column");
    final match = regex.firstMatch(msg);
    return match?.group(1);
  }

  Future<Map<String, dynamic>?> _updateBusinessDbAdaptive(
    int businessId,
    Map<String, dynamic> payload,
  ) async {
    final mutable = Map<String, dynamic>.from(payload)
      ..removeWhere((_, v) => v == null);

    for (int i = 0; i < 8 && mutable.isNotEmpty; i++) {
      try {
        final res = await _supabase
            .from('business')
            .update(mutable)
            .eq('id', businessId)
            .select()
            .maybeSingle();
        return res == null ? null : Map<String, dynamic>.from(res);
      } catch (e) {
        final missing = _extractMissingColumn(e);
        if (missing != null && mutable.containsKey(missing)) {
          mutable.remove(missing);
          continue;
        }
        rethrow;
      }
    }
    return null;
  }

  @override
  Future<BusinessDashboardData> build() async {
    ref.onDispose(() {
      _leadsSubscription?.unsubscribe();
      _employeesSubscription?.unsubscribe();
      _eventsSubscription?.unsubscribe();
    });
    _repository = ref.read(businessRepositoryProvider);
    _leadsService = ref.read(leadsServiceProvider);

    final repo = _repository!;
    final leadsService = _leadsService!;

    final authState = ref.watch(authStateProvider);
    if (authState.value?.session == null) {
      return BusinessDashboardData.empty();
    }

    final profile = ref.watch(profileProvider).value;
    if (profile == null) {
      return BusinessDashboardData.empty();
    }

    Map<String, dynamic> businessMap = {};
    final int? businessId = ref.read(activeBusinessProvider)?.id;

    // Fetch full business profile from API
    if (businessId != null) {
      try {
        final full = await repo.getBusinessById(businessId);
        if (full != null) {
          businessMap = Map<String, dynamic>.from(full);
          debugPrint(
            '✅ BusinessProvider: Full profile loaded for business $businessId',
          );
        } else {
          final activeBiz = ref.read(activeBusinessProvider);
          businessMap = {
            'id': businessId,
            'name': activeBiz?.name ?? 'My Business',
            'profile_image': activeBiz?.profileImage,
            'owner_user': profile.userId,
          };
        }
      } catch (e) {
        debugPrint('❌ BusinessProvider: getBusinessById failed: $e');
        final activeBiz = ref.read(activeBusinessProvider);
        businessMap = {
          'id': businessId,
          'name': activeBiz?.name ?? 'My Business',
          'profile_image': activeBiz?.profileImage,
          'owner_user': profile.userId,
        };
      }
    }

    if (businessId == null) {
      debugPrint('❌ BusinessProvider: No Business ID found. Returning empty.');
      return BusinessDashboardData.empty();
    }

    if (businessMap['customer_id'] != null) {
      debugPrint(
        '✅ BusinessProvider: Stripe customer_id=${businessMap['customer_id']}',
      );
    }

    if (_leadsSubscription == null) {
      _subscribeToLeads(businessId);
    }
    if (_employeesSubscription == null) {
      _subscribeToEmployees(businessId);
    }
    if (_eventsSubscription == null) {
      _subscribeToEvents(businessId);
    }

    // ── Fire ALL requests in parallel, but with short timeouts ───
    // Essential data has a 15s timeout; secondary data 10s to avoid blocking
    final results = await Future.wait([
      leadsService
          .fetchBusinessLeads(businessId)
          .timeout(
            const Duration(seconds: 15),
            onTimeout: () {
              debugPrint('⏱️ BusinessProvider: Leads timeout');
              return <Lead>[];
            },
          )
          .catchError((e) {
            debugPrint('❌ BusinessProvider: Lead fetch failed: $e');
            return <Lead>[];
          }),
      repo
          .getStaff(businessId)
          .timeout(
            const Duration(seconds: 15),
            onTimeout: () {
              debugPrint('⏱️ BusinessProvider: Employees timeout');
              return <Map<String, dynamic>>[];
            },
          )
          .catchError((e) {
            debugPrint('❌ BusinessProvider: Employee fetch failed: $e');
            return <Map<String, dynamic>>[];
          }),
      repo
          .getServices(businessId)
          .timeout(
            const Duration(seconds: 15),
            onTimeout: () {
              debugPrint('⏱️ BusinessProvider: Services timeout');
              return <Map<String, dynamic>>[];
            },
          )
          .catchError((e) {
            debugPrint('❌ BusinessProvider: Service fetch failed: $e');
            return <Map<String, dynamic>>[];
          }),
      repo
          .getClients(businessId)
          .timeout(
            const Duration(seconds: 15),
            onTimeout: () {
              debugPrint('⏱️ BusinessProvider: Clients timeout');
              return <Map<String, dynamic>>[];
            },
          )
          .catchError((e) {
            debugPrint('❌ BusinessProvider: Client fetch failed: $e');
            return <Map<String, dynamic>>[];
          }),
      repo
          .getQuotes(businessId)
          .timeout(
            const Duration(seconds: 10),
            onTimeout: () => <Map<String, dynamic>>[],
          )
          .catchError((e) {
            debugPrint('❌ BusinessProvider: Quote fetch failed: $e');
            return <Map<String, dynamic>>[];
          }),
      (businessMap['validated'] == true)
          ? repo
                .getReviews(businessId)
                .timeout(
                  const Duration(seconds: 10),
                  onTimeout: () => <Map<String, dynamic>>[],
                )
                .catchError((e) {
                  debugPrint('❌ BusinessProvider: Reviews fetch failed: $e');
                  return <Map<String, dynamic>>[];
                })
          : Future.value(<Map<String, dynamic>>[]),
      repo
          .getEvents(businessId)
          .timeout(
            const Duration(seconds: 10),
            onTimeout: () => <Map<String, dynamic>>[],
          )
          .catchError((e) {
            debugPrint('❌ BusinessProvider: Events fetch failed: $e');
            return <Map<String, dynamic>>[];
          }),
      repo
          .getInvoices(businessId)
          .timeout(
            const Duration(seconds: 10),
            onTimeout: () => <Map<String, dynamic>>[],
          )
          .catchError((e) {
            debugPrint('❌ BusinessProvider: Invoices fetch failed: $e');
            return <Map<String, dynamic>>[];
          }),
      repo
          .getMaterialInvoices(businessId)
          .timeout(
            const Duration(seconds: 10),
            onTimeout: () => <Map<String, dynamic>>[],
          )
          .catchError((e) {
            debugPrint('❌ BusinessProvider: Material Invoices fetch failed: $e');
            return <Map<String, dynamic>>[];
          }),
    ]);

    final leads = results[0] as List<Lead>;
    final employeesRaw = results[1] as List<Map<String, dynamic>>;
    final servicesRaw = results[2] as List<Map<String, dynamic>>;
    final clientsRaw = results[3] as List<Map<String, dynamic>>;
    final quotesRaw = results[4] as List<Map<String, dynamic>>;
    final reviewsRaw = results[5] as List<Map<String, dynamic>>;
    final eventsRaw = results[6] as List<Map<String, dynamic>>;
    final invoicesRaw = (results[7] as List<Map<String, dynamic>>?) ?? [];
    final materialInvoicesRaw = (results[8] as List<Map<String, dynamic>>?) ?? [];

    final clients = clientsRaw.map((c) {
      return c;
    }).toList();

    // Mapped Employees (Humans + Bots)
    final List<Map<String, dynamic>> employees = [];

    // 1. Add Greg (The AI) - Mocked or Fetched if we had a specific endpoint
    // Assuming Greg is always part of the system for now.
    // In future: await repo.getGreg(businessId);
    employees.add({
      'name': 'Greg',
      'role': 'Asistente IA',
      'type': 'bot',
      'status': 'Activo',
      'image':
          'assets/images/Greg_Card_M.png', // Corrected path to existing asset
      'is_greg': true,
      'id': -1, // Special ID for Greg
    });

    // 2. Add DB Employees
    for (var emp in employeesRaw) {
      final empImageRaw = emp['profile_image'] ?? emp['image'];
      String? image;
      if (empImageRaw != null) {
        String path = empImageRaw.toString();
        if (!path.startsWith('http') && !path.contains('/')) {
          path = '$businessId/$path';
        }
        // Assuming _resolveUrl is available, otherwise use direct logic
        image = path.startsWith('http')
            ? path
            : repo._resolveUrl(path, 'business') ?? path;
      }

      employees.add({
        ...emp,
        'name': emp['name'] ?? 'Empleado',
        'role': emp['role'] ?? 'Staff', // Use real role
        'type': emp['type'] ?? 'human',
        'status': emp['status'] ?? 'Activo',
        'image': image,
      });
    }

    final services = servicesRaw.map((s) {
      String? image;
      final rawProfileImage =
          s['profile_image'] ?? s['image'] ?? s['image_url'];

      if (rawProfileImage != null && rawProfileImage.toString().isNotEmpty) {
        String filename = rawProfileImage.toString();
        if (filename.startsWith('http')) {
          image = filename;
        } else if (!filename.contains('/')) {
          final serviceId = s['id'];
          filename = '$businessId/services/$serviceId/$filename';
          image = repo._resolveUrl(filename, 'business');
        } else {
          image = repo._resolveUrl(filename, 'business');
        }
      }

      // Check gallery fallback
      if (image == null || image.isEmpty) {
        final photos = s['photos'];
        if (photos is List && photos.isNotEmpty) {
          final firstPhoto = photos.first;
          if (firstPhoto is String) {
            image = firstPhoto.startsWith('http')
                ? firstPhoto
                : repo._resolveUrl(firstPhoto, 'business');
          } else if (firstPhoto is Map) {
            final url = firstPhoto['url'] ?? firstPhoto['image_url'];
            if (url != null) {
              image = url.toString().startsWith('http')
                  ? url.toString()
                  : repo._resolveUrl(url.toString(), 'business');
            }
          }
        }
      }

      final newS = Map<String, dynamic>.from(s);
      newS['image'] = image;
      newS['profile_image'] = image; // Sync for consistency
      // Calculate display price from cents
      final cents = s['price_cents'] ?? 0;
      newS['price'] = (cents / 100).toStringAsFixed(0);

      return newS;
    }).toList();

    // Map Quotes and resolve Client Images
    final quotes = quotesRaw.map((q) {
      final newQuote = Map<String, dynamic>.from(q);

      // Deep copy nested structures to modify safely
      if (newQuote['leads'] != null) {
        final newLeads = Map<String, dynamic>.from(newQuote['leads']);
        newQuote['leads'] = newLeads;

        if (newLeads['requests'] != null) {
          final newReq = Map<String, dynamic>.from(newLeads['requests']);
          newLeads['requests'] = newReq;

          if (newReq['client'] != null) {
            final newClient = Map<String, dynamic>.from(newReq['client']);
            newReq['client'] = newClient;

            // Resolve Image
            final rawImg =
                newClient['photo_id'] ??
                newClient['profile_url'] ??
                newClient['profile_image'];

            if (rawImg != null && rawImg.toString().isNotEmpty) {
              final resolved = repo._resolveUrl(rawImg.toString(), 'client');
              if (resolved != null) {
                newClient['profile_image'] =
                    resolved; // Update property used by Widget
                newClient['image'] = resolved; // Backup
              }
            }
          }
        }
      }
      return newQuote;
    }).toList();

    final totalEarningsCents = quotesRaw.fold<double>(0.0, (sum, quote) {
      final status = quote['status'];
      final paid = quote['paid'] == true;
      final amount =
          (quote['amountCents'] ?? quote['amount_cents'] ?? 0) as num;

      if (paid || status == 'paid' || status == 'completed') {
        return sum + amount;
      }
      return sum;
    });

    final monthEarnings = totalEarningsCents / 100.0;

    return BusinessDashboardData(
      totalRequests: leads.length,
      monthEarnings: monthEarnings,
      activityChart: [0, 0, 0, 0, 0, 0, 0],
      recentLeads: leads,
      employees: employees,
      services: services,
      clients: clients,
      quotes: quotes,
      invoices: invoicesRaw,
      materialInvoices: materialInvoicesRaw,
      reviews: reviewsRaw,
      events: eventsRaw,
      businessProfile: businessMap,
    );
  }

  void _subscribeToLeads(int businessId) {
    _leadsSubscription = _supabase
        .channel('public:leads:business:$businessId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'leads',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'business_id',
            value: businessId,
          ),
          callback: (payload) {
            debugPrint(
              'Realtime: Business Lead update -> Refreshing dashboard',
            );
            ref.invalidateSelf();
          },
        )
        .subscribe();
  }

  void _subscribeToEmployees(int businessId) {
    _employeesSubscription = _supabase
        .channel('public:employees:business:$businessId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'employees',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'business_id',
            value: businessId,
          ),
          callback: (payload) {
            debugPrint(
              'Realtime: Business Employees update -> Refreshing dashboard',
            );
            ref.invalidateSelf();
          },
        )
        .subscribe();
  }

  void _subscribeToEvents(int businessId) {
    _eventsSubscription = _supabase
        .channel('public:events:business:$businessId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'events',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'business_id',
            value: businessId,
          ),
          callback: (payload) {
            debugPrint(
              'Realtime: Business Events update -> Refreshing dashboard',
            );
            ref.invalidateSelf();
          },
        )
        .subscribe();
  }

  Future<Map<String, dynamic>?> createQuote(Map<String, dynamic> data) async {
    final success = await _repository?.createQuote(data);
    if (success != null) {
      ref.invalidateSelf();
      return success;
    }
    return null;
  }

  Future<Map<String, dynamic>?> updateQuote(
    int id,
    Map<String, dynamic> data,
  ) async {
    final success = await _repository?.updateQuote(id, data);
    if (success != null) {
      ref.invalidateSelf();
      return success;
    }
    return null;
  }

  Future<Map<String, dynamic>?> getFullQuote(int quoteId) async {
    return _repository?.getFullQuote(quoteId);
  }

  Future<bool> deleteQuote(int id) async {
    final success = await _repository?.deleteQuote(id);
    if (success == true) {
      ref.invalidateSelf();
      return true;
    }
    return false;
  }

  // --- Resources Wrappers ---
  Future<Map<String, dynamic>?> createResource(
    Map<String, dynamic> data,
  ) async {
    final res = await _repository?.createResource(data);
    if (res != null) {
      ref.invalidateSelf();
      return res;
    }
    return null;
  }

  Future<Map<String, dynamic>?> updateResource(
    int id,
    Map<String, dynamic> data,
  ) async {
    final res = await _repository?.updateResource(id, data);
    if (res != null) {
      ref.invalidateSelf();
      return res;
    }
    return null;
  }

  Future<bool> deleteResource(int id) async {
    final success = await _repository?.deleteResource(id);
    if (success == true) {
      ref.invalidateSelf();
      return true;
    }
    return false;
  }

  Future<bool> updateBusinessProfile(Map<String, dynamic> data) async {
    final currentState = state.value;

    int? businessId;
    final stateBusinessId = currentState?.businessProfile?['id'];
    if (stateBusinessId is int) {
      businessId = stateBusinessId;
    } else if (stateBusinessId is num) {
      businessId = stateBusinessId.toInt();
    } else if (stateBusinessId is String) {
      businessId = int.tryParse(stateBusinessId);
    }

    businessId ??= ref.read(activeBusinessProvider)?.id;
    if (businessId == null) return false;

    final normalized = Map<String, dynamic>.from(data)
      ..removeWhere((_, v) => v == null);

    if (normalized['phone'] != null && normalized['contact_phone'] == null) {
      normalized['contact_phone'] = normalized['phone'];
    }
    if (normalized['email'] != null && normalized['contact_email'] == null) {
      normalized['contact_email'] = normalized['email'];
    }

    // The REST API expects list fields (e.g. images) as JSON-encoded strings.
    final apiPayload = Map<String, dynamic>.from(normalized);
    if (apiPayload['images'] is List) {
      apiPayload['images'] = jsonEncode(apiPayload['images']);
    }

    Map<String, dynamic>? updated = await _repository?.updateBusiness(
      businessId,
      apiPayload,
    );

    if (updated == null) {
      try {
        updated = await _updateBusinessDbAdaptive(businessId, normalized);
      } catch (e) {
        debugPrint('❌ Fallback DB updateBusinessProfile failed: $e');
      }
    }

    if (updated == null) return false;

    final previous = currentState ?? BusinessDashboardData.empty();
    final mergedBusinessProfile = {...?previous.businessProfile, ...updated};

    state = AsyncValue.data(
      BusinessDashboardData(
        totalRequests: previous.totalRequests,
        monthEarnings: previous.monthEarnings,
        activityChart: previous.activityChart,
        recentLeads: previous.recentLeads,
        employees: previous.employees,
        services: previous.services,
        clients: previous.clients,
        quotes: previous.quotes,
        invoices: previous.invoices,
        reviews: previous.reviews,
        events: previous.events,
        businessProfile: mergedBusinessProfile,
      ),
    );

    final activeBusiness = ref.read(activeBusinessProvider);
    if (activeBusiness != null && activeBusiness.id == businessId) {
      ref
          .read(activeAccountProvider.notifier)
          .selectBusiness(
            BusinessDataMini(
              id: businessId,
              name: (mergedBusinessProfile['name'] ?? activeBusiness.name)
                  .toString(),
              profileImage:
                  (mergedBusinessProfile['profile_image'] ??
                          activeBusiness.profileImage)
                      ?.toString(),
            ),
          );
    }

    ref.invalidate(profileProvider);
    ref.invalidate(accountsProvider);
    ref.invalidateSelf();
    return true;
  }

  Future<Map<String, dynamic>?> createBusiness(
    Map<String, dynamic> data,
  ) async {
    final BusinessRepository repo =
        _repository ?? ref.read(businessRepositoryProvider);
    final result = await repo.createBusiness(data);
    if (result != null) {
      ref.invalidateSelf();
      return result;
    }
    return null;
  }

  // --- Services Wrappers ---
  Future<Map<String, dynamic>?> createService(
    Map<String, dynamic> data, {
    http.MultipartFile? profileImage,
    List<http.MultipartFile>? images,
  }) async {
    final res = await _repository?.createService(
      data,
      profileImage: profileImage,
      images: images,
    );
    if (res != null) {
      ref.invalidateSelf();
      return res;
    }
    return null;
  }

  Future<Map<String, dynamic>?> updateService(
    int id,
    Map<String, dynamic> data, {
    http.MultipartFile? profileImage,
    List<http.MultipartFile>? images,
  }) async {
    final res = await _repository?.updateService(
      id,
      data,
      profileImage: profileImage,
      images: images,
    );
    if (res != null) {
      ref.invalidateSelf();
      return res;
    }
    return null;
  }

  Future<bool> deleteService(int id) async {
    final success = await _repository?.deleteService(id);
    if (success == true) {
      ref.invalidateSelf();
      return true;
    }
    return false;
  }

  Future<bool> updateLeadStatus(int leadId, String status) async {
    final success = await _repository?.updateLeadStatus(leadId, status);
    if (success == true) {
      ref.invalidateSelf();
      return true;
    }
    return false;
  }

  Future<bool> updateLeadField(int leadId, Map<String, dynamic> fields) async {
    final success = await _repository?.updateLeadField(leadId, fields);
    if (success == true) {
      ref.invalidateSelf();
      return true;
    }
    return false;
  }

  Future<Map<String, dynamic>?> createLead(Map<String, dynamic> data) async {
    final res = await _repository?.createLead(data);
    if (res != null) {
      ref.invalidateSelf();
      return res;
    }
    return null;
  }

  Future<Map<String, dynamic>?> quickInvoiceLead({
    required int leadId,
    required double amount,
    String? description,
    String? dueDate,
    String currency = 'CAD',
  }) async {
    final res = await _repository?.quickInvoiceLead(
      leadId: leadId,
      amount: amount,
      description: description,
      dueDate: dueDate,
      currency: currency,
    );
    if (res != null) ref.invalidateSelf();
    return res;
  }

  Future<Map<String, dynamic>?> getLeadById(int leadId) async {
    return _repository?.getLeadById(leadId);
  }

  /// Returns null on success, or the error message on failure.
  Future<String?> deleteLead(int leadId) async {
    final error = await _repository?.deleteLead(leadId);
    if (error == null) {
      ref.invalidateSelf();
      return null;
    }
    return error;
  }

  Future<bool> completeLead(int leadId) async {
    final success = await _repository?.completeLead(leadId);
    if (success == true) {
      ref.invalidateSelf();
      return true;
    }
    return false;
  }
}

// Lightweight Provider for fetching Business Name only
final myBusinessNameProvider = Provider<String?>((ref) {
  return ref.watch(activeBusinessProvider)?.name;
});

// View State for Sales Tab
final selectedSalesViewProvider = StateProvider<String>((ref) => 'invoices');
