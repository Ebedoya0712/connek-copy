import 'package:flutter/material.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # DsCountToggle
///
/// Toggle de 2 opciones (segmented switch) con badge numérico opcional
/// en cada lado. La opción activa se pinta con color primario; la
/// inactiva con fondo neutro y texto muted.
///
/// Diseñado para "filtros entre listas" — el caso típico en dashboards:
///
/// - Bookings (3) ↔ Requests (1)
/// - Pendientes (5) ↔ Confirmados (12)
/// - Mensajes ↔ Llamadas
///
/// El badge se oculta cuando count es 0. La fuente y radio están
/// alineados con el resto de los componentes del DS — píldora completa
/// con altura 44 y radius 28.
///
/// ## Uso
///
/// ```dart
/// DsCountToggle(
///   selected: tab,                  // 'bookings' | 'requests'
///   left: DsToggleSide(value: 'bookings', label: 'Bookings', count: 3),
///   right: DsToggleSide(value: 'requests', label: 'Requests', count: 1),
///   onChange: (v) => setState(() => tab = v),
/// );
/// ```
///
/// Para más de 2 opciones, considerá un `TabBar` o un `SegmentedButton`
/// (Material 3) en su lugar — este componente está optimizado para
/// el caso binario.

const _kBlue = CkColors.info500;
const _kBgLight = CkColors.neutral100;
const _kBgDark = CkBnk.bnk1;

class DsToggleSide {
  final String value;
  final String label;
  final int count;

  const DsToggleSide({
    required this.value,
    required this.label,
    this.count = 0,
  });
}

class DsCountToggle extends StatelessWidget {
  final String selected;
  final DsToggleSide left;
  final DsToggleSide right;
  final ValueChanged<String> onChange;

  /// Color del lado activo. Default = `_kBlue` (azul Connek primary).
  /// Override para variantes contextuales (ej. verde para success).
  final Color? activeColor;

  const DsCountToggle({
    super.key,
    required this.selected,
    required this.left,
    required this.right,
    required this.onChange,
    this.activeColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _DsToggleBtn(
            side: left,
            active: selected == left.value,
            activeColor: activeColor ?? _kBlue,
            onTap: () => onChange(left.value),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _DsToggleBtn(
            side: right,
            active: selected == right.value,
            activeColor: activeColor ?? _kBlue,
            onTap: () => onChange(right.value),
          ),
        ),
      ],
    );
  }
}

class _DsToggleBtn extends StatelessWidget {
  final DsToggleSide side;
  final bool active;
  final Color activeColor;
  final VoidCallback onTap;

  const _DsToggleBtn({
    required this.side,
    required this.active,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inactiveLabelColor =
        isDark ? CkColors.neutral0.withValues(alpha: 0.6) : CkColors.neutral500;
    final inactiveBg = isDark ? _kBgDark : _kBgLight;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? activeColor : inactiveBg,
          borderRadius: BorderRadius.circular(28),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              side.label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 14,
                fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                color: active ? CkColors.neutral0 : inactiveLabelColor,
              ),
            ),
            if (side.count > 0) ...[
              const SizedBox(width: 8),
              Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: CkColors.neutral1000,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '${side.count}',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: CkColors.neutral0,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
