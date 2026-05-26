import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../settings/providers/profile_provider.dart';
import '../../../features/booking/providers/booking_provider.dart';
import '../../../features/booking/models/booking_model.dart' as bm;
import 'client_requests_provider.dart';

class ClientDashboardSummary {
  final ClientProfileSummary profile;
  final ClientStatsSummary stats;
  final List<dynamic> upcomingBookings;
  final List<dynamic> recentTransactions;
  final List<Map<String, dynamic>> activeRequests;

  ClientDashboardSummary({
    required this.profile,
    required this.stats,
    required this.upcomingBookings,
    required this.recentTransactions,
    required this.activeRequests,
  });
}

class ClientProfileSummary {
  final String name;
  final int id;
  final int balanceCents;
  final int totalSpentCents;
  final int monthlySpentCents;
  final int cnkBalance;

  ClientProfileSummary({
    required this.name,
    required this.id,
    required this.balanceCents,
    required this.totalSpentCents,
    this.monthlySpentCents = 0,
    this.cnkBalance = 0,
  });
}

class ClientStatsSummary {
  final int activeRequestsCount;
  final int pendingBookingsCount;
  final int completedBookingsCount;

  ClientStatsSummary({
    required this.activeRequestsCount,
    required this.pendingBookingsCount,
    required this.completedBookingsCount,
  });
}

class ClientDashboardNotifier extends AsyncNotifier<ClientDashboardSummary> {
  @override
  FutureOr<ClientDashboardSummary> build() async {
    final profile = ref.watch(profileProvider);
    final requestsAsync = ref.watch(clientRequestsProvider);
    final bookingsAsync = ref.watch(bookingListProvider('client'));

    if (profile.isLoading || profile.value == null) {
      // Profile not loaded yet (waiting for accountsProvider) — return empty summary
      return ClientDashboardSummary(
        profile: ClientProfileSummary(
          name: '',
          id: 0,
          balanceCents: 0,
          totalSpentCents: 0,
        ),
        stats: ClientStatsSummary(
          activeRequestsCount: 0,
          pendingBookingsCount: 0,
          completedBookingsCount: 0,
        ),
        upcomingBookings: [],
        recentTransactions: [],
        activeRequests: [],
      );
    }

    final requests = requestsAsync.value ?? [];
    final bookings = bookingsAsync.value ?? [];
    final now = DateTime.now();

    // ── Stats derived from live providers ─────────────────────────────────────
    final activeRequests = requests
        .where((r) {
          final s = r.status.toLowerCase();
          return s == 'pending' || s == 'active' || s == 'confirmed';
        })
        .toList();

    final pendingBookingsCount = bookings
        .where((b) =>
            (b.status == bm.BookingStatus.pending ||
                b.status == bm.BookingStatus.confirmed) &&
            b.date.isAfter(now.subtract(const Duration(hours: 1))))
        .length;

    final completedBookingsCount = bookings
        .where((b) => b.status == bm.BookingStatus.completed)
        .length;

    // ── Monthly spend from completed bookings this calendar month ─────────────
    final firstOfMonth = DateTime(now.year, now.month, 1);
    final monthlySpentCents = (bookings
            .where((b) =>
                b.status == bm.BookingStatus.completed &&
                b.date.isAfter(firstOfMonth))
            .fold<double>(0, (sum, b) => sum + b.price) *
        100)
        .round();

    // ── Upcoming bookings sorted by date ──────────────────────────────────────
    final upcomingList = bookings
        .where((b) =>
            (b.status == bm.BookingStatus.pending ||
                b.status == bm.BookingStatus.confirmed) &&
            b.date.isAfter(now.subtract(const Duration(hours: 1))))
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    // ── Top 3 active requests as raw maps for the Overview _RequestRow ─────────
    final activeRequestMaps = activeRequests.take(3).map((r) {
      // Prefer service name → message → title as display label
      final displayTitle = r.role.isNotEmpty && r.role != 'Service'
          ? r.role
          : r.title.isNotEmpty && r.title != 'Service Request'
              ? r.title
              : r.message.isNotEmpty
                  ? r.message
                  : null;
      return <String, dynamic>{
        'id': r.id,
        'description': displayTitle,
        'title': r.title,
        'status': r.status,
        'created_at': r.createdAt.toIso8601String(),
      };
    }).toList();

    return ClientDashboardSummary(
      profile: ClientProfileSummary(
        name: profile.value!.firstName.isNotEmpty
            ? profile.value!.firstName
            : 'Usuario',
        id: profile.value!.id,
        balanceCents: 0,
        totalSpentCents: (bookings
                    .where((b) => b.status == bm.BookingStatus.completed)
                    .fold<double>(0, (sum, b) => sum + b.price) *
                100)
            .round(),
        monthlySpentCents: monthlySpentCents,
        cnkBalance: 0,
      ),
      stats: ClientStatsSummary(
        activeRequestsCount: activeRequests.length,
        pendingBookingsCount: pendingBookingsCount,
        completedBookingsCount: completedBookingsCount,
      ),
      upcomingBookings: upcomingList,
      recentTransactions: [],
      activeRequests: activeRequestMaps,
    );
  }

