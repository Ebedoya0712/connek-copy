import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # DsErrorState
///
/// Placeholder para listas/pages que fallaron al cargar. Mirror simétrico
/// de `DsEmptyState` pero con tono error (icon + color rojo) y CTA
/// "Reintentar" opcional.
///
/// ## Uso
///
/// ```dart
/// // Minimal — solo mensaje
/// DsErrorState(text: 'Error al cargar');
///
/// // Con detalle + reintento
/// DsErrorState(
///   text: 'No se pudieron cargar las notificaciones',
///   detail: e.toString(),
///   onRetry: () => ref.read(notificationProvider.notifier).refresh(),
/// );
/// ```
class DsErrorState extends StatelessWidget {
  final String text;

  /// Detalle tecnico opcional (mensaje del error). Mostrar bajo el title
  /// con estilo discreto.
  final String? detail;

  /// Si pasas `onRetry`, aparece un boton "Reintentar".
  final VoidCallback? onRetry;

  /// Label del boton retry. Default "Reintentar".
  final String retryLabel;

  /// Icono. Por defecto el de alerta. Override si querés otro.
  final IconData icon;

  const DsErrorState({
    super.key,
    required this.text,
    this.detail,
    this.onRetry,
    this.retryLabel = 'Reintentar',
    this.icon = HugeIcons.strokeRoundedAlert01,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final muted = isDark ? CkColors.white60 : CkColors.neutral500;
    const errorColor = CkColors.error500;
    final hasDetail = detail != null && detail!.isNotEmpty;
    final hasRetry = onRetry != null;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: errorColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(icon, size: 26, color: errorColor),
            ),
            const SizedBox(height: 14),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
            if (hasDetail) ...[
              const SizedBox(height: 6),
              Text(
                detail!,
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: muted,
                ),
              ),
            ],
            if (hasRetry) ...[
              const SizedBox(height: 16),
              TextButton(
                onPressed: onRetry,
                style: TextButton.styleFrom(
                  foregroundColor: errorColor,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 20, vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  retryLabel,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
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
