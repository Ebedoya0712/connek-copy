import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'package:connek_frontend/core/ui/componentes/widgets/page_top_clearance.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Office GPS Map Widget — mapa en tiempo real de empleados en turno activo
// ─────────────────────────────────────────────────────────────────────────────
class OfficeGpsMapWidget extends ConsumerStatefulWidget {
  const OfficeGpsMapWidget({super.key});

  @override
  ConsumerState<OfficeGpsMapWidget> createState() =>
      _OfficeGpsMapWidgetState();
}

class _OfficeGpsMapWidgetState extends ConsumerState<OfficeGpsMapWidget> {
  final _mapCtrl = MapController();
  List<Map<String, dynamic>> _locations = [];
  Map<String, dynamic>? _selectedEmployee;
  StreamSubscription<List<Map<String, dynamic>>>? _realtimeSub;
  bool _loading = true;
  bool _darkMap = true;
  int? _businessId;

  LatLng _center = const LatLng(19.4326, -99.1332);

  @override
  void dispose() {
    _realtimeSub?.cancel();
    super.dispose();
  }

  void _initRealtime(int businessId) {
    if (_businessId == businessId) return;
    _businessId = businessId;
    _fetchLocations(businessId);

    _realtimeSub?.cancel();
    final stream = Supabase.instance.client
        .from('employee_current_location')
        .stream(primaryKey: ['employee_id'])
        .eq('business_id', businessId);

    _realtimeSub = stream.listen(
      (data) {
        if (mounted) {
          setState(() {
            _locations = List<Map<String, dynamic>>.from(data);
            _loading = false;
          });
          _fetchEmployeeNames(businessId);
        }
      },
      onError: (_) {
        if (mounted) setState(() => _loading = false);
      },
    );
  }

