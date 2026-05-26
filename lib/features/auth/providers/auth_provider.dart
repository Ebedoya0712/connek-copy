import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Stream of Auth State changes — but ONLY for events that should
/// rebuild the world. Supabase fires `tokenRefreshed` ~every hour
/// while the user is logged in (silent JWT renewal); if downstream
/// providers `ref.watch` the raw stream they all invalidate +
/// refetch on each refresh, and any request in flight at that
/// moment leaves screens blank for a beat. The user reported
/// "tengo que salirme y volver para que aparezca mi info" — that
/// blank state is exactly that race.
///
/// We pass through the events that MEAN something changed:
///   * initialSession  → app cold-start with a saved session
///   * signedIn        → fresh login
///   * signedOut       → logout
///   * userUpdated     → profile changed (email/phone/metadata)
///   * passwordRecovery → password-reset deeplink landed
///
/// We DROP the noisy ones:
///   * tokenRefreshed  → invisible JWT swap, user identity unchanged
///   * mfaChallengeVerified → covered by the next signedIn
final authStateProvider = StreamProvider<AuthState>((ref) {
  return Supabase.instance.client.auth.onAuthStateChange.where((s) {
    final e = s.event;
    return e == AuthChangeEvent.initialSession ||
        e == AuthChangeEvent.signedIn ||
        e == AuthChangeEvent.signedOut ||
        e == AuthChangeEvent.userUpdated ||
        e == AuthChangeEvent.passwordRecovery;
  });
});

// Current User Provider (auto-updates on auth state change)
final currentUserProvider = Provider<User?>((ref) {
  final authState = ref.watch(authStateProvider);
  return authState.value?.session?.user ??
      Supabase.instance.client.auth.currentUser;
});

// Helper to check if logged in
final isLoggedInProvider = Provider<bool>((ref) {
  return ref.watch(currentUserProvider) != null;
});

// Helper to check if email is verified
final isEmailVerifiedProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProvider);
  return user?.emailConfirmedAt != null;
});
