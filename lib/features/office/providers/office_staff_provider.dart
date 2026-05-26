import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'office_provider.dart';

final officeStaffProvider = StreamProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  final businessId = ref.watch(officeBusinessIdProvider);
  if (businessId == null) return Stream.value([]);

  return Supabase.instance.client
      .from('staff')
      .stream(primaryKey: ['id'])
      .eq('business_id', businessId)
      .map((events) => events.map((e) => Map<String, dynamic>.from(e)).toList());
});