  Future<void> refresh() async {
    ref.invalidate(clientRequestsProvider);
    ref.invalidate(bookingListProvider('client'));
    ref.invalidateSelf();
  }
}

final clientDashboardProvider =
    AsyncNotifierProvider<ClientDashboardNotifier, ClientDashboardSummary>(() {
      return ClientDashboardNotifier();
    });

// ── Active Projects for the Client ────────────────────────────────────────────

class ClientActiveProject {
  final int id;
  final String name;
  final String status;
  final int progressPct;
  final String coverEmoji;
  final String color;
  final String? description;
  final List<_ClientMilestone> milestones;

  ClientActiveProject({
    required this.id,
    required this.name,
    required this.status,
    required this.progressPct,
    required this.coverEmoji,
    required this.color,
    this.description,
    required this.milestones,
  });

  int get completedMilestones => milestones.where((m) => m.isCompleted).length;
  int get totalMilestones => milestones.length;
}

class _ClientMilestone {
  final String title;
  final bool isCompleted;
  final String? dueDate;

  const _ClientMilestone({
    required this.title,
    required this.isCompleted,
    this.dueDate,
  });
}

final clientActiveProjectsProvider =
    FutureProvider.autoDispose<List<ClientActiveProject>>((ref) async {
  final profile = ref.watch(profileProvider).valueOrNull;
  if (profile == null) return [];

  final db = Supabase.instance.client;
  final clientId = profile.id;

  // 1. Get all business_clients IDs linked to this client
  final bcRows = await db
      .from('business_clients')
      .select('id')
      .eq('client_id', clientId);

  final bcIds = (bcRows as List)
      .map((r) => (r['id'] as num).toInt())
      .toList();

  if (bcIds.isEmpty) return [];

  // 2. Fetch active/planning projects for those business_clients
  final projectRows = await db
      .from('projects')
      .select('id, name, status, progress_pct, cover_emoji, color, description, project_milestones(title, is_completed, due_date, sort_order)')
      .filter('business_client_id', 'in', '(${bcIds.join(',')})')
      .filter('status', 'in', '(active,planning)')
      .order('updated_at', ascending: false)
      .limit(5);

  return (projectRows as List).map((p) {
    final rawMilestones = (p['project_milestones'] as List? ?? []);
    rawMilestones.sort((a, b) =>
        ((a['sort_order'] as num? ?? 0).toInt())
            .compareTo((b['sort_order'] as num? ?? 0).toInt()));
    final milestones = rawMilestones
        .map((m) => _ClientMilestone(
              title: m['title'] as String? ?? '',
              isCompleted: m['is_completed'] as bool? ?? false,
              dueDate: m['due_date'] as String?,
            ))
        .toList();

    return ClientActiveProject(
      id: (p['id'] as num).toInt(),
      name: p['name'] as String? ?? 'Proyecto',
      status: p['status'] as String? ?? 'active',
      progressPct: (p['progress_pct'] as num? ?? 0).toInt(),
      coverEmoji: p['cover_emoji'] as String? ?? '📁',
      color: p['color'] as String? ?? '#6366F1',
      description: p['description'] as String?,
      milestones: milestones,
    );
  }).toList();
});
