import 'dart:async';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:intl/intl.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../features/booking/models/booking_model.dart';
import '../../../features/booking/providers/booking_provider.dart';
import '../../../core/theme/locale_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BookingTrackingPage extends ConsumerStatefulWidget {
  final String bookingId;
  final BookingModel? booking;
  final String viewerRole; // 'client' | 'business'

  const BookingTrackingPage({
    super.key,
    required this.bookingId,
    this.booking,
    this.viewerRole = 'client',
  });

  @override
  ConsumerState<BookingTrackingPage> createState() =>
      _BookingTrackingPageState();
}

class _BookingTrackingPageState extends ConsumerState<BookingTrackingPage> {
  Timer? _gpsPingTimer;
  Map<String, dynamic>? _latestClientGpsPing;
  Map<String, dynamic>? _latestBusinessGpsPing;
  bool _gpsPermissionGranted = false;
  // Circuit breaker: stop hammering the GPS endpoints after a few
  // consecutive failures (e.g. backend doesn't expose them yet) so we
  // don't spam logs + drain battery + waste cellular data on a 30s loop.
  int _gpsConsecutiveFailures = 0;
  bool _gpsDisabled = false;
  static const int _gpsFailureThreshold = 3;

  @override
  void initState() {
    super.initState();
    _initGps();
  }

  @override
  void dispose() {
    _gpsPingTimer?.cancel();
    super.dispose();
  }

  /// True when this booking does NOT require physical presence — service is
  /// online / virtual / remote. Skip GPS entirely in that case.
  bool _isOnlineService(BookingModel? bk) {
    final loc = (bk?.location ?? '').toLowerCase().trim();
    return loc.isEmpty ||
        loc == 'online' ||
        loc == 'en línea' ||
        loc == 'en linea' ||
        loc == 'virtual' ||
        loc == 'remote' ||
        loc.contains('zoom') ||
        loc.contains('meet') ||
        loc.contains('http');
  }

