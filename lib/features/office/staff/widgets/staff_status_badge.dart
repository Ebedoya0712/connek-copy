import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Small inline badge that communicates staff invite lifecycle state.
///
/// Status values: `active` | `pending` | `expired` | `cancelled`.
/// Unknown values fall back to `active`.
class StaffStatusBadge extends StatelessWidget {
  final String status;
  final double fontSize;
  final EdgeInsetsGeometry padding;

  const StaffStatusBadge({
    super.key,
    required this.status,
    this.fontSize = 10,
    this.padding = const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
  });

  @override
  Widget build(BuildContext context) {
    final spec = _specFor(status);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: spec.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: spec.color.withValues(alpha: 0.28), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(spec.icon, size: fontSize + 2, color: spec.color),
          const SizedBox(width: 4),
          Text(
            spec.label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
              color: spec.color,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }

  _BadgeSpec _specFor(String raw) {
    switch (raw.toLowerCase()) {
      case 'pending':
        return const _BadgeSpec(
          color: CkColors.warning500,
          icon: HugeIcons.strokeRoundedClock01,
          label: 'Pendiente',
        );
      case 'expired':
        return const _BadgeSpec(
          color: CkColors.error500,
          icon: HugeIcons.strokeRoundedAlert02,
          label: 'Expirada',
        );
      case 'cancelled':
        return const _BadgeSpec(
          color: CkColors.neutral400,
          icon: HugeIcons.strokeRoundedCancel01,
          label: 'Cancelada',
        );
      case 'active':
      default:
        return const _BadgeSpec(
          color: CkColors.success500,
          icon: HugeIcons.strokeRoundedCheckmarkCircle02,
          label: 'Activo',
        );
    }
  }
}

class _BadgeSpec {
  final Color color;
  final IconData icon;
  final String label;
  const _BadgeSpec({required this.color, required this.icon, required this.label});
}
