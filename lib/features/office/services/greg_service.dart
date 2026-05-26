import 'package:flutter/foundation.dart';
import 'dart:convert';
import '../../../core/models/greg_model.dart';
import '../../../core/network/api_client.dart';
import '../models/proactive_suggestion_model.dart';

class GregService {
  static const _debug = true;
  final ApiClient _apiService;

  GregService(this._apiService);

  void _log(String msg) {
    if (_debug) debugPrint('[GregService] $msg');
  }

  // Fetch Greg configuration for a specific business.
  // If the business doesn't have a Greg yet, one is created automatically.
  Future<GregModel?> getGregByBusinessId(int businessId) async {
    try {
      _log('GET Greg for business $businessId');
      final response = await _apiService.get('/greg?business_id=$businessId');

      _log('GET Greg response: $response');

      if (response != null &&
          response['success'] == true &&
          response['data'] != null) {
        final model = GregModel.fromJson(response['data']);
        return model.copyWith(businessId: businessId);
      }

      // No Greg exists for this business — create one
      _log('No Greg found, creating one...');
      return await createGreg(businessId);
    } catch (e) {
      _log('Error fetching Greg: $e');
      return null;
    }
  }

  // Create a default Greg for a business
  Future<GregModel?> createGreg(int businessId) async {
    try {
      _log('POST create Greg for business $businessId');
      final response = await _apiService.postForm(
        '/greg',
        fields: {'business_id': businessId.toString()},
      );

      if (response != null &&
          response['success'] == true &&
          response['data'] != null) {
        _log('Greg created for business $businessId');
        final model = GregModel.fromJson(response['data']);
        return model.copyWith(businessId: businessId);
      }
      _log('Create Greg response unsuccessful');
      return null;
    } catch (e) {
      _log('Error creating Greg: $e');
      return null;
    }
  }

  Future<void> updateGreg(GregModel greg) async {
    _log('Updating Greg settings for business ${greg.businessId}');
    try {
      final fields = <String, dynamic>{
        'business_id': greg.businessId.toString(),
        'instructions': greg.instructions ?? '',
        'notifications': greg.notifications.toString(),
        // Interactive UI config — backend parses the JSON arrays in
        // greg_routes.py:update_greg and validates the mode against
        // {aggressive, balanced, text_only}. We always send all three so
        // the user can flip modes without the previous values getting
        // accidentally cleared.
        'interactive_ui_mode': greg.interactiveUiMode,
        'default_quick_replies': jsonEncode(greg.defaultQuickReplies),
        'agent_handoff_cards': jsonEncode(greg.agentHandoffCards),
        // Per-workflow toggles. Backend coerces these via bool(form_value);
        // sending the literal strings "true"/"false" works because FastAPI
        // resolves Optional[bool] = Form(None) by parsing those strings.
        'enable_bookings_flow': greg.enableBookingsFlow.toString(),
        'enable_invoices_flow': greg.enableInvoicesFlow.toString(),
        'enable_qualifying_flow': greg.enableQualifyingFlow.toString(),
        // Per-business string overrides for workflow copy. Backend
        // parses this with json.loads + isinstance(dict) check.
        'workflow_copy': jsonEncode(greg.workflowCopy),
      };

      final response = await _apiService.putForm(
        '/greg',
        fields: fields,
      );
      _log('Update response: $response');
      _log('Greg settings updated successfully');
    } catch (e) {
      _log('Error updating Greg via API: $e');
      rethrow;
    }
  }

