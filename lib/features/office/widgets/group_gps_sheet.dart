import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Group GPS Sheet — ubicación en tiempo real de un grupo de empleados en turno
// ─────────────────────────────────────────────────────────────────────────────
class GroupGpsSheet extends StatefulWidget {
  final List<int> employeeIds;
  final String groupName;
  final int businessId;

  const GroupGpsSheet({
    super.key,
    required this.employeeIds,
    required this.groupName,
    required this.businessId,
  });

  @override
  State<GroupGpsSheet> createState() => _GroupGpsSheetState();
}

class _GroupGpsSheetState extends State<GroupGpsSheet> {
  final _mapCtrl = MapController();
  List<Map<String, dynamic>> _locations = [];
  Map<String, dynamic>? _selected;
  StreamSubscription<List<Map<String, dynamic>>>? _sub;
  bool _loading = true;
  bool _darkMap = false;
  Timer? _ticker;

  static const _teal = CkColors.success500;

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
    // Stream all locations for this business, filter client-side by employeeIds
    final stream = Supabase.instance.client
        .from('employee_current_location')
        .stream(primaryKey: ['employee_id'])
        .eq('business_id', widget.businessId);

    _sub = stream.listen(
      (data) {
        if (!mounted) return;
        final filtered = data
            .where((l) =>
                widget.employeeIds.contains((l['employee_id'] as num?)?.toInt()) &&
                l['is_tracking'] == true)
            .map((l) => Map<String, dynamic>.from(l))
            .toList();

        setState(() {
          _locations = filtered;
          _loading = false;
        });

        // Fetch employee names if missing
        _enrichEmployeeNames();

        // Auto-center on first load
        if (_selected == null && filtered.isNotEmpty) {
          final lat = (filtered.first['lat'] as num?)?.toDouble();
          final lon = (filtered.first['lon'] as num?)?.toDouble();
          if (lat != null && lon != null) {
            _mapCtrl.move(LatLng(lat, lon), 13);
          }
        }
      },
      onError: (_) {
        if (mounted) setState(() => _loading = false);
      },
    );
  }

  Future<void> _enrichEmployeeNames() async {
    final missing = _locations
        .where((l) => l['employee'] == null)
        .map((l) => (l['employee_id'] as num?)?.toInt())
        .whereType<int>()
        .toList();
    if (missing.isEmpty) return;
    try {
      final emps = await Supabase.instance.client
          .from('employees')
          .select('id, name, image, role')
          .inFilter('id', missing);
      final empMap = {
        for (final e in (emps as List)) (e['id'] as num).toInt(): e,
      };
      if (mounted) {
        setState(() {
          _locations = _locations.map((l) {
            final id = (l['employee_id'] as num?)?.toInt();
            if (id != null && empMap.containsKey(id)) {
              return {...l, 'employee': empMap[id]};
            }
            return l;
          }).toList();
        });
      }
    } catch (_) {}
  }

  void _centerOn(Map<String, dynamic> loc) {
    final lat = (loc['lat'] as num?)?.toDouble();
    final lon = (loc['lon'] as num?)?.toDouble();
    if (lat != null && lon != null) {
      _mapCtrl.move(LatLng(lat, lon), 16);
      setState(() => _selected = loc);
    }
  }

  String _name(Map<String, dynamic> loc) {
    final emp = loc['employee'] as Map<String, dynamic>?;
    return (emp?['name'] as String?)?.trim().isNotEmpty == true
        ? emp!['name'] as String
        : 'Empleado #${loc['employee_id']}';
  }

  String? _image(Map<String, dynamic> loc) {
    final emp = loc['employee'] as Map<String, dynamic>?;
    final url = emp?['image'] as String?;
    return (url?.isNotEmpty ?? false) ? url : null;
  }

  String _initials(String name) {
    return name
        .split(' ')
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0])
        .join()
        .toUpperCase();
  }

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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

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
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: _teal.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(HugeIcons.strokeRoundedUserGroup,
                      size: 22, color: _teal),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.groupName,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '${_locations.length} de ${widget.employeeIds.length} en turno activo',
                        style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => setState(() => _darkMap = !_darkMap),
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

          // Body
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _locations.isEmpty
                    ? _buildEmpty(context)
                    : _buildMapAndList(context),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty(BuildContext context) {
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
                  theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.35),
            ),
            const SizedBox(height: 14),
            Text(
              'Ningún miembro en turno activo',
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              'Los miembros deben iniciar un turno con GPS habilitado para aparecer aquí.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMapAndList(BuildContext context) {
    final theme = Theme.of(context);
    final center = _locations.isNotEmpty
        ? LatLng(
            (_locations.first['lat'] as num).toDouble(),
            (_locations.first['lon'] as num).toDouble(),
          )
        : const LatLng(19.4326, -99.1332);

    return Column(
      children: [
        // Map
        Expanded(
          flex: 3,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: FlutterMap(
                mapController: _mapCtrl,
                options: MapOptions(
                  initialCenter: center,
                  initialZoom: 13,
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
                    markers: _locations.map((loc) {
                      final lat = (loc['lat'] as num?)?.toDouble();
                      final lon = (loc['lon'] as num?)?.toDouble();
                      if (lat == null || lon == null) {
                        return Marker(
                            point: center,
                            child: const SizedBox.shrink());
                      }
                      final name = _name(loc);
                      final imgUrl = _image(loc);
                      final ini = _initials(name);
                      final isSel = _selected != null &&
                          _selected!['employee_id'] == loc['employee_id'];
                      return Marker(
                        point: LatLng(lat, lon),
                        width: isSel ? 76 : 52,
                        height: isSel ? 76 : 52,
                        child: GestureDetector(
                          onTap: () => _centerOn(loc),
                          child: _GroupMarker(
                            initials: ini,
                            imageUrl: imgUrl,
                            isSelected: isSel,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
        ),

        const SizedBox(height: 10),

        // List
        Expanded(
          flex: 2,
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            itemCount: _locations.length,
            separatorBuilder: (_, i) => const SizedBox(height: 8),
            itemBuilder: (ctx, i) {
              final loc = _locations[i];
              final name = _name(loc);
              final imgUrl = _image(loc);
              final ini = _initials(name);
              final age = _formatAge(loc['updated_at']);
              final accuracy = (loc['accuracy'] as num?)?.toInt();
              final speed = (loc['speed'] as num?)?.toDouble();
              final speedKmh = speed != null ? speed * 3.6 : null;
              final isSel = _selected != null &&
                  _selected!['employee_id'] == loc['employee_id'];

              return GestureDetector(
                onTap: () => _centerOn(loc),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isSel
                        ? _teal.withValues(alpha: 0.08)
                        : theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isSel
                          ? _teal.withValues(alpha: 0.4)
                          : theme.colorScheme.outline
                              .withValues(alpha: 0.3),
                      width: isSel ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: theme.colorScheme.primaryContainer,
                        backgroundImage:
                            imgUrl != null ? NetworkImage(imgUrl) : null,
                        child: imgUrl == null
                            ? Text(ini,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: theme.colorScheme.onPrimaryContainer,
                                ))
                            : null,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14)),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                Icon(HugeIcons.strokeRoundedTime01,
                                    size: 11,
                                    color: theme.colorScheme.onSurfaceVariant),
                                const SizedBox(width: 3),
                                Text(age,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                        color: theme
                                            .colorScheme.onSurfaceVariant)),
                                if (accuracy != null) ...[
                                  const SizedBox(width: 8),
                                  Icon(HugeIcons.strokeRoundedLocation01,
                                      size: 11,
                                      color:
                                          theme.colorScheme.onSurfaceVariant),
                                  const SizedBox(width: 3),
                                  Text('±${accuracy}m',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                              color: theme.colorScheme
                                                  .onSurfaceVariant)),
                                ],
                                if (speedKmh != null && speedKmh > 0.5) ...[
                                  const SizedBox(width: 8),
                                  Icon(HugeIcons.strokeRoundedChartIncrease,
                                      size: 11,
                                      color:
                                          theme.colorScheme.onSurfaceVariant),
                                  const SizedBox(width: 3),
                                  Text('${speedKmh.toStringAsFixed(1)} km/h',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                              color: theme.colorScheme
                                                  .onSurfaceVariant)),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: CkColors.success500.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(HugeIcons.strokeRoundedCircle,
                                size: 7, color: CkColors.success500),
                            SizedBox(width: 3),
                            Text('Turno',
                                style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: CkColors.success500)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// ─── Marker para el mapa de grupo ─────────────────────────────────────────────
class _GroupMarker extends StatelessWidget {
  final String initials;
  final String? imageUrl;
  final bool isSelected;

  const _GroupMarker({
    required this.initials,
    this.imageUrl,
    this.isSelected = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = isSelected ? 50.0 : 34.0;
    const activeColor = CkColors.success500;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isSelected
                ? activeColor
                : theme.colorScheme.primaryContainer,
            border: Border.all(
              color: isSelected ? CkColors.neutral0 : theme.colorScheme.outline,
              width: isSelected ? 2.5 : 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: CkColors.neutral1000.withValues(alpha: 0.2),
                blurRadius: 6,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: ClipOval(
            child: (imageUrl?.isNotEmpty ?? false)
                ? Image.network(imageUrl!, fit: BoxFit.cover,
                    errorBuilder: (_, e, s) => Center(
                      child: Text(initials,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: size * 0.3,
                            color: isSelected
                                ? CkColors.neutral0
                                : theme.colorScheme.onPrimaryContainer,
                          )),
                    ))
                : Center(
                    child: Text(initials,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: size * 0.3,
                          color: isSelected
                              ? CkColors.neutral0
                              : theme.colorScheme.onPrimaryContainer,
                        )),
                  ),
          ),
        ),
        Container(
          width: 2,
          height: 6,
          color: isSelected ? activeColor : theme.colorScheme.outline,
        ),
      ],
    );
  }
}