  Future<void> _fetchLocations(int businessId) async {
    try {
      final res = await Supabase.instance.client
          .from('employee_current_location')
          .select('*, employee:employee_id(id, name, image, status)')
          .eq('business_id', businessId)
          .eq('is_tracking', true);
      if (mounted) {
        setState(() {
          _locations = List<Map<String, dynamic>>.from(res);
          _loading = false;
        });
        if (_locations.isNotEmpty) {
          final first = _locations.first;
          final lat = (first['lat'] as num?)?.toDouble();
          final lon = (first['lon'] as num?)?.toDouble();
          if (lat != null && lon != null) {
            _center = LatLng(lat, lon);
            _mapCtrl.move(_center, 13);
          }
        }
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _fetchEmployeeNames(int businessId) async {
    final ids = _locations
        .where((l) => l['employee'] == null)
        .map((l) => l['employee_id'])
        .toList();
    if (ids.isEmpty) return;
    try {
      final emps = await Supabase.instance.client
          .from('employees')
          .select('id, name, image, status')
          .inFilter('id', ids);
      final empMap = {
        for (final e in (emps as List)) (e['id'] as num).toInt(): e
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

  void _centerOnEmployee(Map<String, dynamic> loc) {
    final lat = (loc['lat'] as num?)?.toDouble();
    final lon = (loc['lon'] as num?)?.toDouble();
    if (lat != null && lon != null) {
      _mapCtrl.move(LatLng(lat, lon), 15);
      setState(() => _selectedEmployee = loc);
    }
  }

  String _employeeName(Map<String, dynamic> loc) {
    final emp = loc['employee'] as Map<String, dynamic>?;
    if (emp == null) return 'Empleado #${loc['employee_id']}';
    return (emp['name'] ?? '').toString().trim().isEmpty
        ? 'Empleado #${loc['employee_id']}'
        : emp['name'].toString();
  }

  String? _employeeImage(Map<String, dynamic> loc) {
    final emp = loc['employee'] as Map<String, dynamic>?;
    final url = emp?['image'] as String?;
    return (url != null && url.isNotEmpty) ? url : null;
  }

  String _formatAge(dynamic updatedAt) {
    if (updatedAt == null) return '--';
    try {
      final dt = DateTime.parse(updatedAt.toString()).toLocal();
      final diff = DateTime.now().difference(dt);
      if (diff.inSeconds < 60) return 'hace ${diff.inSeconds}s';
      if (diff.inMinutes < 60) return 'hace ${diff.inMinutes}m';
      return 'hace ${diff.inHours}h';
    } catch (_) {
      return '--';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final businessAsync = ref.watch(businessProvider);
    final businessId = businessAsync.value?.businessProfile?['id'] as int?;
    if (businessId != null && businessId != 0) {
      _initRealtime(businessId);
    }

    final tracking =
        _locations.where((l) => l['is_tracking'] == true).toList();
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral50;

    return Scaffold(
      backgroundColor: bg,
      body: Column(
        children: [
          const PageTopSpacer(),
          _buildHeader(context, isDark, businessId, tracking.length),
          Expanded(
            child: _loading
                ? Center(child: CircularProgressIndicator(color: CkColors.success500.withValues(alpha: 0.7)))
                : tracking.isEmpty
                    ? _buildEmpty(context, isDark)
                    : _buildMapAndList(context, isDark, tracking),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, bool isDark, int? businessId, int activeCount) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isDark
                ? [CkColors.neutral900, CkColors.success900]
                : [CkColors.success100, CkColors.success50],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: CkColors.success500.withValues(alpha: isDark ? 0.3 : 0.2)),
        ),
        child: Row(
          children: [
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(
                color: CkColors.success500.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(HugeIcons.strokeRoundedLocation01, color: CkColors.success500, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('GPS en Tiempo Real',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 17, fontWeight: FontWeight.w800,
                          color: isDark ? CkColors.neutral0 : CkColors.neutral900)),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Container(
                        width: 8, height: 8,
                        decoration: BoxDecoration(
                          color: activeCount > 0 ? CkColors.success500 : CkColors.neutral500,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '$activeCount empleado${activeCount != 1 ? 's' : ''} en turno',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 12, fontWeight: FontWeight.w600,
                            color: isDark ? CkColors.success400 : CkColors.success800),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            GestureDetector(
              onTap: () => setState(() => _darkMap = !_darkMap),
              child: Container(
                width: 36, height: 36,
                decoration: BoxDecoration(
                  color: isDark ? CkColors.white10 : CkColors.neutral1000.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  _darkMap ? HugeIcons.strokeRoundedSun01 : HugeIcons.strokeRoundedMoon01,
                  size: 16,
                  color: isDark ? CkColors.white54 : CkColors.black45,
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: businessId == null ? null : () => _fetchLocations(businessId),
              child: Container(
                width: 36, height: 36,
                decoration: BoxDecoration(
                  color: CkColors.success500.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(HugeIcons.strokeRoundedRefresh, size: 16, color: CkColors.success500),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty(BuildContext context, bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80, height: 80,
              decoration: BoxDecoration(
                color: CkColors.success500.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(HugeIcons.strokeRoundedLocation01, size: 40,
                  color: CkColors.success500.withValues(alpha: 0.4)),
            ),
            const SizedBox(height: 20),
            Text('Sin empleados en turno',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 18, fontWeight: FontWeight.w700,
                    color: isDark ? CkColors.neutral0 : CkColors.neutral900)),
            const SizedBox(height: 8),
            Text(
              'Los empleados deben iniciar turno\npara aparecer en el mapa.',
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13,
                  color: isDark ? CkColors.white54 : CkColors.black45, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMapAndList(BuildContext context, bool isDark, List<Map<String, dynamic>> tracking) {
    return Column(
      children: [
        // Map
        Expanded(
          flex: 3,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: _mapCtrl,
                    options: MapOptions(
                      initialCenter: _center,
                      initialZoom: 13,
                      interactionOptions: const InteractionOptions(flags: InteractiveFlag.all),
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: _darkMap
                            ? 'https://cartodb-basemaps-a.global.ssl.fastly.net/dark_all/{z}/{x}/{y}.png'
                            : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.mycompany.connek',
                      ),
                      MarkerLayer(
                        markers: tracking.map((loc) {
                          final lat = (loc['lat'] as num?)?.toDouble();
                          final lon = (loc['lon'] as num?)?.toDouble();
                          if (lat == null || lon == null) {
                            return Marker(point: _center, child: const SizedBox.shrink());
                          }
                          final isSelected = _selectedEmployee != null &&
                              _selectedEmployee!['employee_id'] == loc['employee_id'];
                          final name = _employeeName(loc);
                          final imgUrl = _employeeImage(loc);
                          final initials = name.isNotEmpty
                              ? name.split(' ').map((w) => w.isNotEmpty ? w[0] : '').take(2).join().toUpperCase()
                              : '?';
                          return Marker(
                            point: LatLng(lat, lon),
                            width: isSelected ? 80 : 56,
                            height: isSelected ? 80 : 56,
                            child: GestureDetector(
                              onTap: () => _centerOnEmployee(loc),
                              child: _EmployeeMarker(
                                initials: initials,
                                imageUrl: imgUrl,
                                isSelected: isSelected,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                  // Overlay badge
                  Positioned(
                    top: 12, left: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: CkColors.neutral900.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: CkColors.success500.withValues(alpha: 0.4)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(width: 6, height: 6, decoration: const BoxDecoration(color: CkColors.success500, shape: BoxShape.circle)),
                          const SizedBox(width: 6),
                          Text('${tracking.length} activo${tracking.length != 1 ? 's' : ''}',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w700, color: CkColors.success400)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        const SizedBox(height: 12),

        // Employee list
        Expanded(
          flex: 2,
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            itemCount: tracking.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final loc = tracking[i];
              final name = _employeeName(loc);
              final imgUrl = _employeeImage(loc);
              final initials = name.isNotEmpty
                  ? name.split(' ').map((w) => w.isNotEmpty ? w[0] : '').take(2).join().toUpperCase()
                  : '?';
              final age = _formatAge(loc['updated_at']);
              final accuracy = (loc['accuracy'] as num?)?.toInt();
              final speed = (loc['speed'] as num?)?.toDouble();
              final isSelected = _selectedEmployee != null &&
                  _selectedEmployee!['employee_id'] == loc['employee_id'];
              return _EmployeeLocationCard(
                name: name,
                initials: initials,
                imageUrl: imgUrl,
                updatedAgo: age,
                accuracy: accuracy,
                speedKmh: speed != null ? speed * 3.6 : null,
                isSelected: isSelected,
                isDark: isDark,
                onTap: () => _centerOnEmployee(loc),
              );
            },
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Marker
// ─────────────────────────────────────────────────────────────────────────────
class _EmployeeMarker extends StatelessWidget {
  final String initials;
  final String? imageUrl;
  final bool isSelected;

  const _EmployeeMarker({
    required this.initials,
    this.imageUrl,
    this.isSelected = false,
  });

  @override
  Widget build(BuildContext context) {
    final size = isSelected ? 48.0 : 36.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size, height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: isSelected
                ? const LinearGradient(colors: [CkColors.success500, CkColors.info500], begin: Alignment.topLeft, end: Alignment.bottomRight)
                : null,
            color: isSelected ? null : CkColors.success500,
            border: Border.all(color: CkColors.neutral0, width: isSelected ? 3 : 2),
            boxShadow: [
              BoxShadow(color: CkColors.success500.withValues(alpha: isSelected ? 0.5 : 0.3), blurRadius: isSelected ? 12 : 6, offset: const Offset(0, 3)),
              BoxShadow(color: CkColors.neutral1000.withValues(alpha: 0.2), blurRadius: 4, offset: const Offset(0, 2)),
            ],
          ),
          child: ClipOval(
            child: imageUrl != null
                ? Image.network(imageUrl!, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Center(
                      child: Text(initials, style: TextStyle(fontWeight: FontWeight.w800, fontSize: size * 0.3, color: CkColors.neutral0)),
                    ))
                : Center(
                    child: Text(initials, style: TextStyle(fontWeight: FontWeight.w800, fontSize: size * 0.3, color: CkColors.neutral0)),
                  ),
          ),
        ),
        // Pulse ring effect
        Container(
          width: 3, height: 5,
          decoration: BoxDecoration(
            color: isSelected ? CkColors.success500 : CkColors.neutral0,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Employee card
// ─────────────────────────────────────────────────────────────────────────────
class _EmployeeLocationCard extends StatelessWidget {
  final String name;
  final String initials;
  final String? imageUrl;
  final String updatedAgo;
  final int? accuracy;
  final double? speedKmh;
  final bool isSelected;
  final bool isDark;
  final VoidCallback onTap;

  const _EmployeeLocationCard({
    required this.name,
    required this.initials,
    this.imageUrl,
    required this.updatedAgo,
    this.accuracy,
    this.speedKmh,
    required this.isSelected,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cardBg = isSelected
        ? (isDark ? CkBnk.bnk1 : CkColors.success100)
        : (isDark ? CkBnk.bnk2 : CkColors.neutral0);
    final borderColor = isSelected
        ? CkColors.success500.withValues(alpha: 0.5)
        : (isDark ? CkColors.neutral0.withValues(alpha: 0.06) : CkColors.neutral1000.withValues(alpha: 0.06));
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral900;
    final subtleColor = isDark ? CkColors.white54 : CkColors.black45;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor, width: isSelected ? 1.5 : 1),
          boxShadow: isSelected
              ? [BoxShadow(color: CkColors.success500.withValues(alpha: 0.15), blurRadius: 12, offset: const Offset(0, 4))]
              : [],
        ),
        child: Row(
          children: [
            // Avatar with green ring
            Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [CkColors.success500, CkColors.info500],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: CircleAvatar(
                radius: 20,
                backgroundColor: cardBg,
                child: CircleAvatar(
                  radius: 18,
                  backgroundColor: CkColors.success500.withValues(alpha: 0.15),
                  backgroundImage: imageUrl != null ? NetworkImage(imageUrl!) : null,
                  child: imageUrl == null
                      ? Text(initials, style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700, fontSize: 13, color: CkColors.success500))
                      : null,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, fontWeight: FontWeight.w700, color: textColor)),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(HugeIcons.strokeRoundedTime01, size: 11, color: subtleColor),
                      const SizedBox(width: 4),
                      Text(updatedAgo, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: subtleColor)),
                      if (accuracy != null) ...[
                        const SizedBox(width: 10),
                        Icon(HugeIcons.strokeRoundedTarget02, size: 11, color: subtleColor),
                        const SizedBox(width: 3),
                        Text('$accuracy m', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: subtleColor)),
                      ],
                      if (speedKmh != null && speedKmh! > 0.5) ...[
                        const SizedBox(width: 10),
                        Icon(HugeIcons.strokeRoundedChartIncrease, size: 11, color: CkColors.info500),
                        const SizedBox(width: 3),
                        Text('${speedKmh!.toStringAsFixed(1)} km/h',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w600, color: CkColors.info500)),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            // Status badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: CkColors.success500.withValues(alpha: isDark ? 0.15 : 0.1),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: CkColors.success500.withValues(alpha: 0.3)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6, height: 6,
                    decoration: const BoxDecoration(color: CkColors.success500, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 5),
                  Text('Activo',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w700, color: CkColors.success500)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
