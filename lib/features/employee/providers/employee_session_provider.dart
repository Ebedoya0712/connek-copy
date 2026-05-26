import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../features/auth/providers/accounts_provider.dart';
import '../../../core/models/accounts_model.dart';
import '../../../core/network/api_client.dart';

/// Resolved employee session data used by all employee dashboard pages.
class EmployeeSession {
  final int employeeId;
  final int businessId;
  final String employeeName;
  final String? employeeImageUrl;
  final String? businessName;
  final String? businessImageUrl;
  final bool canSwitchBack;

  const EmployeeSession({
    required this.employeeId,
    required this.businessId,
    required this.employeeName,
    this.employeeImageUrl,
    this.businessName,
    this.businessImageUrl,
    required this.canSwitchBack,
  });
}

/// Resolves employee IDs from:
///   1. accountsProvider (employee mode via profile switch)
///   2. User metadata (set by backend on invitation)
///   3. API fallback (/employees/me)
final employeeSessionProvider =
    FutureProvider.autoDispose<EmployeeSession?>((ref) async {
  // 1. Check if the user switched into employee mode from accountsProvider.
  final accounts = ref.watch(accountsProvider).valueOrNull;
  final user = Supabase.instance.client.auth.currentUser;
  final role = user?.userMetadata?['role']?.toString();
  final isRoleEmployee = role == 'employee';

  int? employeeId;
  int? businessId;
  String? empName;
  String? empImage;
  String? bizName;
  String? bizImage;

  if (accounts != null && accounts.employeeId != null) {
    employeeId = accounts.employeeId;
    businessId = accounts.businessId;

    debugPrint('👷 EmployeeSession: looking for empId=$employeeId bizId=$businessId');
    debugPrint('👷 EmployeeSession: staff list has ${accounts.businessesStaff.length} entries:');
    for (final s in accounts.businessesStaff) {
      debugPrint('   - bizId=${s.businessId} bizName="${s.businessName}" '
          'empId=${s.employeeId} staffName="${s.staffName}"');
    }

    // Buscamos por businessId (más confiable que employeeId).
    StaffBusinessData? staff;
    for (final s in accounts.businessesStaff) {
      if (s.businessId == businessId) {
        staff = s;
        break;
      }
    }
    // Fallback: por employeeId.
    if (staff == null) {
      for (final s in accounts.businessesStaff) {
        if (s.employeeId == employeeId) {
          staff = s;
          break;
        }
      }
    }

    empName = staff?.staffName;
    bizName = staff?.businessName;
    bizImage = staff?.businessImage;
    debugPrint(
      '👷 EmployeeSession: matched staff='
      '${staff != null ? "bizId=${staff.businessId} bizName=${staff.businessName}" : "NONE"}',
    );
  }

  // 2. Si el accountsProvider tiene staff pero no está en modo employee aún
  // (caso típico al entrar a /employee directo), tomamos el primer staff.
  if (employeeId == null &&
      accounts != null &&
      accounts.businessesStaff.isNotEmpty) {
    final firstStaff = accounts.businessesStaff.first;
    employeeId = firstStaff.employeeId;
    businessId = firstStaff.businessId;
    empName = firstStaff.staffName;
    bizName = firstStaff.businessName;
    bizImage = firstStaff.businessImage;
    debugPrint(
      '👷 EmployeeSession: auto-selected first staff '
      'empId=$employeeId bizId=$businessId bizName=$bizName',
    );
  }

  // 3. User metadata (set by backend on invitation).
  if (employeeId == null) {
    final meta = user?.userMetadata ?? {};
    final eIdRaw = meta['employee_id'];
    final bIdRaw = meta['business_id'];
    employeeId = eIdRaw is int ? eIdRaw : int.tryParse(eIdRaw?.toString() ?? '');
    businessId = bIdRaw is int ? bIdRaw : int.tryParse(bIdRaw?.toString() ?? '');
  }

  // 4. Fallback: ask backend for employee mapping.
  // Solo si el rol es "employee" puro (no cliente que también es empleado),
  // para evitar llamadas innecesarias que fallan con 422 cuando el usuario
  // está en modo cliente.
  if ((employeeId == null || businessId == null) && isRoleEmployee) {
    try {
      final api = ref.read(apiClientProvider);
      final res = await api.get('/employees/me');
      if (res != null && res['success'] == true) {
        final data = res['data'] as Map<String, dynamic>;
        final meta =
            (data['metadata'] as Map?)?.cast<String, dynamic>() ?? {};
        final employee =
            (data['employee'] as Map?)?.cast<String, dynamic>() ?? {};

        final eIdRaw = meta['employee_id'] ?? employee['id'];
        final bIdRaw = meta['business_id'] ?? employee['business_id'];

        employeeId =
            eIdRaw is int ? eIdRaw : int.tryParse(eIdRaw?.toString() ?? '');
        businessId =
            bIdRaw is int ? bIdRaw : int.tryParse(bIdRaw?.toString() ?? '');

        empName ??= employee['name'] as String?;
      }
    } catch (e) {
      debugPrint('EmployeeSession: fallback failed: $e');
    }
  }

  if (employeeId == null || businessId == null) return null;

  empName ??= user?.email?.split('@').first ?? 'Empleado';

  // Fallback: si no encontramos el nombre/imagen del negocio en el staff list,
  // consultamos directo la tabla business.
  if (bizName == null || bizName.isEmpty || bizImage == null) {
    try {
      final bizRow = await Supabase.instance.client
          .from('business')
          .select('name, profile_image')
          .eq('id', businessId)
          .maybeSingle();
      if (bizRow != null) {
        bizName ??= (bizRow['name'] as String?)?.trim();
        bizImage ??= (bizRow['profile_image'] as String?)?.trim();
        if (bizImage != null && bizImage.isEmpty) bizImage = null;
      }
      debugPrint('👷 EmployeeSession (fallback): bizName=$bizName bizImage=$bizImage');
    } catch (e) {
      debugPrint('EmployeeSession: failed to load business: $e');
    }
  }

  return EmployeeSession(
    employeeId: employeeId,
    businessId: businessId,
    employeeName: empName,
    employeeImageUrl: empImage,
    businessName: bizName,
    businessImageUrl: bizImage,
    canSwitchBack: !isRoleEmployee,
  );
});