  Future<void> _initGps() async {
    // Wait one frame so we can read the booking from the provider — if the
    // service is online we never need GPS.
    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;
    final booking =
        ref.read(bookingDetailsProvider(widget.bookingId)).valueOrNull;
    if (booking != null && _isOnlineService(booking)) {
      _gpsDisabled = true;
      return;
    }

    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always) {
        setState(() => _gpsPermissionGranted = true);
        _startGpsPingTimer();
      }
    } catch (_) {}
    _fetchLatestGpsPings();
  }

  void _startGpsPingTimer() {
    _gpsPingTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_gpsDisabled) {
        _gpsPingTimer?.cancel();
        return;
      }
      _tickGps();
    });
    _tickGps(); // Tick immediately
  }

  Future<void> _tickGps() async {
    if (_gpsDisabled) return;
    await _sendGpsPing();
    await _fetchLatestGpsPings();
  }

  void _registerGpsFailure(String label, Object error) {
    _gpsConsecutiveFailures++;
    if (_gpsConsecutiveFailures >= _gpsFailureThreshold) {
      _gpsDisabled = true;
      _gpsPingTimer?.cancel();
      debugPrint(
        '🛰️ GPS disabled after $_gpsFailureThreshold consecutive '
        '$label failures — endpoint likely unavailable.',
      );
    }
  }

  Future<void> _sendGpsPing() async {
    if (!_gpsPermissionGranted || _gpsDisabled) return;
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      final service = ref.read(bookingServiceProvider);
      await service.sendGpsPing(
        widget.bookingId,
        lat: pos.latitude,
        lng: pos.longitude,
        role: widget.viewerRole,
        accuracyM: pos.accuracy,
      );
      _gpsConsecutiveFailures = 0;
    } catch (e) {
      _registerGpsFailure('ping', e);
    }
  }

  Future<void> _fetchLatestGpsPings() async {
    if (_gpsDisabled) return;
    final service = ref.read(bookingServiceProvider);
    Map<String, dynamic>? clientPing;
    Map<String, dynamic>? businessPing;
    try {
      clientPing = await service.getLatestGpsPing(
        widget.bookingId,
        role: 'client',
      );
      businessPing = await service.getLatestGpsPing(
        widget.bookingId,
        role: 'business',
      );
      _gpsConsecutiveFailures = 0;
    } catch (e) {
      _registerGpsFailure('fetch', e);
      return;
    }
    if (!mounted) return;
    setState(() {
      _latestClientGpsPing = clientPing;
      _latestBusinessGpsPing = businessPing;
    });
  }

  LatLng? _latLngFromPing(Map<String, dynamic>? ping) {
    if (ping == null) return null;
    final latRaw = ping['lat'];
    final lngRaw = ping['lng'];
    final lat = latRaw is num
        ? latRaw.toDouble()
        : double.tryParse(latRaw?.toString() ?? '');
    final lng = lngRaw is num
        ? lngRaw.toDouble()
        : double.tryParse(lngRaw?.toString() ?? '');
    if (lat == null || lng == null) return null;
    return LatLng(lat, lng);
  }

  double _progressFromStatus(BookingStatus status) {
    switch (status) {
      case BookingStatus.pending:
        return 0.1;
      case BookingStatus.confirmed:
        return 0.3;
      case BookingStatus.inProgress:
        return 0.65;
      case BookingStatus.completed:
        return 1.0;
      case BookingStatus.cancelled:
        return 0.0;
      case BookingStatus.paid:
        return 0.4;
      case BookingStatus.noShow:
        return 0.0;
    }
  }

  List<BookingLog> _logsFromBooking(BookingModel b, Map<String, dynamic> t) {
    final logs = <BookingLog>[];
    logs.add(
      BookingLog(
        timestamp: b.date,
        message: t['booking_created'] ?? 'Booking created',
        stage: 'Created',
      ),
    );
    if (b.status == BookingStatus.confirmed ||
        b.status == BookingStatus.inProgress ||
        b.status == BookingStatus.completed) {
      logs.add(
        BookingLog(
          timestamp: b.date.add(const Duration(minutes: 5)),
          message: t['booking_confirmed_by_business'] ?? 'Booking confirmed by business',
          stage: 'Confirmed',
        ),
      );
    }
    if (b.status == BookingStatus.inProgress ||
        b.status == BookingStatus.completed) {
      logs.add(
        BookingLog(
          timestamp: b.date,
          message: t['service_started'] ?? 'Service started',
          stage: 'Started',
        ),
      );
    }
    if (b.status == BookingStatus.completed) {
      logs.add(
        BookingLog(
          timestamp: b.date.add(const Duration(hours: 1)),
          message: t['service_completed'] ?? 'Service completed',
          stage: 'Completed',
        ),
      );
    }
    if (b.status == BookingStatus.cancelled) {
      logs.add(
        BookingLog(
          timestamp: b.date,
          message: t['booking_cancelled'] ?? 'Booking Cancelled',
          stage: 'Cancelled',
        ),
      );
    }
    return logs;
  }

  @override
  Widget build(BuildContext context) {
    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bookingAsync = ref.watch(bookingDetailsProvider(widget.bookingId));
    final teamAsync = ref.watch(bookingTeamProvider(widget.bookingId));

    final bgColor = Theme.of(context).scaffoldBackgroundColor;
    final iconBg =
        isDark ? CkBnk.bnk1 : CkColors.neutral100;

    return Scaffold(
      backgroundColor: bgColor,
      // No appBar; we draw a custom flat header so it can't overlap the
      // shell (the page is now full-screen on the root navigator anyway).
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // ── Custom header (close + title + refresh) ─────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Row(
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go('/');
                      }
                    },
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: iconBg,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        HugeIcons.strokeRoundedCancel01,
                        size: 18,
                        color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      t['booking_tracking_title'] ?? 'Seguimiento de Servicio',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () {
                      ref.invalidate(
                          bookingDetailsProvider(widget.bookingId));
                      ref.invalidate(bookingTeamProvider(widget.bookingId));
                      _fetchLatestGpsPings();
                    },
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: iconBg,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        HugeIcons.strokeRoundedRefresh,
                        size: 18,
                        color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: bookingAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Error: $e')),
          data: (booking) {
            if (booking == null) {
              return Center(child: Text(t['not_found'] ?? 'Not found'));
            }
            final progress = _progressFromStatus(booking.status);
            final logs = booking.logs.isNotEmpty
                ? booking.logs
                : _logsFromBooking(booking, t);
            final statusLabel = booking.status.label;
            final estimatedEnd = booking.date.add(const Duration(hours: 1));
            final businessLatLng = _latLngFromPing(_latestBusinessGpsPing);
            final clientLatLng = _latLngFromPing(_latestClientGpsPing);

            // Decide whether the live map makes sense for this booking. We
            // only show GPS live tracking when there's a physical address
            // to travel to (or from). Online / virtual services never need
            // the map and the "Aún no hay ubicación del equipo" placeholder
            // was just empty real estate.
            final loc = (booking.location ?? '').toLowerCase().trim();
            final isOnline = loc.isEmpty ||
                loc == 'online' ||
                loc == 'en línea' ||
                loc == 'en linea' ||
                loc == 'virtual' ||
                loc == 'remote' ||
                loc.contains('zoom') ||
                loc.contains('meet') ||
                loc.contains('http');
            final showLiveMap = !isOnline;

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 80),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Minimal status row ──────────────────────────────────
                  // No card, no big circle. Status pill + service name +
                  // date — all flat, on the page background.
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: booking.status.color.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: booking.status.color.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            color: booking.status.color,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_latestClientGpsPing != null ||
                          _latestBusinessGpsPing != null) ...[
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: CkColors.success500,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          t['gps_active'] ?? 'GPS activo',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 11,
                            color: CkColors.success500,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    booking.serviceName,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    DateFormat('dd MMM yyyy').format(booking.date) +
                        (booking.status == BookingStatus.inProgress
                            ? ' · ${t['estimated_completion'] ?? 'Estimada'} '
                                '${DateFormat('hh:mm a').format(estimatedEnd)}'
                            : ''),
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 13,
                      color: isDark ? CkColors.white54 : CkColors.neutral600,
                    ),
                  ),

                  // ── Live Map (only for physical-presence services) ─────
                  if (showLiveMap) ...[
                    const SizedBox(height: 24),
                    _buildLiveMapCard(
                      context,
                      viewerRole: widget.viewerRole,
                      businessLatLng: businessLatLng,
                      clientLatLng: clientLatLng,
                      t: t,
                    ),
                  ],

                  // ── Activity (chosen over Progress: it's a superset —
                  //    every status step is in the activity log too) ───────
                  const SizedBox(height: 28),
                  Text(
                    t['booking_activity'] ?? 'Actividad',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (logs.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        t['no_activity'] ?? 'Aún no hay actividad.',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: isDark ? CkColors.white54 : CkColors.neutral500,
                        ),
                      ),
                    )
                  else
                    ...logs.map(_buildLogItem),

                  // ── Team Section (kept — it's useful info) ──────────────
                  teamAsync.when(
                    loading: () => const SizedBox.shrink(),
                    error: (_, __) => const SizedBox.shrink(),
                    data: (team) {
                      final allMembers = <Map<String, dynamic>>[
                        {
                          'name': booking.agent.name,
                          'role': booking.agent.role,
                          'image': booking.agent.image,
                        },
                        ...team.map((m) {
                          final emp = m['employee'] as Map? ?? {};
                          return {
                            'name':
                                '${emp['first_name'] ?? ''} ${emp['last_name'] ?? ''}'
                                    .trim(),
                            'role': m['role'] ?? (t['member'] ?? 'Member'),
                            'image': emp['photo_url'] ?? '',
                          };
                        }),
                      ];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 28),
                          Text(
                            '${t['assigned_staff'] ?? 'Equipo asignado'} '
                                '(${allMembers.length})',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                            ),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 90,
                            child: ListView.builder(
                              scrollDirection: Axis.horizontal,
                              itemCount: allMembers.length,
                              itemBuilder: (ctx, i) =>
                                  _buildTeamMemberCard(allMembers[i]),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            );
          },
        ),
      ),
          ],
        ),
      ),
    );
  }

  Widget _buildLiveMapCard(
    BuildContext context, {
    required String viewerRole,
    required LatLng? businessLatLng,
    required LatLng? clientLatLng,
    required Map<String, dynamic> t,
  }) {
    final center = businessLatLng ?? clientLatLng;
    final hasAny = center != null;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: 0.05),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(HugeIcons.strokeRoundedMaps, color: CkColors.info500),
              const SizedBox(width: 10),
              Text(
                t['live_location'] ?? 'Live location',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 220,
              width: double.infinity,
              child: hasAny
                  ? FlutterMap(
                      options: MapOptions(
                        initialCenter: center,
                        initialZoom: 15,
                        interactionOptions: const InteractionOptions(
                          flags:
                              InteractiveFlag.pinchZoom |
                              InteractiveFlag.drag |
                              InteractiveFlag.doubleTapZoom,
                        ),
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'connek_frontend',
                        ),
                        MarkerLayer(
                          markers: [
                            if (businessLatLng != null)
                              Marker(
                                point: businessLatLng,
                                width: 44,
                                height: 44,
                                child: const Icon(
                                  HugeIcons.strokeRoundedLocation01,
                                  color: CkColors.info500,
                                  size: 44,
                                ),
                              ),
                            if (clientLatLng != null)
                              Marker(
                                point: clientLatLng,
                                width: 44,
                                height: 44,
                                child: const Icon(
                                  HugeIcons.strokeRoundedLocation01,
                                  color: CkColors.error500,
                                  size: 44,
                                ),
                              ),
                          ],
                        ),
                      ],
                    )
                  : Container(
                      color: CkColors.neutral500.withValues(alpha: 0.1),
                      alignment: Alignment.center,
                      child: Text(
                        viewerRole == 'business'
                            ? t['no_client_location'] ?? 'No client location yet.'
                            : t['no_team_location'] ?? 'No team location yet.',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral600),
                        textAlign: TextAlign.center,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Row(
                children: [
                  const Icon(HugeIcons.strokeRoundedLocation01, color: CkColors.info500, size: 18),
                  const SizedBox(width: 4),
                  Text(t['team'] ?? 'Team', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12)),
                ],
              ),
              const SizedBox(width: 16),
              Row(
                children: [
                  const Icon(
                    HugeIcons.strokeRoundedLocation01,
                    color: CkColors.error500,
                    size: 18,
                  ),
                  const SizedBox(width: 4),
                  Text(t['client'] ?? 'Client', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12)),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProgressStepper(double progress, Map<String, dynamic> t) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              t['progress'] ?? 'Progress',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600),
            ),
            Text(
              '${(progress * 100).toInt()}%',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontWeight: FontWeight.w600,
                color: CkColors.info500,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 8,
            backgroundColor: CkColors.neutral200,
            valueColor: const AlwaysStoppedAnimation<Color>(CkColors.info500),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _StepLabel(label: t['step_created'] ?? 'Created', icon: HugeIcons.strokeRoundedAddCircle),
            _StepLabel(label: t['step_confirmed'] ?? 'Confirmed', icon: HugeIcons.strokeRoundedThumbsUp),
            _StepLabel(label: t['step_in_progress'] ?? 'In Progress', icon: HugeIcons.strokeRoundedService),
            _StepLabel(label: t['step_completed'] ?? 'Completed', icon: HugeIcons.strokeRoundedCheckmarkCircle01),
          ],
        ),
      ],
    );
  }

  Widget _buildLogItem(BookingLog log) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: const BoxDecoration(
                  color: CkColors.info500,
                  shape: BoxShape.circle,
                ),
              ),
              Container(width: 2, height: 30, color: CkColors.neutral200),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  log.message,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  DateFormat('dd MMM · hh:mm a').format(log.timestamp),
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: CkColors.neutral500),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTeamMemberCard(Map<String, dynamic> member) {
    final name = member['name'] as String? ?? '';
    final image = member['image'] as String? ?? '';
    return Container(
      width: 70,
      margin: const EdgeInsets.only(right: 16),
      child: Column(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundImage: image.isNotEmpty
                ? CachedNetworkImageProvider(image)
                : null,
            child: image.isEmpty
                ? Text(
                    name.isNotEmpty ? name[0].toUpperCase() : '?',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  )
                : null,
          ),
          const SizedBox(height: 4),
          Text(
            name.split(' ').first,
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w500),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _StepLabel extends StatelessWidget {
  final String label;
  final IconData icon;
  const _StepLabel({required this.label, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, size: 16, color: CkColors.neutral500),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, color: CkColors.neutral500)),
      ],
    );
  }
}
