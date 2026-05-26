import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'providers/office_provider.dart';
import 'providers/office_staff_provider.dart';
import 'providers/office_assets_provider.dart';
import 'providers/luci_provider.dart';
import 'jobs/providers/jobs_provider.dart';
import 'widgets/office_my_bots_widget.dart';
import 'widgets/office_marketplace_widget.dart';
import 'jobs/jobs_page.dart';
import 'assets/assets_page.dart';
import 'storage/storage_page.dart';

import '../../features/auth/providers/accounts_provider.dart';
import '../../core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class OfficePage extends ConsumerStatefulWidget {
  const OfficePage({super.key});

  @override
  ConsumerState<OfficePage> createState() => _OfficePageState();
}

class _OfficePageState extends ConsumerState<OfficePage> {
  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final accounts = await ref.read(accountsProvider.future);
      final bId = accounts?.businessId;
      if (bId == null) return;
      if (!mounted) return;

      ref.read(officeBusinessIdProvider.notifier).state = bId;
      try {
        await ref.read(luciProvider.notifier).load(bId);
      } catch (e) {
        debugPrint('Error loading Luci: $e');
      }
    } catch (e) {
      debugPrint('Error in OfficePage _loadData: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor = Theme.of(context).scaffoldBackgroundColor;
    final selectedIndex = ref.watch(officeSelectedIndexProvider);

    ref.listen<int>(officeSelectedIndexProvider, (prev, next) {
      if (next == 0) ref.invalidate(jobsProvider);
      if (next == 1) {
        ref.invalidate(officeStaffProvider);
        ref.invalidate(officeAssetsProvider);
      }
    });

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          Container(color: backgroundColor),
          Positioned(
            top: -120,
            right: -60,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: CkColors.success500.withValues(alpha: isDark ? 0.10 : 0.14),
              ),
            ),
          ),
          Positioned(
            top: 120,
            left: -80,
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: CkColors.info500.withValues(alpha: isDark ? 0.08 : 0.11),
              ),
            ),
          ),
          Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppBreakpoints.ultraWide,
                ),
                child: Column(
                  children: [
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        switchInCurve: Curves.easeOutQuad,
                        switchOutCurve: Curves.easeInQuad,
                        transitionBuilder: (child, animation) {
                          final offsetAnimation = Tween<Offset>(
                            begin: const Offset(0.03, 0.0),
                            end: Offset.zero,
                          ).animate(animation);
                          return FadeTransition(
                            opacity: animation,
                            child: SlideTransition(
                              position: offsetAnimation,
                              child: child,
                            ),
                          );
                        },
                        child: _buildOfficeView(selectedIndex),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  // Helper to build current Office tab view for AnimatedSwitcher
  // Tabs: 0=Jobs, 1=Assets, 2=Storage, 3=Bots, 4=Marketplace
  Widget _buildOfficeView(int index) {
    switch (index) {
      case 0:
        return const JobsPage(key: ValueKey('office-0'));
      case 1:
        return const AssetsPage(key: ValueKey('office-1'));
      case 2:
        return const StoragePage(key: ValueKey('office-2'));
      case 3:
        return const OfficeMyBotsWidget(key: ValueKey('office-3'));
      case 4:
        return const OfficeMarketplaceWidget(key: ValueKey('office-4'));
      default:
        return const SizedBox.shrink(key: ValueKey('office-default'));
    }
  }
}
