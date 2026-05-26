import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/service_request_model.dart';
import '../services/client_requests_service.dart';
import '../../settings/providers/profile_provider.dart';
import '../../../features/auth/providers/accounts_provider.dart';
import 'package:flutter/foundation.dart';

final clientRequestsProvider =
    AsyncNotifierProvider<ClientRequestsNotifier, List<ServiceRequest>>(
      ClientRequestsNotifier.new,
    );

final clientQuotesProvider =
    AsyncNotifierProvider<ClientQuotesNotifier, List<Quote>>(
      ClientQuotesNotifier.new,
    );

class ClientQuotesNotifier extends AsyncNotifier<List<Quote>> {
  RealtimeChannel? _subscription;

  @override
  Future<List<Quote>> build() async {
    final profile = await ref.watch(profileProvider.future);
    if (profile == null) return [];
    final service = ref.read(clientRequestsServiceProvider);
    final activeBusiness = ref.watch(activeBusinessProvider);

    ref.onDispose(() {
      _subscription?.unsubscribe();
    });

    _subscription ??= Supabase.instance.client.channel('public:quotes:client_${profile.id}')
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'quotes',
        callback: (payload) {
          ref.invalidateSelf();
        }
      ).subscribe();

    if (activeBusiness != null) {
      return service.fetchBusinessQuotesBuySide(activeBusiness.id);
    }
    return service.fetchClientQuotes(profile.id);
  }
}

class ClientRequestsNotifier extends AsyncNotifier<List<ServiceRequest>> {
  RealtimeChannel? _subscription;
  SupabaseClient get _supabase => Supabase.instance.client;

  @override
  Future<List<ServiceRequest>> build() async {
    // Watch Auth/Profile
    final profile = await ref.watch(profileProvider.future);

    // Dispose subscription
    ref.onDispose(() {
      _subscription?.unsubscribe();
    });

    if (profile == null) return [];

    final activeBusiness = ref.watch(activeBusinessProvider);

    // Setup Subscription
    if (_subscription == null) {
      _subscribeToRequests(profile.id);
    }

    return _fetchRequests(profile.id, oboBusinessId: activeBusiness?.id);
  }

  Future<List<ServiceRequest>> _fetchRequests(
    int clientId, {
    int? oboBusinessId,
  }) async {
    final service = ref.read(clientRequestsServiceProvider);
    return service.fetchClientRequests(clientId, oboBusinessId: oboBusinessId);
  }

  Future<bool> deleteRequest(int requestId) async {
    final service = ref.read(clientRequestsServiceProvider);
    final success = await service.deleteRequest(requestId);
    if (success) ref.invalidateSelf();
    return success;
  }

  void _subscribeToRequests(int clientId) {
    _subscription = _supabase
        .channel('public:service_requests:client:$clientId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'service_requests',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'client_id',
            value: clientId,
          ),
          callback: (payload) {
            debugPrint('Realtime: Client Request update -> Refreshing list');
            ref.invalidateSelf();
          },
        )
        .subscribe();
  }
}
