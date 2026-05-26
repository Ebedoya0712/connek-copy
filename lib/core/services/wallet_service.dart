// ─── Wallet Service ──────────────────────────────────────────────────────────
//
// HTTP layer for all payment-related endpoints. This is the ONLY place in the
// app that calls /payments/* routes. No other service or provider should
// duplicate these calls.
//
// Key endpoints:
//   GET  /payments/balance?client_id=X
//   GET  /payments/transactions/client/X
//   GET  /payments/methods?client_id=X&business_id=Y  (business_id optional)
//   POST /payments/payment-default
//   POST /payments/payment-setup
//   POST /payments/charge
//   POST /payments/deposit
//   POST /payments/transfer
//   DELETE /payments/methods
//
// IMPORTANT: When calling getPaymentMethods(), always pass business_id if
// the user has an active business account. The backend scopes results by
// business context when business_id is provided.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:connek_frontend/core/network/api_client.dart';

final walletServiceProvider = Provider<WalletService>((ref) {
  final apiService = ref.watch(apiClientProvider);
  return WalletService(apiService);
});

class WalletService {
  static const _debug = true;
  final ApiClient _apiService;

  WalletService(this._apiService);

  void _log(String msg) {
    if (_debug) debugPrint('[WalletService] $msg');
  }

  Future<String> createStripeCustomer({
    required String name,
    required String email,
  }) async {
    final response = await _apiService.post(
      '/clients/stripe-customer',
      body: {'name': name, 'email': email},
    );

    if (response['success'] == true && response['data'] != null) {
      final customerId = response['data']['customer_id']?.toString();
      if (customerId != null && customerId.isNotEmpty) return customerId;
    }

    throw Exception(response['error'] ?? 'Could not create Stripe customer');
  }

  Future<void> updateClientStripeId({
    required int clientId,
    required String stripeCustomerId,
  }) async {
    final response = await _apiService.put(
      '/clients/$clientId',
      body: {'id': clientId, 'stripe_id': stripeCustomerId},
    );

    if (response['success'] == true) return;
    throw Exception(response['error'] ?? 'Could not update client stripe_id');
  }

  // Get Balance
  Future<Map<String, dynamic>> getBalance({
    required int clientId,
    int? businessId,
  }) async {
    try {
      var url = '/payments/balance?client_id=$clientId';
      if (businessId != null) url += '&business_id=$businessId';
      final response = await _apiService.get(url);
      if (response != null && response['data'] != null) {
        final data = Map<String, dynamic>.from(response['data'] as Map);
        final cents = data['total_balance'] ?? data['balance'] ?? 0;
        final currency = data['currency'] ?? 'USD';
        _log('Balance: $cents cents ($currency)');
        return data;
      }
      _log('Balance: no data returned');
    } catch (e) {
      _log('Balance ERROR: $e');
    }
    return {'balance': 0, 'currency': 'USD'};
  }

