import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/core/theme/app_tokens.dart';
import '../providers/greg_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class GregCard extends ConsumerWidget {
  const GregCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final gregState = ref.watch(gregProvider);
    final isActive = gregState is GregLoaded && gregState.greg.subscriptionActive;

    return SizedBox(
      width: 175,
      height: 240,
      child: Container(
        decoration: BoxDecoration(
          color: theme.cardColor,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: ShadTheme.of(context).colorScheme.border,
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: CkColors.neutral1000.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(
            23,
          ), // Ligeramente menor para encajar dentro del borde
          child: Column(
            children: [
              // Imagen con Gradiente y Badge
              Expanded(
                flex: 3,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Imagen de fondo
                    Image.asset(
                      'assets/images/GREG_CARD_1.png',
                      fit: BoxFit.cover,
                    ),
                    // Gradiente para legibilidad del nombre
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            CkColors.neutral1000.withValues(alpha: 0.1),
                            CkColors.neutral1000.withValues(alpha: 0.7),
                          ],
                          stops: const [0.5, 0.7, 1.0],
                        ),
                      ),
                    ),
                    // Status dot
                    Positioned(
                      top: 10,
                      right: 10,
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: isActive
                              ? CkColors.success500
                              : CkColors.error500,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: CkColors.neutral0,
                            width: 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: (isActive ? CkColors.success500 : CkColors.error500)
                                  .withValues(alpha: 0.4),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Nombre "Greg" sobre el gradiente
                    Positioned(
                      bottom: 12,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Text(
                          'Greg',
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
              // Footer con Acciones
              Container(
                color: theme.cardColor,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    // Botón Entrenar (Icono Robot)
                    _buildIconButton(
                      context,
                      icon: HugeIcons.strokeRoundedRobot01,
                      isPrimary: true,
                      onPressed: () => context.push('/office/train-greg'),
                    ),
                    // Botón Chat (Icono)
                    _buildIconButton(
                      context,
                      icon: HugeIcons.strokeRoundedMessage01,
                      onPressed: () async {
                        final state = ref.read(gregProvider);
                        if (state is GregLoaded) {
                          context.push('/test-greg/${state.greg.businessId}');
                        } else {
                          await AppDialog.alert(
                            context,
                            title: 'Greg',
                            description: 'Greg no está listo aún.',
                          );
                        }
                      },
                    ),
                    // Botón Ajustes (Icono)
                    _buildIconButton(
                      context,
                      icon: HugeIcons.strokeRoundedSettings01,
                      onPressed: () {
                        final s = ref.read(gregProvider);
                        if (s is GregLoaded) {
                          context.push('/office/settings-greg', extra: s.greg);
                        }
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIconButton(
    BuildContext context, {
    required IconData icon,
    required VoidCallback onPressed,
    bool isPrimary = false,
  }) {
    final theme = ShadTheme.of(context);
    final cs = theme.colorScheme;
    return Container(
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
    );
  }
}
