import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/config/api_config.dart';

/// Calls the backend to:
///  1. Create a Supabase Auth user (email + password) for the employee.
///  2. Link the auth user to the `employees` row via `auth_user_id`.
///  3. Send an invitation email via Resend from Team@connek.ca.
class EmployeeInviteService {
  static Map<String, String> get _headers {
    final token =
        Supabase.instance.client.auth.currentSession?.accessToken;
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  /// Invite an employee. Returns `true` on success, `false` on failure.
  static Future<bool> invite({
    required int businessId,
    required int employeeId,
    required String email,
    required String password,
    required String employeeName,
    required String businessName,
  }) async {
    try {
      final res = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/api/employees/invite'),
        headers: _headers,
        body: jsonEncode({
          'business_id': businessId,
          'employee_id': employeeId,
          'email': email,
          'password': password,
          'employee_name': employeeName,
          'business_name': businessName,
          'from_email': 'Team@connek.ca',
        }),
      );
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (_) {
      return false;
    }
  }
}
