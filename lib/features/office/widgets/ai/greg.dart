import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/app_bottom_sheet.dart';
import '../../../../core/theme/locale_provider.dart';
import '../../providers/greg_provider.dart';
import 'test_greg.dart';
import 'greg_settings.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Self-contained Greg AI agent card.
/// No configuration needed — reads its own state from [gregProvider].
class GregAgentCard extends ConsumerWidget {
  const GregAgentCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final gregState = ref.watch(gregProvider);
    final isActive = gregState is GregLoaded && gregState.greg.subscriptionActive;

    return GestureDetector(
      onTap: () => _showOptions(context, ref),
      child: SizedBox(
        width: 140,
        height: 185,
        child: Container(
          decoration: BoxDecoration(
            color: theme.cardColor,
            borderRadius: BorderRadius.circular(20),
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
            borderRadius: BorderRadius.circular(19),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  'assets/images/GREG_CARD_1.png',
                  fit: BoxFit.cover,
                ),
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
                  top: 8,
                  right: 8,
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: isActive
                          ? CkColors.success500
                          : CkColors.error500,
                      shape: BoxShape.circle,
                      border: Border.all(color: CkColors.neutral0, width: 2),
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
                Positioned(
                  bottom: 10,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Text(
                      'Greg',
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
      child: _GregOptionsSheet(ref: ref),
    );
  }
}

class _GregOptionsSheet extends StatelessWidget {
  final WidgetRef ref;
  const _GregOptionsSheet({required this.ref});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;

    return Consumer(
      builder: (context, cRef, _) {
        final t = cRef.watch(translationProvider).value ?? {};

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
                  _GregOptionTile(
                    icon: HugeIcons.strokeRoundedMessage01,
                    label: t['greg_test'] ?? 'Test Greg',
                    onTap: () {
                      Navigator.pop(context);
                      final state = ref.read(gregProvider);
                      if (state is GregLoaded) {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute(
                            builder: (_) => GregTestChatPage(
                              businessId: state.greg.businessId,
                            ),
                          ),
                        );
                      } else {
                        AppDialog.alert(
                          context,
                          title: 'Greg',
                          description: t['greg_not_ready'] ?? 'Greg no está listo aún.',
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  _GregOptionTile(
                    icon: HugeIcons.strokeRoundedSettings01,
                    label: t['settings'] ?? 'Settings',
                    onTap: () {
                      Navigator.pop(context);
                      final state = ref.read(gregProvider);
                      if (state is GregLoaded) {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute(
                            builder: (_) => OfficeSettingsGregPage(greg: state.greg),
                          ),
                        );
                      } else {
                        AppDialog.alert(
                          context,
                          title: 'Greg',
                          description: t['greg_not_ready'] ?? 'Greg no está listo aún.',
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _GregOptionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _GregOptionTile({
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
          backgroundColor: AppColors.greg,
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
