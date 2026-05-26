import 'package:flutter/material.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # DsFilterChips
///
/// Lista horizontal scrollable de chips con estado activo/inactivo.
/// Reemplaza el patron `SizedBox(height: 36, child: ListView.separated(...))`
/// que cada page copia-pega para filtros tipo "Todos | Leads | Pagos | …".
///
/// Genérico en el tipo del valor — funciona con enums, strings o ids.
///
/// ## Uso
///
/// ```dart
/// // Solo labels
/// DsFilterChips<NotificationType?>(
///   selected: _selectedFilter,
///   onChanged: (v) => setState(() => _selectedFilter = v),
///   options: const [
///     DsFilterOption(value: null, label: 'Todas'),
///     DsFilterOption(value: NotificationType.lead, label: 'Leads'),
///     DsFilterOption(value: NotificationType.payment, label: 'Pagos'),
///   ],
/// );
///
/// // Con iconos opcionales
/// DsFilterChips<String>(
///   selected: _selected,
///   onChanged: (v) => setState(() => _selected = v),
///   options: const [
///     DsFilterOption(
///       value: 'all',
///       label: 'Todos',
///       icon: HugeIcons.strokeRoundedInbox,
///     ),
///     DsFilterOption(
///       value: 'business',
///       label: 'Negocio',
///       icon: HugeIcons.strokeRoundedStore01,
///     ),
///   ],
/// );
/// ```
class DsFilterChips<T> extends StatelessWidget {
  final T selected;
  final ValueChanged<T> onChanged;
  final List<DsFilterOption<T>> options;

  /// Altura de la fila de chips. Default 36.
  final double height;

  /// Padding horizontal de la fila. Default 16.
  final double horizontalPadding;

  const DsFilterChips({
    super.key,
    required this.selected,
    required this.onChanged,
    required this.options,
    this.height = 36,
    this.horizontalPadding = 16,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = CkColors.info500;
    final unselectedBg = isDark
        ? CkColors.neutral0.withValues(alpha: 0.06)
        : CkColors.neutral100;
    final unselectedFg = isDark
        ? CkColors.neutral0.withValues(alpha: 0.7)
        : CkColors.neutral800;
    final borderClr = isDark
        ? CkColors.neutral0.withValues(alpha: 0.1)
        : CkColors.neutral1000.withValues(alpha: 0.08);

    return SizedBox(
      height: height,
      child: ListView.separated(
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        scrollDirection: Axis.horizontal,
        itemCount: options.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final opt = options[index];
          final isSelected = opt.value == selected;
          return InkWell(
            onTap: () => onChanged(opt.value),
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected ? accent : unselectedBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected ? accent : borderClr,
                  width: 1,
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                opt.label,
                style: TextStyle(
                  color: isSelected ? CkColors.neutral0 : unselectedFg,
                  fontSize: 13,
                  fontWeight:
                      isSelected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class DsFilterOption<T> {
  final T value;
  final String label;
  const DsFilterOption({required this.value, required this.label});
}
