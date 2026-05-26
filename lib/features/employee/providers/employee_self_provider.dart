import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connek_frontend/features/auth/providers/auth_provider.dart';
import 'package:connek_frontend/features/auth/providers/accounts_provider.dart';

/// Returns the set of staff IDs (from the `staff` table) that the current user
/// has already accepted. Used to hide "Aceptar invitación" buttons in notifications.
final acceptedStaffIdsProvider = FutureProvider.autoDispose<Set<int>>((ref) async {
  ref.watch(authStateProvider);
  final clientId = ref.watch(clientIdProvider);
  if (clientId == null) return {};

  try {
    final rows = await Supabase.instance.client
        .from('staff')
        .select('id')
        .eq('staff_client_id', clientId)
        .not('staff_accepted_on', 'is', null);

    return (rows as List).map((r) => (r['id'] as num).toInt()).toSet();
  } catch (_) {
    return {};
  }
});

/// Looks up the current user's accepted staff invitations at businesses they DON'T own.
/// Uses the `staff` table (source of truth for invitations).
/// Returns the first matching staff record with business info, or null.
final myEmployeeProfileProvider =
    FutureProvider.autoDispose<Map<String, dynamic>?>((ref) async {
  ref.watch(authStateProvider);

  final user = Supabase.instance.client.auth.currentUser;
  if (user == null) return null;

  final db = Supabase.instance.client;

  // Watch clientId — rebuild when accounts load
  final clientId = ref.watch(clientIdProvider);
  debugPrint('👷 myEmployeeProfile: START clientId=$clientId user=${user.id}');
  if (clientId == null) {
    debugPrint('👷 myEmployeeProfile: clientId is null, skipping');
    return null;
  }

  try {
    // Get businesses the user owns — exclude those
    final ownedBiz = await db
        .from('business')
        .select('id')
        .eq('owner_user', user.id);
    final ownedBizIds = (ownedBiz as List).map((r) => (r['id'] as num).toInt()).toSet();

    // Find accepted staff records for this client
    final staffRows = await db
        .from('staff')
        .select('id, business_id, name, role, staff_accepted_on')
        .eq('staff_client_id', clientId);

    debugPrint('👷 myEmployeeProfile: ownedBizIds=$ownedBizIds, staffRows=${(staffRows as List).length}');

    for (final row in (staffRows as List)) {
      // Skip if not accepted yet
      if (row['staff_accepted_on'] == null) continue;

      final bizId = (row['business_id'] as num?)?.toInt();
      if (bizId == null || ownedBizIds.contains(bizId)) continue;

      debugPrint('👷 myEmployeeProfile: MATCH! staff_id=${row['id']} bizId=$bizId accepted=${row['staff_accepted_on']}');

      // Get business name
      String bizName = 'Empresa';
      try {
        final biz = await db
            .from('business')
            .select('id, name')
            .eq('id', bizId)
            .maybeSingle();
        if (biz != null) bizName = biz['name'] as String? ?? 'Empresa';
      } catch (_) {}

      return {
        'id': (row['id'] as num).toInt(),
        'name': row['name'] as String? ?? user.email?.split('@').first ?? 'Empleado',
        'role': row['role'] as String? ?? 'Staff',
        'image': null,
        'business_id': bizId,
        'business': {'id': bizId, 'name': bizName},
      };
    }

    return null;
  } catch (e) {
    debugPrint('myEmployeeProfile: error: $e');
    return null;
  }
});
