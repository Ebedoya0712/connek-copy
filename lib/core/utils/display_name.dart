import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/user_model.dart';

/// Resolve a *non-empty* display name from whatever data is available.
///
/// Canonical fallback chain (first match wins):
///   1. `${profile.firstName} ${profile.lastName}` trimmed.
///   2. The local-part of `profile.email`, capitalised.
///   3. The local-part of `Supabase.auth.currentUser.email`, capitalised.
///   4. Supabase user metadata (`full_name`, `name`, `given_name`,
///      `family_name`).
///   5. `'Tú'` — yes, in Spanish, instead of `'Guest'`. The user is
///      logged in (we got this far via authStateProvider). Showing
///      "Guest" was actively misleading them — it implied they had
///      been signed out. "Tú" is honest and friendly, and never
///      reads as a bug.
///
/// The function is meant to be called from build() — it's pure, no I/O.
/// Pass any combination of [profile], [supabaseUser]; both optional so
/// callers don't have to plumb riverpod refs through.
///
/// Why this exists: the "Guest" string was being injected at 8+ different
/// call sites in the UI, each with its own fallback logic, and at least
/// one of them ALWAYS hit the legacy `'Guest'` path before profile loaded.
/// Centralising the chain in one helper means a single point of truth
/// and zero possibility of drift between settings, side menu, header,
/// invoice greeting, etc.
String resolveDisplayName({
  UserProfile? profile,
  User? supabaseUser,
}) {
  // Try the canonical name first.
  if (profile != null) {
    final full = '${profile.firstName} ${profile.lastName}'.trim();
    if (full.isNotEmpty) return full;
    final fromEmail = _localPartCapitalised(profile.email);
    if (fromEmail.isNotEmpty) return fromEmail;
  }
  // Fall back to whatever Supabase has.
  final user = supabaseUser ?? Supabase.instance.client.auth.currentUser;
  if (user != null) {
    final fromAuthEmail = _localPartCapitalised(user.email ?? '');
    if (fromAuthEmail.isNotEmpty) return fromAuthEmail;

    final meta = user.userMetadata ?? const <String, dynamic>{};
    for (final key in const ['full_name', 'name', 'given_name', 'first_name']) {
      final v = meta[key];
      if (v is String && v.trim().isNotEmpty) return v.trim();
    }
  }
  // Sentinel: we are logged in (a non-anonymous user came through
  // routerProvider's auth guard) but every name source is empty.
  // Show a friendly placeholder instead of the alarming "Guest".
  return 'Tú';
}

/// Same as [resolveDisplayName] but returns the first letter for an
/// avatar initial. Always returns a single uppercase character.
String resolveDisplayInitial({
  UserProfile? profile,
  User? supabaseUser,
}) {
  final n = resolveDisplayName(profile: profile, supabaseUser: supabaseUser);
  return n.isEmpty ? '?' : n.trim()[0].toUpperCase();
}

String _localPartCapitalised(String email) {
  if (email.isEmpty) return '';
  final at = email.indexOf('@');
  final local = at > 0 ? email.substring(0, at) : email;
  if (local.isEmpty) return '';
  return local[0].toUpperCase() + local.substring(1);
}
