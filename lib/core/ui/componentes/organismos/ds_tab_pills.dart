import 'package:flutter/material.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # DsTabPills
///
/// Tabs estilo "pill container": un wrapper redondeado con varios tabs
/// internos donde el activo se rellena en azul (`CkColors.info500`) y
/// los inactivos quedan transparentes con texto muted.
///
/// Se ve igual al filtro "Próximas / Pasadas / Calendario" de la
/// página de Reservas — pensado para reutilizar entre dashboards
/// (invoices, requests, etc).
///
/// ## Uso
///
/// ```dart
/// DsTabPills<String>(
///   selected: _filter,
///   onChanged: (v) => setState(() => _filter = v),
///   options: const [
///     DsTabPillOption(value: 'all', label: 'Todas'),
///     DsTabPillOption(value: 'pending', label: 'Pendientes'),
///     DsTabPillOption(value: 'paid', label: 'Pagadas'),
///   ],
/// );
/// ```
class DsTabPills<T> extends StatelessWidget {
  final List<DsTabPillOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;

  /// Altura total del container. Default 52.
  final double height;

  /// Color del pill activo. Default `CkColors.info500`.
  final Color activeColor;

  const DsTabPills({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.height = 52,
    this.activeColor = CkColors.info500,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: height,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk2 : CkColors.neutral0,
        borderRadius: BorderRadius.circular(36),
        border:
            isDark ? null : Border.all(color: CkColors.neutral100, width: 1.5),
      ),
      child: Row(
        children: [
          for (final opt in options)
            Expanded(
              child: _Pill(
                label: opt.label,
                active: opt.value == selected,
                isDark: isDark,
                activeColor: activeColor,
                onTap: () => onChanged(opt.value),
              ),
            ),
        ],
      ),
    );
  }
}

class DsTabPillOption<T> {
  final T value;
  final String label;
  const DsTabPillOption({required this.value, required this.label});
}

class _Pill extends StatelessWidget {
  final String label;
  final bool active;
  final bool isDark;
  final Color activeColor;
  final VoidCallback onTap;

  const _Pill({
    required this.label,
    required this.active,
    required this.isDark,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? activeColor : Colors.transparent,
          borderRadius: BorderRadius.circular(32),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'GoogleSansFlex',
            fontSize: 14,
            fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            color: active
                ? CkColors.neutral0
                : (isDark
                    ? CkColors.neutral0.withValues(alpha: 0.55)
                    : CkColors.neutral500),
          ),
        ),
      ),
    );
  }
}
