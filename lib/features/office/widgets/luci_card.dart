import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import '../providers/luci_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class LuciCard extends ConsumerWidget {
  final bool isActive;
  final int? businessId;
  const LuciCard({super.key, this.isActive = false, this.businessId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = ShadTheme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(left: 12),
      child: SizedBox(
        width: 175,
        height: 240,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: cs.border, width: 1),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isActive
                  ? [
                      CkColors.secondary600.withValues(alpha: 0.12),
                      CkColors.secondary500.withValues(alpha: 0.08),
                      theme.cardColor,
                    ]
                  : [theme.cardColor, theme.cardColor],
            ),
            boxShadow: [
              BoxShadow(
                color: isActive
                    ? CkColors.secondary600.withValues(alpha: 0.15)
                    : CkColors.neutral1000.withValues(alpha: 0.05),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(23),
            child: Column(
              children: [
                // ── Avatar section ──────────────────────────────────── //
                Expanded(
                  flex: 3,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Gradient background
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: isActive
                                ? const [CkColors.primary500, CkColors.primary600, CkColors.primary700]
                                : [
                                    CkColors.neutral500,
                                    CkColors.neutral600,
                                  ],
                          ),
                        ),
                      ),
                      // Luci profile photo
                      Positioned.fill(
                        child: Image.asset(
                          'assets/images/luci.jpeg',
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Image.asset(
                            'assets/luci.jpeg',
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                              color: CkBnk.bnk2,
                              alignment: Alignment.center,
                              child: const Icon(
                                HugeIcons.strokeRoundedRobot01,
                                size: 44,
                                color: CkColors.white70,
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Subtle dark overlay so badges/text remain legible
                      Positioned.fill(
                        child: Container(
                          color: CkColors.neutral1000.withValues(alpha: 0.22),
                        ),
                      ),
                      // Animated circles decoration
                      Positioned(
                        top: -20,
                        right: -20,
                        child: Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: CkColors.neutral0.withValues(alpha: 0.08),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 10,
                        left: -15,
                        child: Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: CkColors.neutral0.withValues(alpha: 0.06),
                          ),
                        ),
                      ),
                      // Status badge
                      Positioned(
                        top: 10,
                        left: 10,
                        child: isActive
                            ? AppBadge.secondary('Activa')
                            : AppBadge.destructive('Inactiva'),
                      ),
                      // Name
                      Positioned(
                        bottom: 12,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: Text(
                            'Luci',
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: CkColors.neutral0,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // ── Footer actions ──────────────────────────────────── //
                Container(
                  color: theme.cardColor,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _buildIconButton(
                        context,
                        icon: HugeIcons.strokeRoundedCall,
                        isPrimary: true,
                        tooltip: 'Probar Luci',
                        onPressed: () {
                          final s = ref.read(luciProvider);
                          if (s is LuciLoaded) {
                            context.push(
                              '/luci/test/${s.agent.id}/${s.agent.businessId}',
                            );
                          } else if (businessId != null) {
                            context.push('/luci/test/0/$businessId');
                          } else {
                            context.push('/office/settings-luci');
                          }
                        },
                      ),
                      _buildIconButton(
                        context,
                        icon: HugeIcons.strokeRoundedTask01,
                        tooltip: 'Sesiones',
                        onPressed: () {
                          final s = ref.read(luciProvider);
                          if (s is LuciLoaded) {
                            context.push(
                              '/luci/sessions/${s.agent.businessId}',
                            );
                          }
                        },
                      ),
                      _buildIconButton(
                        context,
                        icon: HugeIcons.strokeRoundedSettings01,
                        tooltip: 'Configurar',
                        onPressed: () => context.push('/office/settings-luci'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIconButton(
    BuildContext context, {
    required IconData icon,
    required VoidCallback onPressed,
    String? tooltip,
    bool isPrimary = false,
  }) {
    final cs = ShadTheme.of(context).colorScheme;
    return Tooltip(
      message: tooltip ?? '',
      child: Container(
        decoration: BoxDecoration(
          color: isPrimary ? cs.primary : cs.muted,
          borderRadius: BorderRadius.circular(12),
          boxShadow: isPrimary
              ? [
                  BoxShadow(
                    color: cs.primary.withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: IconButton(
          icon: Icon(
            icon,
            size: 20,
            color: isPrimary ? cs.primaryForeground : cs.foreground,
          ),
          onPressed: onPressed,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          visualDensity: VisualDensity.compact,
        ),
      ),
    );
  }
}
