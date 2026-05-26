import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:io';

void main() async {
  final supabase = SupabaseClient(
    'https://bzndcfewyihbytjpitil.supabase.co',
    Platform.environment['SUPABASE_KEY'] ?? '',
  );

  final businessId = 156;

  try {
    final employees = await supabase
        .from('employees')
        .select()
        .eq('business_id', businessId);

    debugPrint('EMPLOYEES FOR BUSINESS $businessId:');
    for (final emp in employees) {
      debugPrint(
        '- ID: ${emp['id']}, Name: ${emp['name']}, Status: ${emp['status']}, Role: ${emp['role']}',
      );
    }

    final teams = await supabase
        .from('teams')
        .select('*, team_members(*)')
        .eq('business_id', businessId);

    debugPrint('\nTEAMS FOR BUSINESS $businessId:');
    for (final team in teams) {
      debugPrint('- Team: ${team['name']} (ID: ${team['id']})');
      final members = team['team_members'] as List;
      for (final member in members) {
        debugPrint(
          '  * Member Employee ID: ${member['employee_id']}, Role: ${member['role']}',
        );
      }
    }
  } catch (e) {
    debugPrint('ERROR: $e');
  }
}
