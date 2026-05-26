import 'package:flutter/material.dart';

import 'package:connek_frontend/core/ui/ui.dart';

/// Filter chips de bookings — wrapper sobre `DsTabPills` con la forma
/// específica `({value, label})` que usa la pantalla de bookings.
///
/// Existe sólo por compat con los callsites viejos. Para nuevas pantallas
/// usá `DsTabPills` directamente con `DsTabPillOption(value:, label:)`.
class BookingFilterChips extends StatelessWidget {
  final List<({String value, String label})> options;
  final String selected;
  final ValueChanged<String> onSelected;

  const BookingFilterChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return DsTabPills<String>(
      selected: selected,
      onChanged: onSelected,
      options: [
        for (final o in options)
          DsTabPillOption(value: o.value, label: o.label),
      ],
    );
  }
}
