import 'package:flutter_riverpod/flutter_riverpod.dart';

// Manages the selected tab in the Office section (0: Actions, 1: Employees, 2: Marketplace, 3: OPS, 4: Resources)
class OfficeSelectedIndex extends Notifier<int> {
  @override
  int build() => 0;

  void updateIndex(int value) => state = value;
}

final officeSelectedIndexProvider = NotifierProvider<OfficeSelectedIndex, int>(
  OfficeSelectedIndex.new,
);

/// The resolved business ID for the current user's business.
/// Set by [OfficePage] once the business is resolved; null until then.
final officeBusinessIdProvider = StateProvider<int?>((ref) => null);
