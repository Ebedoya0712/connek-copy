import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'accounts_provider.dart';

// Derived from accountsProvider — single source of truth.
// True = Business Mode, False = Client Mode.
final userModeProvider = Provider<bool>((ref) {
  return ref.watch(isBusinessModeProvider);
});

// Helper provider to check if mode switch is allowed.
final canSwitchToBusinessProvider = Provider<bool>((ref) {
  return ref.watch(userBusinessesProvider).isNotEmpty;
});
