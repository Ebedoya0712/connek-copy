import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';

/// Fetches the list of staff for a given business via API.
final businessEmployeesProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, int>((ref, businessId) async {
  debugPrint('👥 businessEmployeesProvider: fetching staff for businessId=$businessId');

  try {
    final repo = ref.read(businessRepositoryProvider);
    final result = await repo.getStaff(businessId);
    debugPrint('👥 businessEmployeesProvider: found ${result.length} staff');
    return result;
  } catch (e) {
    debugPrint('❌ businessEmployeesProvider: error $e');
    return [];
  }
});
