import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/features/auth/providers/accounts_provider.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/features/buy/services/bookmark_service.dart';
import 'package:connek_frontend/features/settings/providers/profile_provider.dart';

final publicBusinessProvider =
    FutureProvider.family<Map<String, dynamic>?, int>((ref, id) async {
      final repo = ref.read(businessRepositoryProvider);
      return repo.getBusinessById(id);
    });

final publicServicesProvider =
    FutureProvider.family<List<Map<String, dynamic>>, int>((ref, id) async {
      final repo = ref.read(businessRepositoryProvider);
      return repo.getServices(id);
    });

final publicReviewsProvider =
    FutureProvider.family<List<Map<String, dynamic>>, int>((ref, id) async {
      final repo = ref.read(businessRepositoryProvider);
      return repo.getReviews(id);
    });

final publicServiceReviewsProvider =
    FutureProvider.family<List<Map<String, dynamic>>, int>((ref, serviceId) {
      final repo = ref.read(businessRepositoryProvider);
      return repo.getServiceReviews(serviceId);
    });

final publicEventReviewsProvider =
    FutureProvider.family<List<Map<String, dynamic>>, int>((ref, eventId) {
      final repo = ref.read(businessRepositoryProvider);
      return repo.getEventReviews(eventId);
    });

final publicEventsProvider =
    FutureProvider.family<List<Map<String, dynamic>>, int>((ref, id) async {
      final repo = ref.read(businessRepositoryProvider);
      return repo.getEvents(id);
    });

final clientBookmarksProvider = FutureProvider.family
    .autoDispose<List<Map<String, dynamic>>, int>((ref, clientId) async {
      final service = ref.read(bookmarkServiceProvider);
      return service.getClientBookmarks(clientId: clientId);
    });

/// Returns the active Luci agent ID for a business, or null if none.
final publicLuciAgentProvider =
    FutureProvider.family.autoDispose<int?, int>((ref, businessId) async {
      final result = await Supabase.instance.client
          .from('luci_agents')
          .select('id')
          .eq('business_id', businessId)
          .eq('active', true)
          .maybeSingle();
      if (result == null) return null;
      return (result['id'] as num?)?.toInt();
    });

/// Checks if a specific business is bookmarked by the current user.
final isBusinessBookmarkedProvider = FutureProvider.family
    .autoDispose<bool, int>((ref, businessId) async {
      final profile = ref.watch(profileProvider).value;
      if (profile == null) return false;
      final activeBusiness = ref.watch(activeBusinessProvider);
      final service = ref.read(bookmarkServiceProvider);
      return service.isBusinessBookmarked(
        businessId: businessId,
        clientId: profile.id,
        oboBusinessId: activeBusiness?.id,
      );
    });
