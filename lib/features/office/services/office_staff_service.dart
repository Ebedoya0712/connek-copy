
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../../../core/network/api_client.dart';

final officeStaffServiceProvider = Provider<OfficeStaffService>((ref) {
  return OfficeStaffService(ref.watch(apiClientProvider));
});

class OfficeStaffService {
  final ApiClient _api;
  OfficeStaffService(this._api);

  /// GET /staff?business_id={businessId}
  Future<List<Map<String, dynamic>>> getStaff(int businessId) async {
    try {
      final res = await _api.get('/staff?business_id=$businessId');
      if (res != null && res['success'] == true) {
        return List<Map<String, dynamic>>.from(res['data'] as List);
      }
    } catch (e) {
      debugPrint('OfficeStaffService.getStaff error: $e');
    }
    return [];
  }

  /// POST /staff
  Future<Map<String, dynamic>> createStaff({
    required int businessId,
    required String name,
    required String email,
    String? role,
  }) async {
    final fields = <String, dynamic>{
      'business_id': businessId.toString(),
      'name': name.trim(),
      'staff_client_email': email.trim(),
    };
    if (role != null && role.trim().isNotEmpty) {
      fields['role'] = role.trim();
    }
    try {
      final res = await _api.postForm('/staff', fields: fields);
      if (res != null) return Map<String, dynamic>.from(res);
    } catch (e) {
      debugPrint('OfficeStaffService.createStaff error: $e');
      return {'success': false, 'error': e.toString()};
    }
    return {'success': false, 'error': 'No response from server'};
  }

  /// PUT /staff/{staffId}  (multipart — supports photo upload)
  Future<Map<String, dynamic>> updateStaff(
    int staffId, {
    String? name,
    String? role,
    String? description,
    String? phone,
    Uint8List? imageBytes,
    String? imageFileName,
  }) async {
    final fields = <String, dynamic>{};
    if (name != null && name.trim().isNotEmpty) fields['name'] = name.trim();
    if (role != null && role.trim().isNotEmpty) fields['role'] = role.trim();
    if (description != null) fields['description'] = description.trim();
    if (phone != null) fields['phone'] = phone.trim();

    final files = <http.MultipartFile>[];
    if (imageBytes != null && imageFileName != null) {
      files.add(http.MultipartFile.fromBytes(
        'image',
        imageBytes,
        filename: imageFileName,
      ));
    }

    try {
      final res = await _api.putForm(
        '/staff/$staffId',
        fields: fields.isEmpty ? null : fields,
        files: files.isEmpty ? null : files,
      );
      if (res != null) return Map<String, dynamic>.from(res);
    } catch (e) {
      debugPrint('OfficeStaffService.updateStaff error: $e');
      return {'success': false, 'error': e.toString()};
    }
    return {'success': false, 'error': 'No response from server'};
  }

  /// DELETE /staff/{staffId}
  Future<Map<String, dynamic>> deleteStaff(int staffId) async {
    try {
      final res = await _api.delete('/staff/$staffId');
      if (res != null) return Map<String, dynamic>.from(res);
    } catch (e) {
      debugPrint('OfficeStaffService.deleteStaff error: $e');
      return {'success': false, 'error': e.toString()};
    }
    return {'success': false, 'error': 'No response from server'};
  }

  // ─── Invite lifecycle ─────────────────────────────────────────────────────

  /// POST /staff/{staffId}/resend-invite
  Future<Map<String, dynamic>> resendInvite(int staffId) async {
    try {
      final res = await _api.postForm('/staff/$staffId/resend-invite', fields: {});
      if (res != null) return Map<String, dynamic>.from(res);
    } catch (e) {
      debugPrint('OfficeStaffService.resendInvite error: $e');
      return {'success': false, 'error': e.toString()};
    }
    return {'success': false, 'error': 'No response from server'};
  }

  /// POST /staff/{staffId}/cancel-invite
  Future<Map<String, dynamic>> cancelInvite(int staffId) async {
    try {
      final res = await _api.postForm('/staff/$staffId/cancel-invite', fields: {});
      if (res != null) return Map<String, dynamic>.from(res);
    } catch (e) {
      debugPrint('OfficeStaffService.cancelInvite error: $e');
      return {'success': false, 'error': e.toString()};
    }
    return {'success': false, 'error': 'No response from server'};
  }

  /// GET /staff/{businessId}/pending
  Future<List<Map<String, dynamic>>> getPendingInvites(int businessId) async {
    try {
      final res = await _api.get('/staff/$businessId/pending');
      if (res != null && res['success'] == true) {
        return List<Map<String, dynamic>>.from(res['data'] as List);
      }
    } catch (e) {
      debugPrint('OfficeStaffService.getPendingInvites error: $e');
    }
    return [];
  }

  /// GET /staff/{staffId}/events
  Future<List<Map<String, dynamic>>> getInviteEvents(int staffId) async {
    try {
      final res = await _api.get('/staff/$staffId/events');
      if (res != null && res['success'] == true) {
        return List<Map<String, dynamic>>.from(res['data'] as List);
      }
    } catch (e) {
      debugPrint('OfficeStaffService.getInviteEvents error: $e');
    }
    return [];
  }

  /// POST /staff/{staffId}/send-code
  Future<Map<String, dynamic>> sendVerificationCode(int staffId) async {
    try {
      final res = await _api.postForm('/staff/$staffId/send-code', fields: {});
      if (res != null) return Map<String, dynamic>.from(res);
    } catch (e) {
      debugPrint('OfficeStaffService.sendVerificationCode error: $e');
      return {'success': false, 'error': e.toString()};
    }
    return {'success': false, 'error': 'No response from server'};
  }

  /// GET /staff/{staffId}/code
  Future<Map<String, dynamic>> getInviteCode(int staffId) async {
    try {
      final res = await _api.get('/staff/$staffId/code');
      if (res != null) return Map<String, dynamic>.from(res);
    } catch (e) {
      debugPrint('OfficeStaffService.getInviteCode error: $e');
      return {'success': false, 'error': e.toString()};
    }
    return {'success': false, 'error': 'No response from server'};
  }
}
