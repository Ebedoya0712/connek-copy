import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api_keys_repository.dart';

/// Singleton API key for a business. Lazy-creates on first call.
///
/// `business_id` is the family key. The key never changes, so the
/// `autoDispose` keeps memory free without us needing manual
/// invalidation — re-entering the screen re-fetches once.
final businessApiKeyProvider = FutureProvider.family
    .autoDispose<Map<String, dynamic>, int>((ref, businessId) async {
  final repo = ref.watch(apiKeysRepositoryProvider);
  return repo.get(businessId);
});
