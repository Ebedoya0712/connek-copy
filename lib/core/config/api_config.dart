import 'package:flutter_dotenv/flutter_dotenv.dart';

class ApiConfig {
  // Base URL resolution logic (consistent with ApiClient)
  static String get baseUrl {
    // 1. Try dotenv (assets/env)
    final fromEnv = dotenv.env['CONNEK_BACKEND_URL'];
    if (fromEnv != null && fromEnv.trim().isNotEmpty) {
      return fromEnv.trim().replaceAll(RegExp(r'/$'), '');
    }

    // 2. Try --dart-define
    const fromDefine = String.fromEnvironment('CONNEK_BACKEND_URL');
    if (fromDefine.isNotEmpty) {
      return fromDefine.trim().replaceAll(RegExp(r'/$'), '');
    }

    // 3. Fallback to Heroku
    return 'https://connek-dev-aa5f5db19836.herokuapp.com';
  }

  // Basic headers
  static Map<String, String> get headers => {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  // Helper to get headers with JWT token
  static Map<String, String> getAuthHeaders(String? token) => {
    ...headers,
    if (token != null) 'Authorization': 'Bearer $token',
  };
}
