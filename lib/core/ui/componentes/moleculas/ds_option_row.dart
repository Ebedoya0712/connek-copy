import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # DsOptionRow
///
/// Fila tipo lista con un cuadrado coloreado a la izquierda, texto en el
/// centro, y un widget opcional a la derecha (valor, chevron, badge).
///
/// Diseñada para menus de tipo "Options" / "Settings" donde el usuario
/// elige entre varias secciones. Cada fila tiene tap area completa y
/// chevron por default cuando hay `onTap`.
///
/// Layout:
///
/// ```
///  [🟦 icon]  Label                         [trailing]  ›
/// ```
///
/// Adapta automaticamente a light/dark mode los colores de fondo,
/// borde y texto.
///
/// ## Uso
///
/// ```dart
/// DsOptionRow(
///   icon: HugeIcons.strokeRoundedSettings01,
///   iconColor: CkColors.info500,
///   label: 'Settings',
///   onTap: () => context.push('/settings'),
/// );
///
/// // Con trailing custom (ej. balance):
/// DsOptionRow(
///   icon: HugeIcons.strokeRoundedWallet01,
///   iconColor: CkColors.info500,
///   label: 'Wallet',
///   trailing: Text('\$850.00', style: TextStyle(...)),
///   onTap: () => context.push('/client/wallet'),
/// );
///
/// // Destructive (logout):
/// DsOptionRow(
///   icon: HugeIcons.strokeRoundedLogout01,
///   label: 'Logout',
///   destructive: true,
///   showLeading: false,        // <- sin icon square, solo texto rojo
///   showChevron: false,
///   onTap: () => signOut(),
/// );
/// ```
class DsOptionRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? iconColor;
  final Color? iconBackgroundColor;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Color destructivo (rojo) para el label e icono. Util para acciones
  /// como Logout / Delete.
  final bool destructive;

  /// Si es false oculta el cuadrado de icono — util para items "menos
  /// importantes" como Logout donde solo queres texto + icono inline.
  final bool showLeading;

  /// Si es false oculta el chevron de la derecha. Default `true` cuando
  /// hay `onTap` y `false` cuando no.
  final bool? showChevron;

  /// Padding interior de la fila. Default `EdgeInsets.symmetric(
  /// horizontal: sp4, vertical: sp4)`.
  final EdgeInsetsGeometry padding;

  const DsOptionRow({
    super.key,
    required this.icon,
    required this.label,
    this.iconColor,
    this.iconBackgroundColor,
    this.trailing,
    this.onTap,
    this.destructive = false,
    this.showLeading = true,
    this.showChevron,
    this.padding = const EdgeInsets.symmetric(
      horizontal: CkSpacing.sp4,
      vertical: CkSpacing.sp4,
    ),
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkColors.neutral800 : CkColors.neutral50;
    final textColor = destructive
        ? CkColors.error500
        : (isDark ? CkColors.neutral0 : CkColors.neutral1000);
    final chevronColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.35)
        : CkColors.neutral400;
    final fgIcon = iconColor ??
        (destructive ? CkColors.error500 : CkColors.info500);
    final bgIcon = iconBackgroundColor ??
        fgIcon.withValues(alpha: isDark ? 0.16 : 0.10);
    final wantChevron = showChevron ?? (onTap != null);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(CkRadius.rs6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(CkRadius.rs6),
        child: Padding(
          padding: padding,
          child: Row(
            children: [
              if (showLeading) ...[
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: bgIcon,
                    borderRadius: BorderRadius.circular(CkRadius.rs5),
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, color: fgIcon, size: 20),
                ),
                const SizedBox(width: CkSpacing.sp4),
              ] else ...[
                Icon(icon, color: fgIcon, size: 18),
                const SizedBox(width: CkSpacing.sp3),
              ],
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'GoogleSansFlex',
                    fontSize: 15,
                    fontWeight: destructive
                        ? FontWeight.w700
                        : FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: CkSpacing.sp3),
                trailing!,
              ],
              if (wantChevron) ...[
                const SizedBox(width: CkSpacing.sp2),
                Icon(
                  HugeIcons.strokeRoundedArrowRight01,
                  size: 18,
                  color: chevronColor,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
