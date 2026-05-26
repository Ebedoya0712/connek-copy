/// Resolves a raw storage path to a public Supabase URL.
///
/// Backend endpoints like `/clients/accounts` return `profile_image` as a
/// filename (e.g. `abc.jpg` or `227/abc.jpg`) — not a full URL. This helper
/// prepends the Supabase Storage base + bucket so widgets that pass the value
/// directly to `CachedNetworkImage` don't break.
String? _resolveBusinessImageUrl(String? path, int? businessId) {
  if (path == null || path.isEmpty) return null;
  if (path.startsWith('http://') || path.startsWith('https://')) return path;

  // Normalize: if it's just a filename (no `/`), prefix with the businessId
  // folder so we match Supabase's folder layout for this bucket.
  final normalized = path.contains('/') || businessId == null
      ? path
      : '$businessId/$path';

  const base = 'https://bzndcfewyihbytjpitil.supabase.co/storage/v1/object/public/business';
  return '$base/$normalized';
}

/// Represents a business in summary form as returned by GET /clients/accounts.
class BusinessDataMini {
  final int id;
  final String name;
  final String? profileImage;

  const BusinessDataMini({
    required this.id,
    required this.name,
    this.profileImage,
  });

  factory BusinessDataMini.fromJson(Map<String, dynamic> json) {
    final id = json['id'] as int;
    return BusinessDataMini(
      id: id,
      name: json['name'] as String,
      profileImage: _resolveBusinessImageUrl(json['profile_image'] as String?, id),
    );
  }
}

/// A business where the user is a staff/employee member.
class StaffBusinessData {
  final int businessId;
  final String businessName;
  final String? businessImage;
  final int employeeId;
  final String staffName;
  final String role;

  const StaffBusinessData({
    required this.businessId,
    required this.businessName,
    this.businessImage,
    required this.employeeId,
    this.staffName = '',
    this.role = 'Staff',
  });

  factory StaffBusinessData.fromJson(Map<String, dynamic> json) {
    // API returns { id, name, profile_image } for staff businesses
    // (same shape as businesses), not { business_id, business_name, employee_id }
    final bizId = (json['business_id'] ?? json['id'] ?? 0) as int;
    final rawImage = (json['business_image'] as String?) ??
        (json['profile_image'] as String?);
    return StaffBusinessData(
      businessId: bizId,
      businessName:
          (json['business_name'] as String?) ?? (json['name'] as String?) ?? '',
      businessImage: _resolveBusinessImageUrl(rawImage, bizId),
      employeeId: (json['employee_id'] as int?) ?? (json['id'] as int?) ?? 0,
      staffName:
          (json['staff_name'] as String?) ?? (json['name'] as String?) ?? '',
      role: (json['role'] as String?) ?? 'Staff',
    );
  }

  /// Create a copy with a corrected employeeId (from /staff/my).
  StaffBusinessData withEmployeeId(int id) => StaffBusinessData(
    businessId: businessId,
    businessName: businessName,
    businessImage: businessImage,
    employeeId: id,
    staffName: staffName,
    role: role,
  );
}

/// The full payload returned by GET /clients/accounts.
/// Contains the user's client record ID and all businesses they own or work at.
///
/// [businessId] is the currently active business. Set by the server on fetch,
/// then mutated locally via selectBusiness() / selectClient() / selectEmployee().
/// Null means the user is in client-only mode.
///
/// [employeeId] is set locally when the user enters staff/employee mode.
/// Null means the user is NOT in employee mode.
/// When non-null, [businessId] points to the business the user works at,
/// and [isStaff] is true — mirroring the API shape.
class AccountsData {
  final int clientId;
  final int? businessId;
  final int? employeeId;
  final bool isBusiness;
  final bool isStaff;
  final List<BusinessDataMini> businesses;
  final List<StaffBusinessData> businessesStaff;

  const AccountsData({
    required this.clientId,
    this.businessId,
    this.employeeId,
    this.isBusiness = false,
    this.isStaff = false,
    required this.businesses,
    this.businessesStaff = const [],
  });

  factory AccountsData.fromJson(Map<String, dynamic> json) {
    // Treat business_id=0 or null as "no active business" so that
    // isBusinessModeProvider doesn't return true with a bogus ID.
    final rawBizId = (json['business_id'] as num?)?.toInt();
    return AccountsData(
      clientId: (json['client_id'] as num?)?.toInt() ?? 0,
      businessId: (rawBizId != null && rawBizId > 0) ? rawBizId : null,
      isBusiness: json['is_business'] as bool? ?? false,
      isStaff: json['is_staff'] as bool? ?? false,
      businesses: (json['businesses'] as List<dynamic>? ?? [])
          .map((e) => BusinessDataMini.fromJson(e as Map<String, dynamic>))
          .toList(),
      businessesStaff: (json['businesses_staff'] as List<dynamic>? ?? [])
          .map((e) => StaffBusinessData.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  AccountsData copyWith({
    int? clientId,
    int? Function()? businessId,
    int? Function()? employeeId,
    bool? isBusiness,
    bool? isStaff,
    List<BusinessDataMini>? businesses,
    List<StaffBusinessData>? businessesStaff,
  }) {
    return AccountsData(
      clientId: clientId ?? this.clientId,
      businessId: businessId != null ? businessId() : this.businessId,
      employeeId: employeeId != null ? employeeId() : this.employeeId,
      isBusiness: isBusiness ?? this.isBusiness,
      isStaff: isStaff ?? this.isStaff,
      businesses: businesses ?? this.businesses,
      businessesStaff: businessesStaff ?? this.businessesStaff,
    );
  }
}

// ── Active Account (kept for backward compatibility) ────────────────────────
// TODO: Remove once all consumer files are migrated to accountsProvider.

sealed class ActiveAccount {
  const ActiveAccount();
}

class ClientActiveAccount extends ActiveAccount {
  const ClientActiveAccount();
}

class BusinessActiveAccount extends ActiveAccount {
  final BusinessDataMini business;
  const BusinessActiveAccount(this.business);
}

class EmployeeActiveAccount extends ActiveAccount {
  final int employeeId;
  final int businessId;
  final String employeeName;
  final String? imageUrl;

  const EmployeeActiveAccount({
    required this.employeeId,
    required this.businessId,
    required this.employeeName,
    this.imageUrl,
  });
}
