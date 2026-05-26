import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';


// ─────────────────────────────────────────────────────────────────────────────
// Integration Card Widget
// ─────────────────────────────────────────────────────────────────────────────

class IntegrationCard extends StatelessWidget {
  final String name;
  final String description;
  final IconData icon;
  final Color iconColor;
  final bool isConnected;
  final VoidCallback onConnect;
  final VoidCallback onDisconnect;
  final bool coming;

  const IntegrationCard({
    super.key,
    required this.name,
    required this.description,
    required this.icon,
    required this.iconColor,
    required this.isConnected,
    required this.onConnect,
    required this.onDisconnect,
    this.coming = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? CkBnk.bnk2! : CkColors.neutral300!,
        ),
        color: isDark ? CkBnk.bnk1 : CkColors.neutral50,
      ),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          // ── Icon ──────────────────────────────────────────────────────────
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: iconColor.withValues(alpha: 0.1),
            ),
            child: Icon(
              icon,
              color: iconColor,
              size: 28,
            ),
          ),
          const SizedBox(width: 16),

          // ── Info ──────────────────────────────────────────────────────────
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (coming)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            color: CkColors.warning500.withValues(alpha: 0.2),
                          ),
                          child: Text(
                            'Próximamente',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: CkColors.warning700,
                            ),
                          ),
                        ),
                      ),
                    if (isConnected && !coming)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            color: CkColors.success500.withValues(alpha: 0.2),
                          ),
                          child: Text(
                            'Conectado',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: CkColors.success700,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: CkColors.neutral500,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),

          // ── Action Button ─────────────────────────────────────────────────
          _ActionButton(
            isConnected: isConnected,
            coming: coming,
            onConnect: onConnect,
            onDisconnect: onDisconnect,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Action Button Widget
// ─────────────────────────────────────────────────────────────────────────────

class _ActionButton extends StatefulWidget {
  final bool isConnected;
  final bool coming;
  final VoidCallback onConnect;
  final VoidCallback onDisconnect;

  const _ActionButton({
    required this.isConnected,
    required this.coming,
    required this.onConnect,
    required this.onDisconnect,
  });

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton> {
  bool _showDisconnectConfirm = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Botón deshabilitado si es "Coming Soon"
    if (widget.coming) {
      return SizedBox(
        height: 40,
        width: 100,
        child: OutlinedButton(
          onPressed: null,
          style: OutlinedButton.styleFrom(
            disabledForegroundColor: CkColors.neutral500,
          ),
          child: const Text('Pronto', style: TextStyle(fontSize: 12)),
        ),
      );
    }

    // Si está conectado
    if (widget.isConnected) {
      return _showDisconnectConfirm
          ? SizedBox(
              height: 40,
              width: 100,
              child: OutlinedButton(
                onPressed: () => setState(() => _showDisconnectConfirm = false),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: CkColors.error400!),
                ),
                child: const Text(
                  'Cancelar',
                  style: TextStyle(fontSize: 12, color: CkColors.error500),
                ),
              ),
            )
          : SizedBox(
              height: 40,
              width: 100,
              child: OutlinedButton.icon(
                onPressed: () => setState(() => _showDisconnectConfirm = true),
                icon: const Icon(HugeIcons.strokeRoundedCancel01, size: 16),
                label: const Text(
                  'Conectado',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            );
    }

    // Si no está conectado
    return SizedBox(
      height: 40,
      width: 100,
      child: ElevatedButton(
        onPressed: widget.onConnect,
        style: ElevatedButton.styleFrom(
          backgroundColor: theme.primaryColor,
          foregroundColor: CkColors.neutral0,
        ),
        child: const Text(
          'Conectar',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
