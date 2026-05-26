import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';
import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/core/utils/display_name.dart';
import 'package:connek_frontend/features/auth/providers/auth_provider.dart';
import 'package:connek_frontend/features/booking/models/booking_model.dart' as bm;
import 'package:connek_frontend/features/booking/providers/booking_provider.dart';
import 'package:connek_frontend/features/buy/providers/client_dashboard_provider.dart';
import 'package:connek_frontend/features/buy/providers/client_requests_provider.dart';
import 'package:connek_frontend/features/settings/providers/profile_provider.dart';

/// Tab activo del overview ('bookings' | 'requests').
final _overviewTabProvider = StateProvider<String>((ref) => 'bookings');

/// # ClientDashboardOverview
///
/// Home del cliente. Composicion con DS + experiencia pulida:
///
/// - Header con avatar + saludo personalizado + bell de notificaciones.
/// - Stats: gasto del mes (big card) + active requests + upcoming bookings.
/// - Toggle Bookings/Opportunities con `AnimatedSwitcher`.
/// - Lista (preview de 3 items) con `DsActionListCard`.
/// - Seccion "Proyectos activos".
/// - Pull-to-refresh para actualizar dashboard + bookings + requests.
/// - Skeleton loaders mientras carga.
class ClientDashboardOverview extends ConsumerWidget {
  const ClientDashboardOverview({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(_overviewTabProvider);
    final dashboardAsync = ref.watch(clientDashboardProvider);
    final profile = ref.watch(profileProvider).value;
    final bookingsAsync = ref.watch(bookingListProvider('client'));
    final requestsAsync = ref.watch(clientRequestsProvider);
    final locale = ref.watch(localeProvider);

    final dashboard = dashboardAsync.valueOrNull;
    final allBookings = bookingsAsync.valueOrNull ?? const <bm.BookingModel>[];
    final allRequests = requestsAsync.valueOrNull ?? const <dynamic>[];
    final isLoading = dashboardAsync.isLoading ||
        bookingsAsync.isLoading ||
        requestsAsync.isLoading;

    // Display name con fallback chain (firstName → name → email local-part)
    // — el mismo helper que usa la profile page para que ambas pantallas
    // muestren exactamente el mismo nombre.
    final displayName = resolveDisplayName(profile: profile);

    // Foto de perfil con fallback chain:
    //  1. profile.photoId — la que el usuario subio en Connek (resuelta
    //     a URL publica por el ProfileRepository).
    //  2. avatar_url del user_metadata — OAuth Google/Facebook ya viene
    //     con la foto del proveedor.
    //  3. picture del user_metadata — algunos OAuth (Microsoft, Apple)
    //     usan este campo en lugar de avatar_url.
    //  → si ninguno existe, _GreetingRow cae a la inicial.
    final authUser = ref.watch(currentUserProvider);
    final meta = authUser?.userMetadata ?? const <String, dynamic>{};
    final photoUrl = profile?.photoId
        ?? meta['avatar_url'] as String?
        ?? meta['picture'] as String?;
    final monthlySpent = dashboard?.profile.monthlySpentCents ?? 0;
    final activeReq = dashboard?.stats.activeRequestsCount ?? 0;
    final upcomingCount = dashboard?.stats.pendingBookingsCount ?? 0;
    final upcomingBookings = _upcoming(allBookings);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(clientDashboardProvider);
          ref.invalidate(bookingListProvider('client'));
          ref.invalidate(clientRequestsProvider);
          // Esperamos a que terminen los providers para que el spinner
          // se quede mientras la red trae datos nuevos. Tragamos errores
          // porque la UI ya tiene su propio AsyncValue.error handling.
          await Future.wait([
            _safe(ref.read(clientDashboardProvider.future)),
            _safe(ref.read(bookingListProvider('client').future)),
            _safe(ref.read(clientRequestsProvider.future)),
          ]);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: const EdgeInsets.fromLTRB(
            CkSpacing.sp5,
            0,
            CkSpacing.sp5,
            100,
          ),
          children: [
            const EmptySpace(),
            const SizedBox(height: CkSpacing.sp4),

            // ── Greeting row: avatar + name (bell vive en el header
            //    global de AppLayout, asi que aqui NO lo duplicamos) ────
            _GreetingRow(
              displayName: displayName,
              photoUrl: photoUrl,
              onAvatarTap: () => context.push('/profile'),
            ),
            const SizedBox(height: CkSpacing.sp6),

            // ── Stats ──────────────────────────────────────────────────
            DsBigStatCard(
              icon: HugeIcons.strokeRoundedCreditCard,
              value: _formatCurrency(monthlySpent),
              label: 'Spending this month',
              onTap: () => context.push('/client/wallet'),
            ),
            const SizedBox(height: CkSpacing.sp4),
            Row(
              children: [
                Expanded(
                  child: DsMiniStatCard(
                    icon: HugeIcons.strokeRoundedFlash,
                    value: '$activeReq',
                    label: 'Active request',
                    onTap: () => context.go('/client/requests'),
                  ),
                ),
                const SizedBox(width: CkSpacing.sp4),
                Expanded(
                  child: DsMiniStatCard(
                    icon: HugeIcons.strokeRoundedCalendar03,
                    value: '$upcomingCount',
                    label: 'Upcoming bookings',
                    onTap: () => context.go('/client/booking'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: CkSpacing.sp6),

            // ── Toggle Bookings / Opportunities ────────────────────────
            DsCountToggle(
              selected: tab,
              left: DsToggleSide(
                value: 'bookings',
                label: 'Bookings',
                count: upcomingBookings.length,
              ),
              right: DsToggleSide(
                value: 'requests',
                label: 'Opportunities',
                count: allRequests.length,
              ),
              onChange: (v) =>
                  ref.read(_overviewTabProvider.notifier).state = v,
            ),
            const SizedBox(height: CkSpacing.sp5),

            // ── Lista (preview de 3) con transicion animada ───────────
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, animation) {
                final slide = Tween<Offset>(
                  begin: const Offset(0.04, 0),
                  end: Offset.zero,
                ).animate(animation);
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(position: slide, child: child),
                );
              },
              layoutBuilder: (current, prev) => Stack(
                alignment: Alignment.topCenter,
                children: [...prev, ?current],
              ),
              child: KeyedSubtree(
                key: ValueKey(tab),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: tab == 'bookings'
                      ? _buildBookingsList(
                          context, isLoading, upcomingBookings, locale)
                      : _buildRequestsList(
                          context, isLoading, allRequests),
                ),
              ),
            ),
            const SizedBox(height: CkSpacing.sp8),

            // ── Active projects ────────────────────────────────────────
            const DsSectionHeader(text: 'Proyectos activos'),
            const SizedBox(height: CkSpacing.sp4),
            ..._buildActiveProjects(context, isLoading, allRequests),
          ],
        ),
      ),
    );
  }

  // ── Builders ─────────────────────────────────────────────────────

  List<Widget> _buildBookingsList(
    BuildContext context,
    bool isLoading,
    List<bm.BookingModel> bookings,
    String locale,
  ) {
    if (isLoading && bookings.isEmpty) return _skeletonList(3);
    if (bookings.isEmpty) {
      return const [DsEmptyState(text: 'No tienes reservas próximas')];
    }
    return [
      for (final b in bookings.take(3)) ...[
        DsActionListCard(
          leading: DsActionLeadingAvatar(
            imageUrl: b.agent.image.isNotEmpty ? b.agent.image : null,
            fallbackText: b.agent.name.isNotEmpty ? b.agent.name : b.serviceName,
          ),
          title: b.agent.name.isNotEmpty ? b.agent.name : b.serviceName,
          subtitle: b.serviceName,
          footerIcon: HugeIcons.strokeRoundedCalendar03,
          footerText: _formatBookingDate(b.date, locale),
          trailing: const DsActionTrailingChevron(),
          onTap: () => context.go('/client/booking?id=${b.id}'),
        ),
        const SizedBox(height: CkSpacing.sp4),
      ],
    ];
  }

  List<Widget> _buildRequestsList(
    BuildContext context,
    bool isLoading,
    List<dynamic> requests,
  ) {
    if (isLoading && requests.isEmpty) return _skeletonList(3);
    if (requests.isEmpty) {
      return const [DsEmptyState(text: 'No tienes solicitudes activas')];
    }
    return [
      for (final r in requests.take(3)) ...[
        DsActionListCard(
          leading: const DsActionLeadingIconSquare(
            icon: HugeIcons.strokeRoundedFolder01,
          ),
          title: _safeString(r, 'title') ?? 'Solicitud',
          subtitle: _safeString(r, 'serviceTitle') ??
              _safeString(r, 'role') ??
              'Servicio',
          footerIcon: HugeIcons.strokeRoundedDashboardSquare01,
          footerText: _safeString(r, 'status') ?? 'Pendiente',
          trailing: const DsActionTrailingChevron(),
          onTap: () {
            final id = _safeString(r, 'id');
            if (id != null) context.push('/client/request/$id');
          },
        ),
        const SizedBox(height: CkSpacing.sp4),
      ],
    ];
  }

  List<Widget> _buildActiveProjects(
    BuildContext context,
    bool isLoading,
    List<dynamic> requests,
  ) {
    if (isLoading && requests.isEmpty) return _skeletonList(2);
    final actives = requests.where((r) {
      final status = _safeString(r, 'status')?.toLowerCase() ?? '';
      return status != 'completed' && status != 'cancelled';
    }).take(4).toList();

    if (actives.isEmpty) {
      return const [DsEmptyState(text: 'No tienes proyectos activos')];
    }
    return [
      for (final r in actives) ...[
        DsActionListCard(
          leading: const DsActionLeadingIconSquare(
            icon: HugeIcons.strokeRoundedFolder01,
            iconColor: CkColors.info500,
          ),
          title: _safeString(r, 'title') ?? 'Proyecto',
          subtitle: _safeString(r, 'serviceTitle') ?? 'Servicio',
          footerIcon: HugeIcons.strokeRoundedBuilding01,
          footerText: _safeString(r, 'businessName') ?? 'Sin negocio',
          trailing: const DsActionTrailingChevron(),
          onTap: () {
            final id = _safeString(r, 'id');
            if (id != null) context.push('/client/request/$id');
          },
        ),
        const SizedBox(height: CkSpacing.sp4),
      ],
    ];
  }

  List<Widget> _skeletonList(int count) => [
        for (int i = 0; i < count; i++) ...[
          const DsActionListCardSkeleton(),
          const SizedBox(height: CkSpacing.sp4),
        ],
      ];

  // ── Helpers ──────────────────────────────────────────────────────

  // Envuelve un Future<T> para que `Future.wait` no aborte la refresh
  // si uno de los providers lanza error — la UI ya tiene su propio
  // AsyncValue.error path, no necesitamos propagar aqui.
  static Future<void> _safe(Future<dynamic> f) async {
    try {
      await f;
    } catch (_) {}
  }

  static List<bm.BookingModel> _upcoming(List<bm.BookingModel> all) {
    final now = DateTime.now();
    return all
        .where((b) =>
            b.date.isAfter(now.subtract(const Duration(hours: 1))) &&
            (b.status == bm.BookingStatus.pending ||
                b.status == bm.BookingStatus.confirmed))
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
  }

  String _formatCurrency(int cents) {
    final amount = cents / 100;
    return NumberFormat.currency(symbol: '\$', decimalDigits: 2).format(amount);
  }

  String _formatBookingDate(DateTime d, String locale) {
    final months = locale.startsWith('es')
        ? ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic']
        : ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final hh = d.hour.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    return '${months[d.month - 1]} ${d.day}, ${d.year} at $hh:$mm';
  }

  String? _safeString(dynamic obj, String key) {
    try {
      if (obj is Map) return obj[key]?.toString();
      final v = obj as dynamic;
      switch (key) {
        case 'id':
          return v.id?.toString();
        case 'title':
          return v.title?.toString();
        case 'serviceTitle':
          return v.serviceTitle?.toString();
        case 'role':
          return v.role?.toString();
        case 'status':
          return v.status?.toString();
        case 'imageUrl':
          return v.imageUrl?.toString();
        case 'businessName':
          return v.businessName?.toString();
        case 'businessImageUrl':
          return v.businessImageUrl?.toString();
      }
    } catch (_) {}
    return null;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Greeting row — avatar + nombre + bell de notificaciones
// ─────────────────────────────────────────────────────────────────────────────

class _GreetingRow extends StatelessWidget {
  final String displayName;
  final String? photoUrl;
  final VoidCallback onAvatarTap;

  const _GreetingRow({
    required this.displayName,
    required this.photoUrl,
    required this.onAvatarTap,
  });

  bool get _hasUsablePhoto =>
      photoUrl != null &&
      photoUrl!.isNotEmpty &&
      (photoUrl!.startsWith('http://') || photoUrl!.startsWith('https://'));

  /// Primer caracter del displayName ya resuelto (firstName → name →
  /// email local-part → 'Tú'). Nunca cae a 'C' literal.
  String get _initial {
    final clean = displayName.trim();
    return clean.isNotEmpty ? clean[0].toUpperCase() : 'U';
  }

  String _timeGreeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 19) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final muted =
        isDark ? CkColors.neutral0.withValues(alpha: 0.5) : CkColors.neutral500;

    return Row(
      children: [
        // Avatar — foto de perfil real cuando esta disponible, fallback a
        // initial sobre gradient. El anillo gradient siempre se ve.
        Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onAvatarTap,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [CkColors.primary500, CkColors.secondary500],
                ),
              ),
              child: ClipOval(
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: _hasUsablePhoto
                      ? CachedNetworkImage(
                          imageUrl: photoUrl!,
                          fit: BoxFit.cover,
                          placeholder: (_, _) =>
                              Container(color: CkColors.neutral100),
                          errorWidget: (_, _, _) => _initialsFallback(),
                        )
                      : _initialsFallback(),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: CkSpacing.sp4),

        // Greeting + name
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _timeGreeting(),
                style: TextStyle(
                  fontFamily: 'GoogleSansFlex',
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: muted,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: CkSpacing.sp1),
              Text(
                displayName.isEmpty ? 'Welcome' : displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'GoogleSansFlex',
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: fg,
                  height: 1.1,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _initialsFallback() {
    return Container(
      color: CkColors.secondary500,
      alignment: Alignment.center,
      child: Text(
        _initial,
        style: const TextStyle(
          fontFamily: 'GoogleSansFlex',
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: CkColors.neutral0,
        ),
      ),
    );
  }
}