  // Subscribe to Greg
  Future<Map<String, dynamic>> subscribeGreg({
    required int businessId,
    required String planType,
    required int paymentMethodId,
  }) async {
    try {
      _log('Subscribe Greg for business $businessId ($planType)');
      final response = await _apiService.postForm(
        '/payments/subscribe/greg',
        fields: {
          'business_id': businessId.toString(),
          'plan_type': planType,
          'payment_method_id': paymentMethodId.toString(),
        },
      );

      if (response != null && response['success'] == true) {
        _log('Subscription successful');
        return {'success': true, 'data': response['data']};
      }
      return {
        'success': false,
        'error': response?['error'] ?? 'Subscription failed',
      };
    } catch (e) {
      _log('Error subscribing: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  // Activate Greg (Atomic endpoint)
  Future<GregModel?> activateGreg(int businessId) async {
    _log('ACTIVATE Greg for business $businessId');
    try {
      final response = await _apiService.put(
        '/employees/greg/business/$businessId/activate',
        body: {},
      );

      if (response != null &&
          response['success'] == true &&
          response['data'] != null) {
        return GregModel.fromJson(
          response['data'],
        ).copyWith(businessId: businessId);
      }
      return null;
    } catch (e) {
      _log('Error activating Greg: $e');
      rethrow;
    }
  }

  // Deactivate Greg (Atomic endpoint)
  Future<GregModel?> deactivateGreg(int businessId) async {
    _log('DEACTIVATE Greg for business $businessId');
    try {
      final response = await _apiService.put(
        '/employees/greg/business/$businessId/deactivate',
        body: {},
      );

      if (response != null &&
          response['success'] == true &&
          response['data'] != null) {
        return GregModel.fromJson(
          response['data'],
        ).copyWith(businessId: businessId);
      }
      return null;
    } catch (e) {
      _log('Error deactivating Greg: $e');
      rethrow;
    }
  }

  // Send a test message to Greg and get a response
  Future<Map<String, dynamic>?> sendGregTest({
    required String content,
    required String contentType,
    required String sessionId,
    required int businessId,
  }) async {
    _log('POST /greg/greg-test session=$sessionId');
    try {
      final response = await _apiService.post(
        '/greg/greg-test',
        body: {
          'content': content,
          'content_type': contentType,
          'session_id': sessionId,
          'business_id': businessId,
          'client_id': null,
          'obo_business_id': null,
        },
      );

      if (response != null && response['success'] == true) {
        return response['data'];
      }
      return null;
    } catch (e) {
      _log('Error in greg_test: $e');
      rethrow;
    }
  }

  // Activate Subscription (Stripe Checkout)
  Future<String?> activateSubscription({required int businessId}) async {
    _log('ACTIVATE SUBSCRIPTION for business $businessId');
    try {
      final body = {'business_id': businessId, 'type': 'greg'};

      _log('Sending Stripe Checkout Request: $body');

      final response = await _apiService.post(
        '/api/stripe/checkout',
        body: body,
      );

      _log('Stripe Response: $response');

      if (response != null &&
          response['success'] == true &&
          response['data'] != null) {
        final url = response['data']['redirect_url'];
        _log('Redirect URL found: $url');
        return url;
      }
      _log('No redirect URL in response');
      return null;
    } catch (e) {
      _log('Error activating subscription: $e');
      rethrow;
    }
  }

  // Cancel Subscription
  Future<Map<String, dynamic>> cancelSubscription({
    required int businessId,
  }) async {
    _log('CANCEL SUBSCRIPTION for business $businessId');
    try {
      final response = await _apiService.postForm(
        '/greg/cancel-subscription',
        fields: {'business_id': businessId.toString()},
      );

      _log('Cancel Response: $response');

      if (response != null && response['success'] == true) {
        return {'success': true};
      }
      return {
        'success': false,
        'error': response?['error'] ?? 'Subscription cancellation failed',
      };
    } catch (e) {
      _log('Error cancelling subscription: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  // Fetch proactive suggestions from Greg
  Future<List<ProactiveSuggestion>> getSuggestions(int businessId) async {
    try {
      _log('Fetching suggestions for $businessId');
      final response = await _apiService.get(
        '/employees/greg/business/$businessId/suggestions',
      );

      if (response != null && response['success'] == true) {
        final List data = response['data'] ?? [];
        return data.map((json) => ProactiveSuggestion.fromJson(json)).toList();
      }
      return [];
    } catch (e) {
      _log('Error fetching suggestions: $e');
      return [];
    }
  }

  // Apply a proactive suggestion
  Future<bool> applySuggestion(int businessId, String suggestionId) async {
    try {
      _log('Applying suggestion $suggestionId');
      final response = await _apiService.post(
        '/employees/greg/business/$businessId/suggestions/$suggestionId/apply',
        body: {},
      );

      return response != null && response['success'] == true;
    } catch (e) {
      _log('Error applying suggestion: $e');
      return false;
    }
  }

  // Resume a cancelled subscription
  Future<Map<String, dynamic>> resumeSubscription({
    required int businessId,
  }) async {
    _log('RESUME SUBSCRIPTION for greg (business $businessId)');
    try {
      final response = await _apiService.postForm(
        '/payments/subscriptions/resume/greg',
        fields: {'business_id': businessId.toString()},
      );

      if (response != null && response['success'] == true) {
        _log('Subscription resumed successfully');
        return {'success': true, 'data': response['data']};
      }
      return {'success': false, 'error': response?['error'] ?? 'Resume failed'};
    } catch (e) {
      _log('Error resuming subscription: $e');
      return {'success': false, 'error': e.toString()};
    }
  }
}
