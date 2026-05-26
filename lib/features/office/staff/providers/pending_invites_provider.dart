import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/office_staff_service.dart';

/// Fetches pending + expired staff invites for a business.
///
/// Invalidate after resend / cancel to refresh.
final pendingInvitesProvider = FutureProvider.family
    .autoDispose<List<Map<String, dynamic>>, int>((ref, businessId) {
  final svc = ref.watch(officeStaffServiceProvider);
  return svc.getPendingInvites(businessId);
});

/// Staff IDs whose invites were cancelled during this session.
/// Notifications UI reads this so it can hide invite action buttons
/// after the owner cancels.
final cancelledStaffIdsProvider =
    StateNotifierProvider<_CancelledIdsNotifier, Set<int>>((ref) {
  return _CancelledIdsNotifier();
});

class _CancelledIdsNotifier extends StateNotifier<Set<int>> {
  _CancelledIdsNotifier() : super(<int>{});

  void markCancelled(int staffId) {
    if (state.contains(staffId)) return;
    state = {...state, staffId};
  }
}
