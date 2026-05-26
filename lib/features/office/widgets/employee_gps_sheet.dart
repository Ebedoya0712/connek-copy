import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';


// ─────────────────────────────────────────────────────────────────────────────
// Employee GPS Sheet — ubicación en tiempo real de un empleado en turno activo
// ─────────────────────────────────────────────────────────────────────────────
class EmployeeGpsSheet extends StatefulWidget {
  final int employeeId;
  final int businessId;
  final String employeeName;
  final String? employeeImage;
  final String? employeeRole;

  const EmployeeGpsSheet({
    super.key,
    required this.employeeId,
    required this.businessId,
    required this.employeeName,
    this.employeeImage,
    this.employeeRole,
  });

  @override
  State<EmployeeGpsSheet> createState() => _EmployeeGpsSheetState();
}

class _EmployeeGpsSheetState extends State<EmployeeGpsSheet> {
  final _mapCtrl = MapController();
  Map<String, dynamic>? _location;
  StreamSubscription<List<Map<String, dynamic>>>? _sub;
  bool _loading = true;
  bool _darkMap = false;

  // Ticker para que el "hace Xs" se actualice cada segundo
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _subscribe();
    _ticker = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _ticker?.cancel();
    super.dispose();
  }

  void _subscribe() {
    final stream = Supabase.instance.client
        .from('employee_current_location')
        .stream(primaryKey: ['employee_id'])
        .eq('employee_id', widget.employeeId);

    _sub = stream.listen(
      (data) {
        if (!mounted) return;
        if (data.isNotEmpty) {
          final loc = Map<String, dynamic>.from(data.first);
          setState(() {
            _location = loc;
            _loading = false;
          });
          if (loc['is_tracking'] == true) {
            final lat = (loc['lat'] as num?)?.toDouble();
            final lon = (loc['lon'] as num?)?.toDouble();
            if (lat != null && lon != null) {
              _mapCtrl.move(LatLng(lat, lon), 16);
            }
          }
        } else {
          setState(() {
            _location = null;
            _loading = false;
          });
        }
      },
      onError: (_) {
        if (mounted) setState(() => _loading = false);
      },
    );
  }

  bool get _isTracking => _location?['is_tracking'] == true;

  String _formatAge(dynamic updatedAt) {
    if (updatedAt == null) return '—';
    try {
      final dt = DateTime.parse(updatedAt.toString()).toLocal();
      final diff = DateTime.now().difference(dt);
      if (diff.inSeconds < 60) return 'hace ${diff.inSeconds}s';
      if (diff.inMinutes < 60) return 'hace ${diff.inMinutes}m';
      return 'hace ${diff.inHours}h';
    } catch (_) {
      return '—';
    }
  }

  String get _initials {
    final parts = widget.employeeName.trim().split(' ');
    return parts
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0])
        .join()
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lat = (_location?['lat'] as num?)?.toDouble();
    final lon = (_location?['lon'] as num?)?.toDouble();
    final accuracy = (_location?['accuracy'] as num?)?.toInt();
    final speed = (_location?['speed'] as num?)?.toDouble();
    final speedKmh = speed != null ? speed * 3.6 : null;
    final updatedAt = _location?['updated_at'];
    final hasPosition = _isTracking && lat != null && lon != null;

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 12, 10),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: theme.colorScheme.primaryContainer,
                  backgroundImage:
                      (widget.employeeImage?.isNotEmpty ?? false)
                          ? NetworkImage(widget.employeeImage!)
                          : null,
                  child: (widget.employeeImage?.isEmpty ?? true)
                      ? Text(
                          _initials,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onPrimaryContainer,
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.employeeName,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      if (widget.employeeRole?.isNotEmpty ?? false)
                        Text(
                          widget.employeeRole!,
                          style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant),
                        ),
                    ],
                  ),
                ),
                // Indicador de estado
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: _isTracking
                        ? CkColors.success500.withValues(alpha: 0.12)
                        : theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: _isTracking
                              ? CkColors.success500
                              : theme.colorScheme.onSurfaceVariant,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _isTracking ? 'En turno' : 'Sin turno',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _isTracking
                              ? CkColors.success500
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: () =>
                      setState(() => _darkMap = !_darkMap),
                  icon: Icon(
                    _darkMap
                        ? HugeIcons.strokeRoundedSun01
                        : HugeIcons.strokeRoundedMoon01,
                    size: 20,
                  ),
                  style: IconButton.styleFrom(
                    backgroundColor:
                        theme.colorScheme.surfaceContainerHighest,
                    padding: const EdgeInsets.all(8),
                  ),
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          // Map
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : !hasPosition
                    ? _buildNoLocation(context)
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: FlutterMap(
                            mapController: _mapCtrl,
                            options: MapOptions(
                              initialCenter: LatLng(lat, lon),
                              initialZoom: 16,
                              interactionOptions: const InteractionOptions(
                                flags: InteractiveFlag.all,
                              ),
                            ),
                            children: [
                              TileLayer(
                                urlTemplate: _darkMap
                                    ? 'https://cartodb-basemaps-a.global.ssl.fastly.net/dark_all/{z}/{x}/{y}.png'
                                    : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                userAgentPackageName: 'com.mycompany.connek',
                              ),
                              MarkerLayer(
                                markers: [
                                  Marker(
                                    point: LatLng(lat, lon),
                                    width: 70,
                                    height: 78,
                                    child: _PulsingMarker(
                                      initials: _initials,
                                      imageUrl: widget.employeeImage,
                                      primaryColor:
                                          theme.colorScheme.primary,
                                      onPrimary:
                                          theme.colorScheme.onPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
          ),

          // Info bar
          if (!_loading && hasPosition)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Row(
                children: [
                  _InfoChip(
                    icon: HugeIcons.strokeRoundedTime01,
                    label: _formatAge(updatedAt),
                  ),
                  if (accuracy != null) ...[
                    const SizedBox(width: 8),
                    _InfoChip(
                      icon: HugeIcons.strokeRoundedLocation01,
                      label: '±${accuracy}m',
                      color: accuracy <= 20
                          ? CkColors.success500
                          : accuracy <= 50
                              ? CkColors.warning500
                              : CkColors.error500,
                    ),
                  ],
                  if (speedKmh != null && speedKmh > 0.5) ...[
                    const SizedBox(width: 8),
                    _InfoChip(
                      icon: HugeIcons.strokeRoundedChartIncrease,
                      label: '${speedKmh.toStringAsFixed(1)} km/h',
                    ),
                  ],
                ],
              ),
            )
          else if (!_loading)
            const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildNoLocation(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              HugeIcons.strokeRoundedLocation01,
              size: 52,
              color:
                  theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 14),
            Text(
              'Sin ubicación activa',
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              'El empleado debe iniciar un turno con GPS habilitado para aparecer en el mapa.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Marker con efecto pulsante ───────────────────────────────────────────────
class _PulsingMarker extends StatefulWidget {
  final String initials;
  final String? imageUrl;
  final Color primaryColor;
  final Color onPrimary;

  const _PulsingMarker({
    required this.initials,
    required this.primaryColor,
    required this.onPrimary,
    this.imageUrl,
  });

  @override
  State<_PulsingMarker> createState() => _PulsingMarkerState();
}

class _PulsingMarkerState extends State<_PulsingMarker>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _pulse = Tween<double>(begin: 0.6, end: 1.0).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _pulse,
          builder: (_, child) => Stack(
            alignment: Alignment.center,
            children: [
              // Halo pulsante
              Container(
                width: 54 + (_pulse.value * 16),
                height: 54 + (_pulse.value * 16),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.primaryColor
                      .withValues(alpha: 0.15 * _pulse.value),
                ),
              ),
              child!,
            ],
          ),
          child: Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.primaryColor,
              border: Border.all(color: CkColors.neutral0, width: 3),
              boxShadow: [
                BoxShadow(
                  color: CkColors.neutral1000.withValues(alpha: 0.25),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipOval(
              child: (widget.imageUrl?.isNotEmpty ?? false)
                  ? Image.network(
                      widget.imageUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, e, s) => Center(
                        child: Text(
                          widget.initials,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                            color: widget.onPrimary,
                          ),
                        ),
                      ),
                    )
                  : Center(
                      child: Text(
                        widget.initials,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          color: widget.onPrimary,
                        ),
                      ),
                    ),
            ),
          ),
        ),
        // Pin tail
        Container(
          width: 3,
          height: 8,
          color: widget.primaryColor,
        ),
      ],
    );
  }
}

// ─── Info chip ────────────────────────────────────────────────────────────────
class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;

  const _InfoChip({
    required this.icon,
    required this.label,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = color ?? theme.colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: c),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelSmall
                ?.copyWith(fontWeight: FontWeight.w600, color: c),
          ),
        ],
      ),
    );
  }
}
