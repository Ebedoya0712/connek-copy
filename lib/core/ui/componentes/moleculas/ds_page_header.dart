import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # DsPageHeader
///
/// Encabezado tipico de page fuera del shell (login, full-screen detail,
/// pages que se abren con push). Centraliza el patron:
///
/// `back-button | title (+ subtitle) | trailing actions`
///
/// Reemplaza el `Padding + Row(InkWell back + Column(title+subtitle) + Actions)`
/// que cada page copia-pega.
///
/// Para pages dentro del shell (con `AppLayout`), el header global ya viene
/// armado — no necesitas este componente.
///
/// ## Uso
///
/// ```dart
/// DsPageHeader(
///   title: 'Notificaciones',
///   subtitle: 'Mantente al día con tu actividad',
///   onBack: () => context.pop(),
///   trailing: PopupMenuButton<String>(...),
/// );
/// ```
class DsPageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;

  /// Callback del back button. Si es `null`, no se muestra back.
  final VoidCallback? onBack;

  /// Widget opcional alineado al extremo derecho (acciones, menu, refresh).
  final Widget? trailing;

  /// Padding interior. Default `EdgeInsets.fromLTRB(8, 12, 16, 4)`.
  final EdgeInsetsGeometry padding;

  const DsPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(8, 12, 16, 4),
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final muted = isDark
        ? CkColors.neutral0.withValues(alpha: 0.5)
        : CkColors.neutral1000.withValues(alpha: 0.5);
    final hasBack = onBack != null;
    final hasSubtitle = subtitle != null && subtitle!.isNotEmpty;

    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (hasBack)
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onBack,
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Icon(
                    HugeIcons.strokeRoundedArrowLeft01,
                    size: 22,
                    color: fg,
                  ),
                ),
              ),
            ),
          if (hasBack) const SizedBox(width: 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: fg,
                    fontWeight: FontWeight.bold,
                    fontSize: 24,
                  ),
                ),
                if (hasSubtitle)
                  Text(
                    subtitle!,
                    style: TextStyle(
                      color: muted,
                      fontSize: 13,
                    ),
                  ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
