// ─── Wallet Provider ─────────────────────────────────────────────────────────
//
// Central wallet state. Manages balance, transactions, coupons, payment methods.
//
// Uses [clientIdProvider] and [businessIdProvider] from accounts_provider.dart.
// - client_id always comes from clientIdProvider.
// - business_id comes from businessIdProvider (null = client-only mode).
//   When available, passed to ALL payment API calls.
//
// Auto-rebuilds when clientIdProvider or businessIdProvider change
// (e.g. account switch via selectBusiness/selectClient).
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/core/services/wallet_service.dart';
import 'package:connek_frontend/features/auth/providers/accounts_provider.dart';

// --- Models ---

class CouponModel {
  final String code;
  final String discount;
  final String description;

  const CouponModel({
    required this.code,
    required this.discount,
    required this.description,
  });
}

class TransactionModel {
  final String id;
  final String title;
  final DateTime date;
  final double amount;
  final String type; // 'payment', 'refund', 'deposit', 'withdrawal'
  final String status;

  const TransactionModel({
    required this.id,
    required this.title,
    required this.date,
    required this.amount,
    required this.type,
    required this.status,
  });
}

class WalletState {
  final double balance;
  final List<TransactionModel> transactions;
  final List<CouponModel> coupons;
  final List<Map<String, dynamic>> paymentMethods;
  final bool isLoading;

  const WalletState({
    this.balance = 0.0,
    this.transactions = const [],
    this.coupons = const [],
    this.paymentMethods = const [],
    this.isLoading = false,
  });

  WalletState copyWith({
    double? balance,
    List<TransactionModel>? transactions,
    List<CouponModel>? coupons,
    List<Map<String, dynamic>>? paymentMethods,
    bool? isLoading,
  }) {
    return WalletState(
      balance: balance ?? this.balance,
      transactions: transactions ?? this.transactions,
      coupons: coupons ?? this.coupons,
      paymentMethods: paymentMethods ?? this.paymentMethods,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

// --- Helpers ---

// Helpers are now methods inside WalletNotifier (they need notifier's ref).

// --- Notifier ---

class WalletNotifier extends AsyncNotifier<WalletState> {
  static const _debug = true;
  RealtimeChannel? _txChannel;

  void _log(String msg) {
    if (_debug) debugPrint('[WalletNotifier] $msg');
  }

  /// Suscribe a cambios en tiempo real de las transacciones del cliente.
  /// Cuando llega un INSERT, invalida el provider → re-fetch balance + lista.
  /// Esto hace que el saldo se actualice en vivo sin que el usuario haga nada.
  void _subscribeRealtime(int clientId) {
    _txChannel?.unsubscribe();
    try {
      _txChannel = Supabase.instance.client
          .channel('public:transactions:client_id=eq.$clientId')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'transactions',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'client_id',
              value: clientId,
            ),
            callback: (payload) {
              _log('💸 Realtime tx event — refreshing wallet');
              ref.invalidateSelf();
            },
          )
          .subscribe();
    } catch (e) {
      _log('Realtime subscribe error: $e');
    }
  }

  @override
  FutureOr<WalletState> build() async {
    final service = ref.read(walletServiceProvider);

    final clientId = ref.watch(clientIdProvider);
    final businessId = ref.watch(businessIdProvider);

    _log('build() clientId=$clientId, businessId=$businessId');

    if (clientId == null) {
      _log('clientId is null — returning loading state');
      return const WalletState(isLoading: true);
    }

    // Suscribir a Realtime la primera vez (o cuando cambia el clientId)
    _subscribeRealtime(clientId);
    ref.onDispose(() {
      _txChannel?.unsubscribe();
      _txChannel = null;
    });

    // Parallel fetch
    final results = await Future.wait([
      service.getBalance(clientId: clientId, businessId: businessId),
      service.getTransactions(clientId: clientId, businessId: businessId),
      service.getPaymentMethods(clientId: clientId, businessId: businessId),
    ]);

    final balanceData = results[0] as Map<String, dynamic>?;
    final transactionsData = results[1] as List<dynamic>;
    final methodsData = results[2] as List<dynamic>;

    // Parse balance
    double balance = 0.0;
    if (balanceData != null && balanceData.containsKey('total_balance')) {
      balance = (balanceData['total_balance'] as num).toDouble() / 100;
    }

    // Parse transactions
    // Will need to fix this
    final backendTransactions = transactionsData
        .map(
          (t) => TransactionModel(
            id: t['id'].toString(),
            title: t['description'] ?? 'Transaction',
            date: DateTime.parse(t['created_at']),
            amount: (t['amount_cents'] as num).toDouble() / 100,
            type: t['category'] ?? 'payment',
            status: 'Successful',
          ),
        )
        .toList();

    // Coupons (mock)
    final coupons = [
      const CouponModel(
        code: 'ARSFREE45',
        discount: '45% de descuento',
        description: 'En servicios mayor a \$200',
      ),
      const CouponModel(
        code: 'WELCOME20',
        discount: '20% OFF',
        description: 'First booking discount',
      ),
    ];

    // Parse payment methods
    final paymentMethods = methodsData
        .map((m) => Map<String, dynamic>.from(m as Map))
        .toList();

    return WalletState(
      balance: balance,
      transactions: backendTransactions,
      coupons: coupons,
      paymentMethods: paymentMethods,
    );
  }

  Future<void> deposit(int amountCents, {required int paymentMethodId}) async {
    final service = ref.read(walletServiceProvider);
    final clientId = ref.read(clientIdProvider);
    final businessId = ref.read(businessIdProvider);
    if (clientId == null) throw Exception('User not authenticated');

    await service.deposit(
      clientId: clientId,
      businessId: businessId,
      amountCents: amountCents,
      paymentMethodId: paymentMethodId,
    );

    // Re-fetch real data from backend
    ref.invalidateSelf();
  }

  Future<void> withdraw(int amountCents, {required int paymentMethodId}) async {
    final service = ref.read(walletServiceProvider);
    final clientId = ref.read(clientIdProvider);
    final businessId = ref.read(businessIdProvider);
    if (clientId == null) throw Exception('User not authenticated');

    await service.withdraw(
      clientId: clientId,
      businessId: businessId,
      amountCents: amountCents,
      paymentMethodId: paymentMethodId,
    );

    // Re-fetch real data from backend
    ref.invalidateSelf();
  }

  Future<void> applyCoupon(String code) async {
    await Future.delayed(const Duration(milliseconds: 500));
    final currentState = state.value;
    if (currentState != null) {
      final exists = currentState.coupons.any((c) => c.code == code);
      if (!exists) throw Exception('Cupon invalido o expirado');
    }
  }
}

final walletProvider = AsyncNotifierProvider<WalletNotifier, WalletState>(() {
  return WalletNotifier();
});

// Convenience providers
final couponListProvider = Provider<List<CouponModel>>((ref) {
  return ref.watch(walletProvider).valueOrNull?.coupons ?? [];
});

final walletTransactionListProvider = Provider<List<TransactionModel>>((ref) {
  return ref.watch(walletProvider).valueOrNull?.transactions ?? [];
});
