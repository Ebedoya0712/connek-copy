import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/features/search/models/service_search_item.dart';
import 'package:connek_frontend/features/buy/presentation/sheets/client_service_details_sheet.dart';

import 'providers.dart';
import 'shared_widgets.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessServicesTab extends ConsumerWidget {
  final int businessId;
  final String businessName;
  final String businessLogo;
  final void Function(Map<String, dynamic> service) onBook;
  final bool showBusinessName;

  const BusinessServicesTab({
    super.key,
    required this.businessId,
    required this.businessName,
    required this.businessLogo,
    required this.onBook,
    this.showBusinessName = true,
  });

  String? _getServiceImage(Map<String, dynamic> service) {
    final serviceId = (service['id'] as num?)?.toInt();

    String? resolve(String? raw) {
      if (raw == null || raw.isEmpty) return null;
      if (raw.startsWith('http')) return raw;
      var p = raw.trim();
      if (p.startsWith('/')) p = p.substring(1);
      // If it's a plain filename (no path separators), build the canonical path:
      // [business_id]/services/[service_id]/filename
      if (!p.contains('/') && serviceId != null) {
        p = '$businessId/services/$serviceId/$p';
      }
      return Supabase.instance.client.storage.from('business').getPublicUrl(p);
    }

    final r1 = resolve(service['profile_image']?.toString());
    if (r1 != null) return r1;
    final r2 = resolve(service['image']?.toString());
    if (r2 != null) return r2;

    final images = service['images'];
    if (images is List && images.isNotEmpty) {
      final r = resolve(images.first.toString());
      if (r != null) return r;
    } else if (images is String && images.isNotEmpty) {
      try {
        final parsed = jsonDecode(images);
        if (parsed is List && parsed.isNotEmpty) {
          final r = resolve(parsed.first.toString());
          if (r != null) return r;
        }
      } catch (_) {
        final r = resolve(images);
        if (r != null) return r;
      }
    }

    return null;
  }

  Widget _gradientFallback() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [CkColors.primary500, CkColors.primary700],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationProvider).valueOrNull ?? const {};
    final servicesAsync = ref.watch(publicServicesProvider(businessId));

    return servicesAsync.when(
      data: (services) {
        if (services.isEmpty) {
          return BpEmptyState(
            icon: HugeIcons.strokeRoundedPenTool01,
            message: t['services_tab_empty'] ?? 'No services available',
          );
        }
        return ListView.builder(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          itemCount: services.length,
          itemBuilder: (context, index) {
            final service  = services[index];
            final imageUrl = _getServiceImage(service);
            final sName    = service['name'] ?? (t['services_tab_default_name'] ?? 'Service');
            final desc     = service['description'] ?? '';
            final rawPriceCents = service['price_cents'];
            final rawPrice = service['price'];
            final String price;
            if (rawPriceCents != null && rawPriceCents != 0) {
              price = '\$${(rawPriceCents / 100).toStringAsFixed(2)}';
            } else if (rawPrice != null && rawPrice != 0 && rawPrice != '0') {
              price = '\$$rawPrice';
            } else if (rawPriceCents == 0 || rawPrice == 0 || rawPrice == '0') {
              price = t['services_tab_free'] ?? 'Free';
            } else {
              price = t['services_tab_price_ask'] ?? 'Ask';
            }

            return GestureDetector(
              onTap: () {
                double _parseServicePrice(Map<String, dynamic> s) {
                  final raw = s['price_cents'];
                  if (raw is num) return raw.toDouble() / 100;
                  if (raw is String) {
                    final v = double.tryParse(raw);
                    if (v != null) return v / 100;
                  }
                  final rawP = s['price'];
                  if (rawP is num) return rawP.toDouble();
                  if (rawP is String) return double.tryParse(rawP) ?? 0;
                  return 0;
                }

                List<int> _parseStaffIds(dynamic value) {
                  if (value == null) return const [];
                  if (value is List) return value.map((e) => (e is num) ? e.toInt() : int.tryParse(e.toString()) ?? 0).where((id) => id > 0).toList();
                  if (value is String) {
                    final trimmed = value.trim();
                    if (trimmed.isEmpty || trimmed == '[]') return const [];
                    try { final d = jsonDecode(trimmed); if (d is List) return d.map((e) => (e is num) ? e.toInt() : int.tryParse(e.toString()) ?? 0).where((id) => id > 0).toList(); } catch (_) {}
                  }
                  return const [];
                }

                List<Map<String, dynamic>>? _parseCustomForm(dynamic value) {
                  if (value == null) return null;
                  if (value is List) return value.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
                  if (value is String) {
                    final trimmed = value.trim();
                    if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') return null;
                    try { final d = jsonDecode(trimmed); if (d is List) return d.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(); } catch (_) {}
                  }
                  return null;
                }

                final item = ServiceSearchItem(
                  serviceId: (service['id'] as num?)?.toInt() ?? 0,
                  serviceName: service['name']?.toString() ?? (t['services_tab_default_name'] ?? 'Service'),
                  servicePrice: _parseServicePrice(service),
                  serviceImage: imageUrl,
                  serviceProfileImage: imageUrl,
                  serviceDescription: service['description']?.toString(),
                  serviceDuration: (service['duration'] as num?)?.toInt(),
                  businessId: businessId,
                  businessName: businessName,
                  businessProfileImage: businessLogo,
                  assignedEmployeeIds: _parseStaffIds(service['staff_ids']),
                  customForm: _parseCustomForm(service['custom_form']),
                  allowStaffAssignment: service['allow_staff_assignment'] == true,
                );
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  useRootNavigator: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => SizedBox(
                    height: MediaQuery.of(context).size.height * 0.88,
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(20),
                      ),
                      child: ClientServiceDetailsSheet(service: item),
                    ),
                  ),
                );
              },
              child: Container(
                margin: const EdgeInsets.only(bottom: 16),
                height: 220,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: CkColors.black12,
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: imageUrl == null
                            ? _gradientFallback()
                            : CachedNetworkImage(
                                imageUrl: imageUrl,
                                fit: BoxFit.cover,
                                placeholder: (_, __) => _gradientFallback(),
                                errorWidget: (_, __, ___) => _gradientFallback(),
                              ),
                      ),
                    ),
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Color(0x40000000),
                                Color(0xEE000000),
                              ],
                              stops: [0.3, 0.55, 1.0],
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (showBusinessName)
                      Positioned(
                        top: 12,
                        left: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: CkColors.neutral1000.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircleAvatar(
                                radius: 9,
                                backgroundImage: NetworkImage(businessLogo),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                businessName,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  color: CkColors.neutral0,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    Positioned(
                      bottom: 16,
                      left: 16,
                      right: 16,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            sName,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              color: CkColors.neutral0,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (desc.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              desc,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                color: CkColors.neutral0.withValues(alpha: 0.75),
                                fontSize: 12,
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                price,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  color: CkColors.neutral0,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 20,
                                ),
                              ),
                              Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(20),
                                  onTap: () => onBook(service),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 18,
                                      vertical: 9,
                                    ),
                                    decoration: BoxDecoration(
                                      gradient: kBpGradient,
                                      borderRadius: BorderRadius.circular(20),
                                      boxShadow: [
                                        BoxShadow(
                                          color: kBpIndigo.withValues(alpha: 0.4),
                                          blurRadius: 10,
                                          offset: const Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                    child: Text(
                                      t['services_tab_book'] ?? 'Book',
                                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                        color: CkColors.neutral0,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
    );
  }
}
