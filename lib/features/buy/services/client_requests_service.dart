import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/network/api_client.dart';
import '../models/service_request_model.dart';

final clientRequestsServiceProvider = Provider<ClientRequestsService>((ref) {
  final apiService = ref.watch(apiClientProvider);
  return ClientRequestsService(apiService);
});

class ClientRequestsService {
  final ApiClient _apiService;

  ClientRequestsService(this._apiService);

  Future<List<ServiceRequest>> fetchClientRequests(
    int? clientId, {
    int? oboBusinessId,
  }) async {
    if (clientId == null) return [];

    try {
      final response = await _apiService.get(
        '/requests/all',
        queryParameters: {
          'client_id': clientId,
          if (oboBusinessId != null) 'obo_business_id': oboBusinessId,
        },
      );
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is List) {
          return data.map((e) => ServiceRequest.fromJson(e)).toList();
        }
      }
    } catch (e) {
      if (e.toString().contains('404')) return [];
      debugPrint('Error fetching client requests: $e');
    }
    return [];
  }

  /// Fetches all quotes for a client via GET /quotes/client/{client_id}.
  /// Returns parsed [Quote] objects with requestId populated from lead data.
  Future<List<Quote>> fetchClientQuotes(int clientId) async {
    try {
      final response = await _apiService.get('/quotes/client/$clientId');
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is List) {
          final quotes = <Quote>[];
          for (final item in data) {
            if (item is! Map) continue;
            final map = Map<String, dynamic>.from(item);
            // The lead info may be nested under 'leads' or 'lead'
            final leadRaw = map['leads'] ?? map['lead'] ?? {};
            final lead = leadRaw is Map
                ? Map<String, dynamic>.from(leadRaw)
                : <String, dynamic>{};
            quotes.add(Quote.fromJson(map, lead));
          }
          return quotes;
        }
      }
    } catch (e) {
      debugPrint('Error fetching client quotes: $e');
    }
    return [];
  }

  /// Fetches all quotes for a business on the buy side via
  /// GET /quotes/business/{business_id}?side=buy.
  Future<List<Quote>> fetchBusinessQuotesBuySide(int businessId) async {
    try {
      final response = await _apiService.get(
        '/quotes/business/$businessId',
        queryParameters: {'side': 'buy'},
      );
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is List) {
          final quotes = <Quote>[];
          for (final item in data) {
            if (item is! Map) continue;
            final map = Map<String, dynamic>.from(item);
            final leadRaw = map['leads'] ?? map['lead'] ?? {};
            final lead = leadRaw is Map
                ? Map<String, dynamic>.from(leadRaw)
                : <String, dynamic>{};
            quotes.add(Quote.fromJson(map, lead));
          }
          return quotes;
        }
      }
    } catch (e) {
      debugPrint('Error fetching business quotes (buy side): $e');
    }
    return [];
  }

  Future<bool> acceptProposal(int quoteId) async {
    try {
      final body = {'quote_id': quoteId};
      debugPrint('📤 Accept quote payload: $body');
      final response = await _apiService.post('/quotes/accept', body: body);
      debugPrint('📥 Accept quote response: $response');
      return response != null && response['success'] == true;
    } catch (e) {
      debugPrint('Error accepting proposal: $e');
      return false;
    }
  }

  Future<bool> declineProposal(int quoteId) async {
    try {
      final body = {'quote_id': quoteId};
      debugPrint('📤 Decline quote payload: $body');
      final response = await _apiService.post('/quotes/decline', body: body);
      debugPrint('📥 Decline quote response: $response');
      return response != null && response['success'] == true;
    } catch (e) {
      debugPrint('Error declining proposal: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchQuotesForRequest(
    int requestId,
    int businessId,
  ) async {
    try {
      final response = await _apiService.get(
        '/quotes/request/$requestId',
        queryParameters: {'business_id': businessId},
      );
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is List) {
          return data
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      }
    } catch (e) {
      debugPrint('Error fetching quotes for request: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> fetchFullQuote(int quoteId) async {
    try {
      final response = await _apiService.get('/quotes/full/$quoteId');
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is Map<String, dynamic>) return data;
        if (data is Map) return Map<String, dynamic>.from(data);
      }
      return null;
    } catch (e) {
      debugPrint('Error fetching full quote: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> fetchAcceptedQuoteForRequestId(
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

  Future<Map<String, dynamic>?> fetchAcceptedQuoteForLeadId(int leadId) async {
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

  Future<ServiceRequest?> fetchRequestDetails(int requestId) async {
    try {
      final response = await _apiService.get(
        '/requests/client/full/$requestId',
      );
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is Map<String, dynamic>) {
          return ServiceRequest.fromJson(data);
        }
        if (data is Map) {
          return ServiceRequest.fromJson(Map<String, dynamic>.from(data));
        }
      }
      // If API returns success: false, we might want to fallback too?
      // Assuming API service throws on error or we handle it here.
      // Current implementation returns null on failure.
      // Let's fallback if return is null?
      // For now, only fallback on exception as per pattern.
      return null;
    } catch (e) {
      debugPrint('Error fetching request details: $e');

      // Fallback: Direct DB Query
      try {
        final supabase = Supabase.instance.client;
        // Using 'quote' singular relation based on error hint
        final response = await supabase
            .from('requests')
            .select(
              '*, client:client(*), leads:leads(*, business:business(*), quote:quote(*))',
            )
            .eq('id', requestId)
            .maybeSingle();

        if (response != null) {
          final data = Map<String, dynamic>.from(response);

          if (data['client'] != null) {
            final client = data['client'];
            data['client_name'] =
                '${client['first_name'] ?? ''} ${client['last_name'] ?? ''}'
                    .trim();
            // Mock industry if not in DB
            data['client_industry'] = 'General';
          }

          return ServiceRequest.fromJson(data);
        }
      } catch (dbError) {
        debugPrint('DB Fallback Error fetching request details: $dbError');
      }
      return null;
    }
  }

  /// Crea un request y devuelve `(ok, errorMessage)`. Si `ok = false`,
  /// `errorMessage` trae el detalle del backend o el motivo del fallo de
  /// red, para que la UI lo muestre en vez de un genérico "no se pudo".
  Future<(bool, String?)> createRequest(
    Map<String, dynamic> body, {
    List<http.MultipartFile>? files,
  }) async {
    try {
      final response = await _apiService.postForm(
        '/requests/create',
        fields: body,
        files: files,
      );
      if (response != null && response['success'] == true) {
        return (true, null);
      }
      final err = (response is Map ? response['error'] : null)?.toString();
      return (false, err ?? 'Respuesta inesperada del servidor.');
    } catch (e) {
      debugPrint('Error creating request: $e');
      return (false, e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<bool> updateRequest(int requestId, Map<String, dynamic> body) async {
    try {
      final response = await _apiService.putForm(
        '/requests/$requestId',
        fields: body,
      );
      return response != null && response['success'] == true;
    } catch (e) {
      debugPrint('Error updating request: $e');
      return false;
    }
  }

  Future<bool> deleteRequest(int requestId) async {
    try {
      final response = await _apiService.delete('/requests/$requestId');
      return response != null && response['success'] == true;
    } catch (e) {
      debugPrint('Error deleting request: $e');
      return false;
    }
  }

  Future<bool> completeRequest(int requestId) async {
    try {
      final response = await _apiService.put('/requests/$requestId/complete');
      return response != null && response['success'] == true;
    } catch (e) {
      debugPrint('Error completing request: $e');
      return false;
    }
  }
}
