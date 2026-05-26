// ─── Accounts Provider ───────────────────────────────────────────────────────
//
// Single source of truth for the current user's account data.
// Shape matches GET /clients/accounts response:
//   { client_id, is_business, is_staff, businesses, businesses_staff, business_id }
//
// Also fetches /staff/my to resolve real staff_ids for employee mode.
//
// AsyncNotifier — state is AsyncValue<AccountsData?>:
//   AsyncLoading  → fetching in progress
//   AsyncData     → loaded (null if logged out, AccountsData if logged in)
//   AsyncError    → fetch failed
//
// Account modes (mutually exclusive, set locally after fetch):
//   Client:   businessId=null, employeeId=null
//   Business: businessId=X,    employeeId=null
//   Employee: businessId=X,    employeeId=Y, isStaff=true
//
// Usage:
//   ref.watch(accountsProvider)       → AsyncValue<AccountsData?>
//   ref.watch(clientIdProvider)        → int?
//   ref.watch(businessIdProvider)      → int?  (null = client mode)
//   ref.read(accountsProvider.notifier).selectBusiness(businessId)
//   ref.read(accountsProvider.notifier).selectClient()
//   ref.read(accountsProvider.notifier).selectEmployee(employeeId, businessId)
//   ref.read(accountsProvider.notifier).refresh()
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/core/models/accounts_model.dart';
import 'package:connek_frontend/core/network/api_client.dart';
import 'auth_provider.dart';

final accountsProvider =
    AsyncNotifierProvider<AccountsNotifier, AccountsData?>(
  AccountsNotifier.new,
);

class AccountsNotifier extends AsyncNotifier<AccountsData?> {
  static const _debug = true;

  void _log(String msg) {
    if (_debug) debugPrint('[AccountsProvider] $msg');
  }

  void _logActiveAccount() {
    final s = state.valueOrNull;
    if (s == null) {
      _log('Active account: none (not loaded)');
      return;
    }
    if (s.employeeId != null) {
      _log(
        'Active account: EMPLOYEE '
        '(employeeId=${s.employeeId}, businessId=${s.businessId}, '
        'clientId=${s.clientId})',
      );
    } else if (s.businessId != null) {
      final biz = s.businesses.cast<BusinessDataMini?>().firstWhere(
        (b) => b!.id == s.businessId,
        orElse: () => null,
      );
      _log(
        'Active account: BUSINESS "${biz?.name ?? "?"}" '
        '(businessId=${s.businessId}, clientId=${s.clientId})',
      );
    } else {
      _log('Active account: CLIENT (clientId=${s.clientId})');
    }
  }

  @override
  Future<AccountsData?> build() async {
    // React to auth state changes.
    ref.listen(authStateProvider, (previous, next) {
      final event = next.valueOrNull?.event;
      _log('Auth event: $event');
      if (event == AuthChangeEvent.signedOut) {
        _log('Auth signed out — clearing state');
        state = const AsyncData(null);
      } else if (event == AuthChangeEvent.initialSession ||
                 event == AuthChangeEvent.signedIn) {
        // Session restored or user signed in — re-fetch if we have no data.
        if (state.valueOrNull == null) {
          _log('Auth signed in — re-fetching');
          ref.invalidateSelf();
        }
      }
    });

    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      _log('No user — returning null');
      return null;
    }

