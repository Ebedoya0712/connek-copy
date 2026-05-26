import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connek_frontend/features/auth/providers/accounts_provider.dart';

/// Stripe verification status for the user's active business.
/// Returns null if no business, or a map with verification details.
final stripeVerificationProvider = FutureProvider.autoDispose<Map<String, dynamic>?>((ref) async {
  final accounts = ref.watch(accountsProvider).valueOrNull;
  if (accounts == null || accounts.businessId == null) return null;

  try {
    final biz = await Supabase.instance.client
        .from('business')
        .select('id, stripe_id, validated, payments, name')
        .eq('id', accounts.businessId!)
        .maybeSingle();

    if (biz == null) return null;

    return {
      'business_id': biz['id'],
      'business_name': biz['name'] ?? '',
      'stripe_id': biz['stripe_id'],
      'validated': biz['validated'] == true,
      'payments': biz['payments'] == true,
      'needs_verification': biz['stripe_id'] == null || biz['validated'] != true,
    };
  } catch (e) {
    debugPrint('StripeVerification error: $e');
    return null;
  }
});
