import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../../../../core/network/api_client.dart';
import '../../../../features/auth/providers/accounts_provider.dart';

// ---------------------------------------------------------------------------
// Models
// ---------------------------------------------------------------------------

class StripeError {
  final String code;
  final String reason;
  final String requirement;

  const StripeError({
    required this.code,
    required this.reason,
    required this.requirement,
  });

  factory StripeError.fromJson(Map<String, dynamic> json) => StripeError(
        code: json['code']?.toString() ?? '',
        reason: json['reason']?.toString() ?? '',
        requirement: json['requirement']?.toString() ?? '',
      );
}

class StripeVerificationDocument {
  final String? front;
  final String? back;
  final String? details;
  final String? detailsCode;

  const StripeVerificationDocument({
    this.front,
    this.back,
    this.details,
    this.detailsCode,
  });

  factory StripeVerificationDocument.fromJson(Map<String, dynamic> json) =>
      StripeVerificationDocument(
        front: json['front'] as String?,
        back: json['back'] as String?,
        details: json['details'] as String?,
        detailsCode: json['details_code'] as String?,
      );

  bool get hasDocument => front != null;
}

class BusinessVerificationData {
  final String businessType; // 'individual' | 'company'
  final bool chargesEnabled;
  final bool payoutsEnabled;
  final Map<String, String> capabilities;
  final List<String> currentlyDue;
  final List<String> eventuallyDue;
  final List<String> pastDue;
  final List<String> pendingVerification;
  final String? disabledReason;
  final List<StripeError> errors;
  final String verificationStatus; // 'verified' | 'unverified' | 'pending'
  final StripeVerificationDocument idDocument;
  final StripeVerificationDocument addressDocument;

  const BusinessVerificationData({
    required this.businessType,
    required this.chargesEnabled,
    required this.payoutsEnabled,
    required this.capabilities,
    required this.currentlyDue,
    required this.eventuallyDue,
    required this.pastDue,
    required this.pendingVerification,
    this.disabledReason,
    required this.errors,
    required this.verificationStatus,
    required this.idDocument,
    required this.addressDocument,
  });

  factory BusinessVerificationData.fromJson(Map<String, dynamic> json) {
    final caps = (json['capabilities'] as Map<String, dynamic>?) ?? {};
    final reqs = (json['requirements'] as Map<String, dynamic>?) ?? {};
    final ver = (json['verification'] as Map<String, dynamic>?) ?? {};

    return BusinessVerificationData(
      businessType: json['business_type']?.toString() ?? 'individual',
      chargesEnabled: json['charges_enabled'] as bool? ?? false,
      payoutsEnabled: json['payouts_enabled'] as bool? ?? false,
      capabilities: caps.map((k, v) => MapEntry(k, v.toString())),
      currentlyDue: List<String>.from(reqs['currently_due'] ?? []),
      eventuallyDue: List<String>.from(reqs['eventually_due'] ?? []),
      pastDue: List<String>.from(reqs['past_due'] ?? []),
      pendingVerification:
          List<String>.from(reqs['pending_verification'] ?? []),
      disabledReason: reqs['disabled_reason'] as String?,
      errors: (reqs['errors'] as List<dynamic>? ?? [])
          .map((e) => StripeError.fromJson(e as Map<String, dynamic>))
          .toList(),
      verificationStatus:
          (ver['status'] as String?) ?? 'unverified',
      idDocument: StripeVerificationDocument.fromJson(
          (ver['id_document'] as Map<String, dynamic>?) ?? {}),
      addressDocument: StripeVerificationDocument.fromJson(
          (ver['address_document'] as Map<String, dynamic>?) ?? {}),
    );
  }

  bool get isVerified => verificationStatus == 'verified';
  bool get isPending =>
      verificationStatus == 'pending' || pendingVerification.isNotEmpty;
  bool get isIndividual => businessType == 'individual';
  bool get needsAction => currentlyDue.isNotEmpty || pastDue.isNotEmpty;

  bool requirementDue(String req) =>
      currentlyDue.contains(req) ||
      pastDue.contains(req) ||
      eventuallyDue.contains(req);

  bool get needsIdDocument =>
      isIndividual && requirementDue('individual.verification.document');

  bool get needsAddressDocument =>
      isIndividual &&
      requirementDue('individual.verification.additional_document');

  bool get needsLiveness =>
      isIndividual &&
      requirementDue('individual.verification.proof_of_liveness');

  bool get needsExternalAccount => requirementDue('external_account');

  bool get needsCompanyDocument =>
      !isIndividual && requirementDue('company.verification.document');

  bool get needsCompanyRegistration =>
      !isIndividual &&
      requirementDue('company.verification.proof_of_registration');
}

// ---------------------------------------------------------------------------
// Provider
// ---------------------------------------------------------------------------

final businessVerificationProvider = AsyncNotifierProvider.autoDispose<
    BusinessVerificationNotifier,
    BusinessVerificationData?>(BusinessVerificationNotifier.new);

class BusinessVerificationNotifier
    extends AutoDisposeAsyncNotifier<BusinessVerificationData?> {
  @override
  Future<BusinessVerificationData?> build() async {
    final business = ref.watch(activeBusinessProvider);
    if (business == null) return null;
    return _fetch(business.id);
  }

  Future<BusinessVerificationData?> _fetch(int businessId) async {
    final api = ref.read(apiClientProvider);
    final response =
        await api.get('/business/verify/$businessId') as Map<String, dynamic>?;
    if (response == null || response['success'] != true) return null;
    final data = response['data'];
    if (data is Map<String, dynamic>) {
      return BusinessVerificationData.fromJson(data);
    }
    return null;
  }

  Future<void> refresh() async {
    final business = ref.read(activeBusinessProvider);
    if (business == null) return;
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => _fetch(business.id));
  }

  Future<Map<String, dynamic>> submitDocuments({
    XFile? idFront,
    XFile? idBack,
    XFile? addressFront,
    XFile? addressBack,
    XFile? companyFront,
    XFile? companyRegistration,
  }) async {
    final business = ref.read(activeBusinessProvider);
    if (business == null) throw Exception('No active business');

    final api = ref.read(apiClientProvider);
    final files = <http.MultipartFile>[];

    Future<http.MultipartFile> toFile(XFile xfile, String fieldName) async {
      final bytes = await xfile.readAsBytes();
      return http.MultipartFile.fromBytes(fieldName, bytes,
          filename: xfile.name);
    }

    if (idFront != null) files.add(await toFile(idFront, 'id_document_front'));
    if (idBack != null) files.add(await toFile(idBack, 'id_document_back'));
    if (addressFront != null) {
      files.add(await toFile(addressFront, 'address_document_front'));
    }
    if (addressBack != null) {
      files.add(await toFile(addressBack, 'address_document_back'));
    }
    if (companyFront != null) {
      files.add(await toFile(companyFront, 'company_document_front'));
    }
    if (companyRegistration != null) {
      files.add(await toFile(companyRegistration, 'company_registration'));
    }

    final result = await api.postForm(
      '/business/verify/${business.id}',
      files: files,
    );
    return result as Map<String, dynamic>;
  }
}