    _log('Fetching accounts for user=${user.id}');
    return _fetchAccounts(user);
  }

  // ── Fetch ──────────────────────────────────────────────────────────────

  Future<AccountsData?> _fetchAccounts(User user) async {
    // Resolve user_id → client_id via Supabase
    _log('Looking up client_id for user_id=${user.id}');
    final clientRow = await Supabase.instance.client
        .from('client')
        .select('id')
        .eq('user_id', user.id)
        .limit(1)
        .maybeSingle();

    int clientId;
    if (clientRow != null) {
      clientId = (clientRow['id'] as num).toInt();
      _log('Found client_id=$clientId for user_id=${user.id}');
    } else {
      // Auto-create client record (first login / OAuth).
      //
      // Pull firstName/lastName from the auth user's metadata when
      // available — Google/Apple/Facebook OAuth providers fill
      // `full_name` / `given_name` / `family_name` and a brand new
      // signup has them in raw_user_meta_data. Without this the row
      // was being created with empty names and the user saw their
      // email + "Guest" forever, until they manually edited their
      // profile (and many never did).
      final meta = user.userMetadata ?? const {};
      String firstName = (meta['first_name'] as String?) ??
          (meta['given_name'] as String?) ??
          '';
      String lastName = (meta['last_name'] as String?) ??
          (meta['family_name'] as String?) ??
          '';
      // OAuth providers usually only ship `full_name` / `name`. Split
      // it so first/last get something useful instead of nothing.
      if (firstName.isEmpty && lastName.isEmpty) {
        final fullName = ((meta['full_name'] as String?) ??
                (meta['name'] as String?) ??
                '')
            .trim();
        if (fullName.isNotEmpty) {
          final parts = fullName.split(RegExp(r'\s+'));
          firstName = parts.first;
          lastName = parts.length > 1 ? parts.sublist(1).join(' ') : '';
        }
      }
      // Last resort: derive a friendly first name from the email
      // local-part so the user sees SOMETHING that's not "Guest".
      // They can still edit it later. We capitalise the first letter
      // because "petter" looks weird as a header label.
      if (firstName.isEmpty && (user.email ?? '').isNotEmpty) {
        final local = user.email!.split('@').first;
        if (local.isNotEmpty) {
          firstName = local[0].toUpperCase() + local.substring(1);
        }
      }

      _log('No client record found for user_id=${user.id} — creating '
          'with firstName="$firstName" lastName="$lastName"');
      final created = await Supabase.instance.client
          .from('client')
          .insert({
            'user_id': user.id,
            'email': user.email ?? '',
            'first_name': firstName,
            'last_name': lastName,
            'created_at': DateTime.now().toIso8601String(),
          })
          .select('id')
          .single();
      clientId = (created['id'] as num).toInt();
      _log('Created client record: client_id=$clientId for user_id=${user.id}');
    }

    AccountsData? result;
    try {
      result = await _fetchFromApi(clientId)
          .timeout(const Duration(seconds: 8));
    } catch (e) {
      _log('⚠️ /clients/accounts failed ($e) — falling back to Supabase-only');
      result = null;
    }

    // Resilient fallback: if Heroku is down, JWT in transition, or
    // the API just took too long, we used to return `null` here —
    // which made `accountsProvider` value null, which cascaded into
    // `profileProvider` null, the chat list empty, and the header
    // flashing "Guest" with only the email visible (the email comes
    // from Supabase auth directly, not the API).
    //
    // Now we synthesise a minimum-viable AccountsData with just the
    // clientId we already resolved against Supabase. Profile loads,
    // chats fetch, the user sees themselves logged in. The next
    // refresh / network blink will populate businesses / staff.
    if (result == null) {
      _log('Falling back to Supabase-only AccountsData (clientId=$clientId)');
      result = AccountsData(
        clientId: clientId,
        businesses: const [],
        businessesStaff: const [],
      );
    }

    _log(
      'API result: clientId=${result.clientId}, '
      'businessId=${result.businessId}, '
      'isBusiness=${result.isBusiness}, '
      '${result.businesses.length} businesses, '
      '${result.businessesStaff.length} staff memberships',
    );

    // Force CLIENT (Personal) mode on every initial load — the API may
    // come back with `businessId` set when the user owns businesses, but
    // we want their default landing experience to be the client view
    // (chats with the businesses they hire from, profile, etc.). They
    // can still switch to a business via the account switcher whenever
    // they need to manage one of their businesses. Without this override
    // the ActiveAccountNotifier defaults to BusinessActiveAccount on
    // login, which lands the user on /client/overview-style screens
    // filtered by business_id and hides their personal chats.
    result = result.copyWith(
      businessId: () => null,
    );

    // Enrich staff data with real staff_ids from /staff/my
    if (result.businessesStaff.isNotEmpty) {
      result = await _enrichStaffIds(result);
    }

    return result;
  }

  /// Fetch /staff/my and merge real staff_ids into businessesStaff entries.
  Future<AccountsData> _enrichStaffIds(AccountsData accounts) async {
    try {
      final api = ref.read(apiClientProvider);
      final res = await api.get('/staff/my')
          .timeout(const Duration(seconds: 5));
      if (res == null || res['data'] == null) return accounts;

      final staffList = (res['data'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      _log('Got ${staffList.length} staff records from /staff/my');

      // Build a map: business_id → staff_id
      final staffByBusiness = <int, int>{};
      for (final staff in staffList) {
        final bizId = (staff['business_id'] as num?)?.toInt();
        final staffId = (staff['id'] as num?)?.toInt();
        if (bizId != null && staffId != null) {
          staffByBusiness[bizId] = staffId;
        }
      }

      // Update each StaffBusinessData with the real employeeId
      final enriched = accounts.businessesStaff.map((s) {
        final realId = staffByBusiness[s.businessId];
        if (realId != null) {
          _log('  Staff at biz ${s.businessId}: employeeId=$realId');
          return s.withEmployeeId(realId);
        }
        return s;
      }).toList();

      return accounts.copyWith(businessesStaff: enriched);
    } catch (e) {
      _log('Failed to enrich staff IDs: $e');
      return accounts;
    }
  }

  // ── Account switching (local, no API) ────────────────────────────────

  /// Switch to a business owner account. Clears employee state.
  void selectBusiness(int businessId) {
    _log('selectBusiness($businessId)');
    final current = state.valueOrNull;
    if (current == null) {
      _log('selectBusiness — not loaded, ignoring');
      return;
    }
    state = AsyncData(current.copyWith(
      businessId: () => businessId,
      employeeId: () => null,
      isStaff: false,
    ));
    _logActiveAccount();
  }

  /// Switch to client-only mode. Clears business and employee state.
  void selectClient() {
    _log('selectClient()');
    final current = state.valueOrNull;
    if (current == null) {
      _log('selectClient — not loaded, ignoring');
      return;
    }
    state = AsyncData(current.copyWith(
      businessId: () => null,
      employeeId: () => null,
      isStaff: false,
    ));
    _logActiveAccount();
  }

  /// Switch to employee/staff mode. Sets businessId to the business
  /// the user works at and employeeId to their staff record.
  /// Mirrors the API shape: is_staff=true, business_id=X.
  void selectEmployee(int employeeId, int businessId) {
    _log('selectEmployee(employeeId=$employeeId, businessId=$businessId)');
    final current = state.valueOrNull;
    if (current == null) {
      _log('selectEmployee — not loaded, ignoring');
      return;
    }
    state = AsyncData(current.copyWith(
      businessId: () => businessId,
      employeeId: () => employeeId,
      isStaff: true,
    ));
    _logActiveAccount();
  }

  /// Force a fresh fetch (e.g. after creating a new business).
  Future<void> refresh() async {
    _log('refresh()');
    ref.invalidateSelf();
  }

  // ── Private ──────────────────────────────────────────────────────────

  Future<AccountsData?> _fetchFromApi(int clientId) async {
    _log('GET /clients/accounts?client_id=$clientId');
    final api = ref.read(apiClientProvider);
    final response = await api.get(
      '/clients/accounts',
      queryParameters: {'client_id': clientId},
    );
    if (response == null) return null;
    final data = response['data'];
    if (data == null) return null;
    final result = AccountsData.fromJson(data as Map<String, dynamic>);
    debugPrint(
      '✅ AccountsNotifier: Got ${result.businesses.length} businesses via API',
    );
    return result;
  }
}

// ─── Derived providers ──────────────────────────────────────────────────────
// Read-through from accountsProvider. No own state.

/// The user's client_id. Null while loading or logged out.
final clientIdProvider = Provider<int?>((ref) {
  return ref.watch(accountsProvider).valueOrNull?.clientId;
});

/// The currently active business_id. Null = client-only mode.
final businessIdProvider = Provider<int?>((ref) {
  return ref.watch(accountsProvider).valueOrNull?.businessId;
});

/// True when in business owner mode (businessId set, NOT staff).
final isBusinessModeProvider = Provider<bool>((ref) {
  final a = ref.watch(accountsProvider).valueOrNull;
  return a != null && a.businessId != null && a.employeeId == null;
});

/// True when in employee/staff mode.
final isStaffModeProvider = Provider<bool>((ref) {
  return ref.watch(accountsProvider).valueOrNull?.employeeId != null;
});

/// The active employee/staff ID. Null if not in staff mode.
final activeEmployeeIdProvider = Provider<int?>((ref) {
  return ref.watch(accountsProvider).valueOrNull?.employeeId;
});

/// All businesses the user owns.
final userBusinessesProvider = Provider<List<BusinessDataMini>>((ref) {
  return ref.watch(accountsProvider).valueOrNull?.businesses ?? [];
});

/// Businesses where the user works as staff.
final userStaffBusinessesProvider = Provider<List<StaffBusinessData>>((ref) {
  return ref.watch(accountsProvider).valueOrNull?.businessesStaff ?? [];
});

/// The currently active business. Null if in client mode or not loaded.
final activeBusinessProvider = Provider<BusinessDataMini?>((ref) {
  final accounts = ref.watch(accountsProvider).valueOrNull;
  if (accounts == null || accounts.businessId == null) return null;
  return accounts.businesses.cast<BusinessDataMini?>().firstWhere(
    (b) => b!.id == accounts.businessId,
    orElse: () => null,
  );
});

/// Compat: true when in business OWNER mode (not employee/staff).
/// Matches old behavior where employee mode did NOT count as business mode.
final isBusinessAccountActiveProvider = Provider<bool>((ref) {
  final a = ref.watch(accountsProvider).valueOrNull;
  return a != null && a.businessId != null && a.employeeId == null;
});

// ─── Backward compatibility ──────────────────────────────────────────────────
// TODO: Migrate remaining consumer files, then remove these.

final activeAccountProvider =
    NotifierProvider<ActiveAccountNotifier, ActiveAccount>(
      ActiveAccountNotifier.new,
    );

class ActiveAccountNotifier extends Notifier<ActiveAccount> {
  static const _debug = true;

  void _log(String msg) {
    if (_debug) debugPrint('[ActiveAccount] $msg');
  }

  @override
  ActiveAccount build() {
    final accounts = ref.watch(accountsProvider).valueOrNull;
    if (accounts == null) {
      _log('ClientActiveAccount (no data)');
      return const ClientActiveAccount();
    }

    // Employee mode takes priority
    if (accounts.employeeId != null) {
      final staff = accounts.businessesStaff.cast<StaffBusinessData?>().firstWhere(
        (s) => s!.employeeId == accounts.employeeId,
        orElse: () => null,
      );
      _log('EmployeeActiveAccount: empId=${accounts.employeeId}');
      return EmployeeActiveAccount(
        employeeId: accounts.employeeId!,
        businessId: accounts.businessId ?? 0,
        employeeName: staff?.staffName ?? '',
        imageUrl: staff?.businessImage,
      );
    }

    // Business mode
    if (accounts.businessId != null) {
      final biz = accounts.businesses.cast<BusinessDataMini?>().firstWhere(
        (b) => b!.id == accounts.businessId,
        orElse: () =>
            accounts.businesses.isNotEmpty ? accounts.businesses.first : null,
      );
      if (biz != null) {
        _log('BusinessActiveAccount: ${biz.name} (id=${biz.id})');
        return BusinessActiveAccount(biz);
      }
    }

    _log('ClientActiveAccount');
    return const ClientActiveAccount();
  }

  void selectClient() {
    _log('selectClient() → forwarding to accountsProvider');
    ref.read(accountsProvider.notifier).selectClient();
  }

  void selectBusiness(BusinessDataMini business) {
    _log('selectBusiness(${business.name}) → forwarding to accountsProvider');
    ref.read(accountsProvider.notifier).selectBusiness(business.id);
  }

  void selectEmployee(EmployeeActiveAccount employee) {
    _log('selectEmployee(bizId=${employee.businessId}) → forwarding to accountsProvider');
    ref.read(accountsProvider.notifier).selectEmployee(
      employee.employeeId,
      employee.businessId,
    );
  }
}

final isEmployeeAccountActiveProvider = Provider<bool>((ref) {
  return ref.watch(activeAccountProvider) is EmployeeActiveAccount;
});

final activeEmployeeAccountProvider = Provider<EmployeeActiveAccount?>((ref) {
  final account = ref.watch(activeAccountProvider);
  return account is EmployeeActiveAccount ? account : null;
});
