import 'package:flutter/material.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # DsSectionHeader
///
/// Encabezado uniforme para secciones dentro de una page. Reemplaza los
/// `_SectionHeader` privados que cada page copia-pega (26+ ocurrencias
/// detectadas pre-refactor: dashboards, listas, sheets, etc.).
///
/// Variantes:
/// - **Default** — texto solo.
/// - **Con action** — link "Ver todos" / "Editar" a la derecha.
/// - **Tono pequeño** — uppercase + tracking para sub-secciones discretas.
///
/// ## Uso
///
/// ```dart
/// // Mínimo
/// const DsSectionHeader(text: 'Proyectos activos');
///
/// // Con acción a la derecha
/// DsSectionHeader(
///   text: 'Próximas reservas',
///   actionLabel: 'Ver todas',
///   onAction: () => context.go('/client/bookings'),
/// );
///
/// // Sub-section (uppercase pequeño, p.ej. "AJUSTES")
/// const DsSectionHeader(text: 'Ajustes', small: true);
/// ```
class DsSectionHeader extends StatelessWidget {
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Estilo discreto (12px uppercase con tracking). Para sub-secciones
  /// menores tipo "AJUSTES", "DOCUMENTOS", etc.
  final bool small;

  /// Padding horizontal interior. Default 4 — alineado al borde del
  /// content (asume que el ListView padre tiene padding 16).
  final double horizontalPadding;

  const DsSectionHeader({
    super.key,
    required this.text,
    this.actionLabel,
    this.onAction,
    this.small = false,
    this.horizontalPadding = 4,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final muted = isDark ? CkColors.white70 : CkColors.black54;
    final accent = CkColors.info500;
    final hasAction = actionLabel != null && onAction != null;

    final titleStyle = small
        ? TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
            color: muted,
          )
        : TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: primary,
          );

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      child: Row(
        children: [
          Expanded(
            child: Text(
              small ? text.toUpperCase() : text,
              style: titleStyle,
            ),
          ),
          if (hasAction)
            InkWell(
              onTap: onAction,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Text(
                  actionLabel!,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
