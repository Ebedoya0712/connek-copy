import 'package:flutter/material.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # DsEmptyState
///
/// Placeholder uniforme para listas/grids vacías. Tres variantes:
///
/// 1. **Default** — card con texto centrado sobre fondo neutro. Para
///    "no hay nada" rápido inline en una lista.
/// 2. **With icon + hint** — icono ilustrativo + título + texto secundario
///    explicativo ("aún no tienes empresas guardadas — tocá el marcador
///    en un negocio para añadirlo aquí"). Buena para pantallas vacías
///    standalone.
/// 3. **With action** — incluye un CTA primario abajo para que el user
///    haga la primera acción ("Crear primera reserva").
///
/// Reemplaza los `Container(Text...)` inline que cada page copia-pega
/// para "lista vacía".
///
/// ## Uso
///
/// ```dart
/// // Variante 1 — minimal inline
/// const DsEmptyState(text: 'No tienes reservas próximas');
///
/// // Variante 2 — con icono + hint (full page empty)
/// DsEmptyState.withIcon(
///   icon: HugeIcons.strokeRoundedBookmark02,
///   text: 'Aún no tienes empresas guardadas',
///   hint: 'Tocá el ícono de marcador en cualquier negocio para añadirlo aquí.',
/// );
///
/// // Variante 3 — con CTA
/// DsEmptyState.withAction(
///   icon: HugeIcons.strokeRoundedCalendar03,
///   text: 'No tienes reservas todavía',
///   hint: 'Tu primera reserva aparecerá acá una vez que confirmes.',
///   actionLabel: 'Buscar servicios',
///   onAction: () => context.go('/discover'),
/// );
/// ```

const _kBgLight = CkColors.neutral100;
const _kBgDark = CkBnk.bnk1;
const _kMutedLight = CkColors.neutral500;
const _kPrimaryLight = CkColors.neutral800;
const _kAccent = CkColors.info500;

class DsEmptyState extends StatelessWidget {
  final String text;
  final String? hint;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Padding vertical interior. Default 24 — buena para placeholders
  /// dentro de listas. Subir a 48+ cuando es la única cosa en la
  /// pantalla (variantes `withIcon` / `withAction` usan 32 por default).
  final double verticalPadding;

  const DsEmptyState({
    super.key,
    required this.text,
    this.hint,
    this.icon,
    this.actionLabel,
    this.onAction,
    this.verticalPadding = 24,
  });

  /// Variante con icono ilustrativo + texto + hint secundario.
  factory DsEmptyState.withIcon({
    Key? key,
    required IconData icon,
    required String text,
    String? hint,
  }) {
    return DsEmptyState(
      key: key,
      icon: icon,
      text: text,
      hint: hint,
      verticalPadding: 32,
    );
  }

  /// Variante con CTA primario para que el user haga la primera acción.
  factory DsEmptyState.withAction({
    Key? key,
    IconData? icon,
    required String text,
    String? hint,
    required String actionLabel,
    required VoidCallback onAction,
  }) {
    return DsEmptyState(
      key: key,
      icon: icon,
      text: text,
      hint: hint,
      actionLabel: actionLabel,
      onAction: onAction,
      verticalPadding: 32,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? CkColors.white60 : _kMutedLight;
    final primary = isDark ? CkColors.neutral0 : _kPrimaryLight;
    final hasIcon = icon != null;
    final hasHint = hint != null && hint!.isNotEmpty;
    final hasAction = actionLabel != null && onAction != null;

    return Container(
      padding: EdgeInsets.symmetric(
        vertical: verticalPadding,
        horizontal: 20,
      ),
      decoration: BoxDecoration(
        color: isDark ? _kBgDark : _kBgLight,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasIcon) ...[
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.06)
                    : CkColors.neutral0,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(icon, size: 26, color: muted),
            ),
            const SizedBox(height: 14),
          ],
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: hasIcon ? 15 : 13,
              fontWeight: hasIcon ? FontWeight.w700 : FontWeight.w500,
              color: hasIcon ? primary : muted,
            ),
          ),
          if (hasHint) ...[
            const SizedBox(height: 6),
            Text(
              hint!,
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: muted,
              ),
            ),
          ],
          if (hasAction) ...[
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onAction,
              style: FilledButton.styleFrom(
                backgroundColor: _kAccent,
                foregroundColor: CkColors.neutral0,
                padding: const EdgeInsets.symmetric(
                    horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                actionLabel!,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
