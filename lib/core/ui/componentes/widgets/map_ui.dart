import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// A reusable, static map widget that displays a single location pin.
///
/// Tapping the map opens the location in Google Maps.
///
/// ```dart
/// MapUi(
///   latitude: 25.7617,
///   longitude: -80.1918,
///   label: '123 Oak Street, Miami FL',
/// )
/// ```
class MapUi extends StatelessWidget {
  final double latitude;
  final double longitude;
  final String? label;
  final double height;
  final double zoom;
  final bool darkMode;

  const MapUi({
    super.key,
    required this.latitude,
    required this.longitude,
    this.label,
    this.height = 180,
    this.zoom = 15,
    this.darkMode = false,
  });

  Future<void> _openInGoogleMaps() async {
    final query = label != null && label!.isNotEmpty
        ? Uri.encodeComponent(label!)
        : '$latitude,$longitude';
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$query',
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark =
        darkMode || Theme.of(context).brightness == Brightness.dark;
    final center = LatLng(latitude, longitude);

    return GestureDetector(
      onTap: _openInGoogleMaps,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.08)
                : CkColors.neutral1000.withValues(alpha: 0.06),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Stack(
            children: [
              // ── Map ──
              AbsorbPointer(
                child: FlutterMap(
                  options: MapOptions(
                    initialCenter: center,
                    initialZoom: zoom,
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.none,
                    ),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: isDark
                          ? 'https://cartodb-basemaps-a.global.ssl.fastly.net/dark_all/{z}/{x}/{y}.png'
                          : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.mycompany.connek',
                    ),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: center,
                          width: 40,
                          height: 50,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [CkColors.primary500, CkColors.primary700],
                                  ),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: CkColors.neutral0,
                                    width: 2.5,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          CkColors.neutral1000.withValues(alpha: 0.25),
                                      blurRadius: 6,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  HugeIcons.strokeRoundedLocation01,
                                  size: 16,
                                  color: CkColors.neutral0,
                                ),
                              ),
                              Container(
                                width: 3,
                                height: 6,
                                decoration: const BoxDecoration(
                                  color: CkColors.primary500,
                                  borderRadius: BorderRadius.vertical(
                                    bottom: Radius.circular(2),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // ── "Open in Maps" overlay ──
              Positioned(
                bottom: 8,
                right: 8,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: isDark
                        ? CkBnk.bnk2.withValues(alpha: 0.9)
                        : CkColors.neutral0.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: CkColors.neutral1000.withValues(alpha: 0.1),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        HugeIcons.strokeRoundedMapsLocation01,
                        size: 13,
                        color: CkColors.primary500,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Open in Maps',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: CkColors.primary500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
