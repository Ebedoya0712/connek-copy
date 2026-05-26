import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';
import 'office_provider.dart';

/// All business assets in one call: addresses, websites, phones, socials.
/// Returns a map with keys: 'address', 'website', 'phone', 'social'.
/// Each value is a flat list of maps with entity fields + junction fields merged.
final officeAssetsProvider =
    FutureProvider<Map<String, List<Map<String, dynamic>>>>((ref) async {
  final businessId = ref.watch(officeBusinessIdProvider);
  if (businessId == null) return {};

  final api = ref.read(apiClientProvider);
  final res = await api.get('/business/assets?business_id=$businessId');

  if (res?['success'] != true || res?['data'] == null) {
    debugPrint('[Assets] failed or empty: $res');
    return {};
  }

  final raw = res!['data'] as Map<String, dynamic>;
  final result = <String, List<Map<String, dynamic>>>{};

  // Entity table names per type
  const entityKeys = {
    'address': 'addresses',
    'website': 'websites',
    'phone': 'phone_numbers',
    'social': 'social_accounts',
  };

  // Main flag field per type
  const mainKeys = {
    'address': 'main_location',
    'website': 'main_website',
    'phone': 'main_phone',
    'social': 'main_account',
  };

  for (final type in entityKeys.keys) {
    final entityKey = entityKeys[type]!;
    final mainKey = mainKeys[type]!;
    final items = raw[type];
    if (items is! List) {
      result[type] = [];
      continue;
    }

    final list = <Map<String, dynamic>>[];
    for (final row in items) {
      if (row is! Map) continue;
      final junction = Map<String, dynamic>.from(row);
      final nested = junction[entityKey];
      if (nested is Map) {
        final entity = Map<String, dynamic>.from(nested);
        list.add({
          ...entity,
          'junction_id': junction['id'],
          'main': junction[mainKey] ?? false,
          'name': junction['name'] ?? entity['name'] ?? '',
        });
      } else {
        list.add(Map<String, dynamic>.from(junction));
      }
    }

    // Sort main first
    list.sort((a, b) {
      final aMain = a['main'] == true ? 0 : 1;
      final bMain = b['main'] == true ? 0 : 1;
      return aMain.compareTo(bMain);
    });
    result[type] = list;
  }

  debugPrint('[Assets] fetched for business $businessId: '
      '${result['address']?.length ?? 0} addr, '
      '${result['website']?.length ?? 0} web, '
      '${result['phone']?.length ?? 0} phone, '
      '${result['social']?.length ?? 0} social');
  return result;
});
