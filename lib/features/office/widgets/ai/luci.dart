import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/app_bottom_sheet.dart';
import '../../providers/luci_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Self-contained Luci AI agent card.
/// No configuration needed — reads its own state from [luciProvider].
class LuciAgentCard extends ConsumerWidget {
  const LuciAgentCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = ShadTheme.of(context).colorScheme;
    final luciState = ref.watch(luciProvider);
    final isActive = luciState is LuciLoaded;

    return GestureDetector(
      onTap: () => _showOptions(context, ref),
      child: SizedBox(
        width: 140,
        height: 185,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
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
            borderRadius: BorderRadius.circular(19),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: isActive
                          ? const [CkColors.primary500, CkColors.primary600, CkColors.primary700]
                          : const [
                              CkColors.neutral500,
                              CkColors.neutral600,
                            ],
                    ),
                  ),
                ),
                Positioned.fill(
                  child: Image.asset(
                    'assets/images/luci.jpeg',
                    fit: BoxFit.cover,
                    errorBuilder: (_, e, s) => Container(
                      color: CkBnk.bnk2,
                      alignment: Alignment.center,
                      child: const Icon(
                        HugeIcons.strokeRoundedRobot01,
                        size: 36,
                        color: CkColors.white70,
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: Container(
                    color: CkColors.neutral1000.withValues(alpha: 0.22),
                  ),
                ),
                // Status dot — always disconnected
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: CkColors.error500,
                      shape: BoxShape.circle,
                      border: Border.all(color: CkColors.neutral0, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: CkColors.error500.withValues(alpha: 0.4),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  bottom: 10,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Text(
                      'Luci',
                      style: theme.textTheme.titleMedium?.copyWith(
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
        ),
      ),
    );
  }

  void _showOptions(BuildContext context, WidgetRef ref) {
    showAppBottomSheet(
      context: context,
      heightFactor: 0.30,
      child: _LuciOptionsSheet(ref: ref),
    );
  }
}

class _LuciOptionsSheet extends StatelessWidget {
  final WidgetRef ref;
  const _LuciOptionsSheet({required this.ref});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final luciState = ref.read(luciProvider);
    final businessId = luciState is LuciLoaded
        ? luciState.agent.businessId
        : luciState is LuciNotConfigured
            ? luciState.businessId
            : null;

    return Material(
      color: bg,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: CkColors.neutral500.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              _LuciOptionTile(
                icon: HugeIcons.strokeRoundedCall,
                label: 'Test Luci',
                onTap: () {
                  Navigator.pop(context);
                  if (luciState is LuciLoaded) {
                    context.push(
                      '/luci/test/${luciState.agent.id}/${luciState.agent.businessId}',
                    );
                  } else if (businessId != null) {
                    context.push('/luci/test/0/$businessId');
                  } else {
                    context.push('/office/settings-luci');
                  }
                },
              ),
              const SizedBox(height: 10),
              _LuciOptionTile(
                icon: HugeIcons.strokeRoundedSettings01,
                label: 'Configuración',
                onTap: () {
                  Navigator.pop(context);
                  context.push('/office/settings-luci');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LuciOptionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _LuciOptionTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: ElevatedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 20),
        label: Text(label),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.luci,
          foregroundColor: CkColors.neutral0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
