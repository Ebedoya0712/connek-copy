import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/network/api_client.dart';
import '../../../../features/auth/providers/accounts_provider.dart';
import '../../../leads/models/lead_model.dart';
import 'business_provider.dart';

// ── Model ─────────────────────────────────────────────────────────────────────

class BusinessOverviewSummary {
  final int upcomingBookingsCount;
  final double lastMonthEarnings;
  final List<Map<String, dynamic>> upcomingBookings;

  /// Leads with status 'pending' that the business still needs to follow up on.
  final List<Lead> pendingLeads;

  const BusinessOverviewSummary({
    required this.upcomingBookingsCount,
    required this.lastMonthEarnings,
    required this.upcomingBookings,
    required this.pendingLeads,
  });

  static const empty = BusinessOverviewSummary(
    upcomingBookingsCount: 0,
    lastMonthEarnings: 0,
    upcomingBookings: [],
    pendingLeads: [],
  );
}

// ── Notifier ──────────────────────────────────────────────────────────────────

class BusinessOverviewNotifier extends AsyncNotifier<BusinessOverviewSummary> {
  RealtimeChannel? _subscription;

  Future<double> _computeLastMonthEarnings(
    SupabaseClient db,
    int businessId,
    DateTime firstOfLastMonth,
    DateTime firstOfThisMonth,
  ) async {
    const candidateColumns = <String>[
      'price_cents',
      'amount_cents',
      'price',
      'amount',
      'total',
      'total_amount',
    ];

    for (final column in candidateColumns) {
      try {
        final rows = await db
            .from('bookings')
            .select(column)
            .eq('business_id', businessId)
            .eq('status', 'completed')
            .gte('updated_at', firstOfLastMonth.toIso8601String())
            .lt('updated_at', firstOfThisMonth.toIso8601String());

        double sum = 0;
        for (final row in rows) {
          final value = (row[column] as num?)?.toDouble() ?? 0.0;
          sum += column.endsWith('_cents') ? (value / 100.0) : value;
        }
        return sum;
      } catch (_) {
        continue;
      }
    }

    return 0;
  }

  @override
  FutureOr<BusinessOverviewSummary> build() async {
    final business = ref.watch(activeBusinessProvider);

    // activeBusinessProvider is null when accountsProvider hasn't resolved yet
    // OR when user is in client mode.
    if (business == null) return BusinessOverviewSummary.empty;

    ref.onDispose(() {
      _subscription?.unsubscribe();
    });

    _subscription ??= Supabase.instance.client.channel('public:business_overview_${business.id}')
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'bookings',
        callback: (payload) => ref.invalidateSelf(),
      )
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'leads',
        callback: (payload) => ref.invalidateSelf(),
      )
      .subscribe();

    final api = ref.read(apiClientProvider);
    final now = DateTime.now();

    // ── 1. Bookings (sell side) — filter upcoming on client ───────────────
    final upcomingBookings = <Map<String, dynamic>>[];
    try {
      final res = await api.get(
        '/bookings/business/${business.id}',
        queryParameters: {'side': 'sell'},
      );
      if (res != null && res['success'] == true) {
        final data = res['data'];
        if (data is List) {
          for (final raw in data.whereType<Map>()) {
            final m = Map<String, dynamic>.from(raw);
            final status = (m['status'] ?? '').toString().toLowerCase();
            // Include pending/confirmed/accepted/scheduled/in_progress
            final isActive =
                status == 'pending' ||
                status == 'confirmed' ||
                status == 'accepted' ||
                status == 'scheduled' ||
                status == 'in_progress';
            if (!isActive) continue;
            // Must not be in the past by more than 1 hour
            final startStr = m['start_time_utc'] as String?;
            if (startStr != null) {
              final start = DateTime.tryParse(startStr);
              if (start != null &&
                  start.isBefore(now.subtract(const Duration(hours: 1)))) {
                continue;
              }
            }
            upcomingBookings.add(m);
          }
          // Sort ascending by start time
          upcomingBookings.sort((a, b) {
            final aStr = a['start_time_utc'] as String? ?? '';
            final bStr = b['start_time_utc'] as String? ?? '';
            return aStr.compareTo(bStr);
          });
        }
      }
    } catch (e) {
      debugPrint('⚠️ BusinessOverview: bookings fetch failed: $e');
    }

    // ── 2. Pending leads — via GET /leads/business/{id} ───────────────────
    List<Lead> pendingLeads = [];
    try {
      final dash = await ref.watch(businessProvider.future);
      pendingLeads = dash.recentLeads
          .where((l) => l.status.toLowerCase() == 'pending')
          .toList();
    } catch (e) {
      debugPrint('⚠️ BusinessOverview: leads fetch failed: $e');
    }

    // ── 2b. Bookings fallback — query Supabase directly if API failed ─────
    if (upcomingBookings.isEmpty) {
      try {
        final db = Supabase.instance.client;
        final cutoff = now.subtract(const Duration(hours: 1)).toIso8601String();
        final rows = await db
            .from('bookings')
            .select('id, status, start_time_utc, resource_id, client_id')
            .eq('business_id', business.id)
            .inFilter('status', [
              'pending',
              'confirmed',
              'accepted',
              'scheduled',
              'in_progress',
            ])
            .gte('start_time_utc', cutoff)
            .order('start_time_utc');
        for (final row in rows) {
          upcomingBookings.add(Map<String, dynamic>.from(row as Map));
        }
      } catch (e) {
        debugPrint(
          '⚠️ BusinessOverview: bookings Supabase fallback failed: $e',
        );
      }
    }

    // ── 3. Month earnings — calculated from Supabase completed bookings ───
    double lastMonthEarnings = 0;
    try {
      final db = Supabase.instance.client;
      final firstOfLastMonth = DateTime(now.year, now.month - 1, 1);
      final firstOfThisMonth = DateTime(now.year, now.month, 1);
      lastMonthEarnings = await _computeLastMonthEarnings(
        db,
        business.id,
        firstOfLastMonth,
        firstOfThisMonth,
      );
    } catch (e) {
      debugPrint('⚠️ BusinessOverview: earnings calc failed: $e');
    }

    return BusinessOverviewSummary(
      upcomingBookingsCount: upcomingBookings.length,
      lastMonthEarnings: lastMonthEarnings,
      upcomingBookings: upcomingBookings,
      pendingLeads: pendingLeads,
    );
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    ref.invalidateSelf();
  }
}

final businessOverviewProvider =
    AsyncNotifierProvider<BusinessOverviewNotifier, BusinessOverviewSummary>(
      BusinessOverviewNotifier.new,
    );