  // Get Transactions
  Future<List<dynamic>> getTransactions({
    required int clientId,
    int? businessId,
  }) async {
    try {
      final url = businessId != null
          ? '/payments/transactions/business/$businessId?client_id=$clientId'
          : '/payments/transactions/client/$clientId';
      final response = await _apiService.get(url);
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is List) {
          _log('Transactions: ${data.length} found');
          return data;
        }
      }
      _log('Transactions: none');
    } catch (e) {
      _log('Transactions ERROR: $e');
    }
    return [];
  }

  // Get Payment Methods
  Future<List<dynamic>> getPaymentMethods({
    required int clientId,
    int? businessId,
  }) async {
    try {
      var url = '/payments/methods?client_id=$clientId';
      if (businessId != null) url += '&business_id=$businessId';
      final response = await _apiService.get(url);
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is List) {
          for (final m in data) {
            final brand = m['brand'] ?? '?';
            final last4 = m['last4'] ?? '????';
            final isDefault = m['default_method'] == true ? ' (default)' : '';
            _log('  Card: $brand •••• $last4$isDefault');
          }
          _log('Payment Methods: ${data.length} found');
          return data;
        }
      }
      _log('Payment Methods: none');
    } catch (e) {
      _log('Payment Methods ERROR: $e');
    }
    return [];
  }

  Future<void> setDefaultPaymentMethod({
    required int clientId,
    required String paymentMethodStripeId,
    int? businessId,
  }) async {
    final response = await _apiService.post(
      '/payments/payment-default',
      body: {
        'payment_method_id': paymentMethodStripeId,
        'client_id': clientId,
        'business_id': businessId,
      },
    );

    if (response['success'] == true) return;
    throw Exception(
      response['error'] ?? 'Could not set default payment method',
    );
  }

  Future<void> deletePaymentMethod({
    required int clientId,
    required String paymentMethodStripeId,
    int? businessId,
  }) async {
    final response = await _apiService.delete(
      '/payments/methods',
      body: {
        'payment_method_stripe_id': paymentMethodStripeId,
        'client_id': clientId,
        'business_id': businessId,
      },
    );

    if (response['success'] == true) return;
    throw Exception(response['error'] ?? 'Could not delete payment method');
  }

  Future<dynamic> syncPaymentMethods({
    required int clientId,
    int? businessId,
  }) async {
    final response = await _apiService.get(
      '/payments/methods/sync',
      queryParameters: {'client_id': clientId, 'business_id': businessId},
    );

    if (response['success'] == true) return response['data'];
    throw Exception(response['error'] ?? 'Could not sync payment methods');
  }

  // Deposit
  Future<Map<String, dynamic>> deposit({
    required int clientId,
    int? businessId,
    required int amountCents,
    required int paymentMethodId,
  }) async {
    _log('💰 deposit(amount=$amountCents cents, method=$paymentMethodId, client=$clientId, biz=$businessId)');
    final response = await _apiService.post(
      '/payments/deposit',
      body: {
        'client_id': clientId,
        'business_id': businessId,  // puede ser null, pero el backend lo requiere
        'amount_cents': amountCents,
        'category': 'deposit',
        'payment_method_id': paymentMethodId,
      },
    );
    if (response == null) {
      _log('💰 deposit response was null');
      throw Exception('No response from server');
    }
    if (response['success'] != true) {
      final err = response['error']?.toString() ?? 'Deposit failed';
      _log('💰 deposit FAILED: $err');
      throw Exception(err);
    }
    _log('💰 deposit OK');
    return (response['data'] as Map<String, dynamic>?) ?? <String, dynamic>{};
  }

  // Withdraw
  Future<Map<String, dynamic>> withdraw({
    required int clientId,
    int? businessId,
    required int amountCents,
    required int paymentMethodId,
  }) async {
    _log('💸 withdraw(amount=$amountCents cents, method=$paymentMethodId)');
    final response = await _apiService.post(
      '/payments/deposit',
      body: {
        'client_id': clientId,
        'business_id': businessId,  // backend lo requiere (puede ser null)
        'amount_cents': amountCents,
        'category': 'withdrawal',
        'payment_method_id': paymentMethodId,
      },
    );

    if (response == null) throw Exception('No response from server');
    if (response['success'] == true && response['data'] != null) {
      return response['data'] as Map<String, dynamic>;
    }
    throw Exception(response['error'] ?? 'Withdrawal not available');
  }

  // Setup Payment Method (Get URL)
  Future<String> getPaymentSetupUrl({
    required int clientId,
    required String stripeCustomerId,
    int? businessId,
  }) async {
    final response = await _apiService.post(
      '/payments/payment-setup',
      body: {
        'client_id': clientId,
        'customer_id': stripeCustomerId,
        'business_id': businessId,
      },
    );
    // Defensive parse: the backend can respond with {success:false, error:...}
    // when Stripe is misconfigured for this business. The previous code did
    // `response['data']['url']` blindly, which raises a cryptic
    // `NoSuchMethodError: '[]' on null` (because response['data'] was null)
    // and the snackbar then surfaced "Error: NoSuchMethodError" without
    // any clue what went wrong.
    if (response is! Map) {
      throw Exception('Respuesta de pago inválida del servidor');
    }
    if (response['success'] == false) {
      throw Exception(response['error']?.toString()
          ?? 'No se pudo iniciar la configuración del método de pago');
    }
    final data = response['data'];
    final url = (data is Map) ? data['url']?.toString() : null;
    if (url == null || url.isEmpty) {
      throw Exception('El servidor no devolvió la URL de Stripe');
    }
    return url;
  }

  Future<int> chargePurchase({
    required int clientId,
    required int businessId,
    required int amountCents,
    int? paymentMethodId,
    String? paymentMethodStripeId,
    int? serviceId,
    int? bookingId,
    int? oboBusinessId,
    required String description,
  }) async {
    final response = await _apiService.post(
      '/payments/charge',
      body: {
        'client_id': clientId,
        'business_id': businessId,
        if (oboBusinessId != null) 'obo_business_id': oboBusinessId,
        'service_id': serviceId,
        'booking_id': bookingId,
        'amount_cents': amountCents,
        if (paymentMethodId != null) 'payment_method_id': paymentMethodId,
        if (paymentMethodStripeId != null)
          'payment_method_stripe_id': paymentMethodStripeId,
        'description': description,
      },
    );

    if (response['success'] == true && response['data'] != null) {
      return (response['data']['transaction_id'] as num).toInt();
    }

    throw Exception(response['error'] ?? 'Payment failed');
  }

  Future<int> transferInternal({
    required int senderClientId,
    required int receiverClientId,
    required int amountCents,
    String? description,
  }) async {
    final response = await _apiService.post(
      '/payments/transfer',
      body: {
        'sender_client_id': senderClientId,
        'receiver_client_id': receiverClientId,
        'amount_cents': amountCents,
        'description': description,
      },
    );

    if (response['success'] == true && response['data'] != null) {
      return (response['data']['transaction_id'] as num).toInt();
    }

    throw Exception(response['error'] ?? 'Transfer failed');
  }
}
