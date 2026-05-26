import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:connek_frontend/core/network/api_client.dart';
import 'package:connek_frontend/core/services/realtime_events_service.dart';
import 'package:connek_frontend/features/chat/presentation/providers/greg_provider.dart'
    show currentBusinessIdProvider;

/// Métricas agregadas del negocio para el Social hub.
/// - Vistas al perfil
/// - Cuenta de servicios / eventos / reservas
/// - Ingresos del mes
/// - Vistas de servicios
///
/// Real-time: se invalida automáticamente cuando llega un evento relevante
/// del backend (`post_*`, `service_*`, `event_*`, `booking_*`, `profile_view_*`).
class BusinessMetrics {
  final int profileViews;
  final int servicesCount;
  final int serviceViews;
  final int eventsCount;
  final int upcomingEvents;
  final int totalAttendees;
  final int totalBookings;
  final double monthEarnings;

  const BusinessMetrics({
    this.profileViews = 0,
    this.servicesCount = 0,
    this.serviceViews = 0,
    this.eventsCount = 0,
    this.upcomingEvents = 0,
    this.totalAttendees = 0,
    this.totalBookings = 0,
    this.monthEarnings = 0.0,
  });

  factory BusinessMetrics.fromJson(Map<String, dynamic> json) {
    num? _n(dynamic v) {
      if (v == null) return null;
      if (v is num) return v;
      return num.tryParse(v.toString());
    }

    return BusinessMetrics(
      profileViews: _n(json['profile_views'])?.toInt() ?? 0,
      servicesCount: _n(json['services_count'])?.toInt() ?? 0,
      serviceViews: _n(json['service_views'])?.toInt() ?? 0,
      eventsCount: _n(json['events_count'])?.toInt() ?? 0,
      upcomingEvents: _n(json['upcoming_events'])?.toInt() ?? 0,
      totalAttendees: _n(json['total_attendees'])?.toInt() ?? 0,
      totalBookings: _n(json['total_bookings'])?.toInt() ?? 0,
      monthEarnings: _n(json['month_earnings'])?.toDouble() ?? 0.0,
    );
  }

  static const empty = BusinessMetrics();
}

final businessMetricsProvider =
    FutureProvider.autoDispose<BusinessMetrics>((ref) async {
  final businessId = await ref.watch(currentBusinessIdProvider.future);
  if (businessId == null) return BusinessMetrics.empty;

  // Subscribe to any event that could change metrics: invalidate on each.
  final rt = ref.watch(realtimeEventsProvider);
  final sub = rt.genericEvents.listen((e) {
    final t = e.type;
    if (t.startsWith('post_') ||
        t.startsWith('service_') ||
        t.startsWith('event_') ||
        t.startsWith('booking_') ||
        t.startsWith('profile_view')) {
      ref.invalidateSelf();
    }
  });
  // Also post events
  final postSub = rt.postEvents.listen((_) => ref.invalidateSelf());
  ref.onDispose(() {
    sub.cancel();
    postSub.cancel();
  });

  final api = ref.read(apiClientProvider);
  try {
    final res = await api.get(
      '/business/$businessId/metrics',
      queryParameters: null,
    );
    final data = (res is Map && res['data'] != null) ? res['data'] : res;
    if (data is Map<String, dynamic>) {
      return BusinessMetrics.fromJson(data);
    }
    if (data is Map) {
      return BusinessMetrics.fromJson(Map<String, dynamic>.from(data));
    }
  } catch (e) {
    debugPrint('businessMetricsProvider error: $e');
  }
  return BusinessMetrics.empty;
});
