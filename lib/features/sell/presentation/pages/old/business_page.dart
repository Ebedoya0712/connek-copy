import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/ui/componentes/typography.dart';
import 'package:shadcn_ui/shadcn_ui.dart' as shad;
import '../../../../../core/ui/componentes/widgets/layout.dart';
import '../../../../../core/ui/componentes/widgets/empty_space.dart';
import '../../../../../core/theme/locale_provider.dart';

import '../../views/contacts/business_contacts_page.dart';
import '../../views/dashboard/business_dashboard_overview.dart';
import '../../../../marketing/presentation/pages/marketing_page.dart';
import '../../providers/business_provider.dart';
import '../../views/services/business_services_page.dart';
import '../../views/admin/business_profile_page.dart';
import '../../views/sales/business_proposals_widget.dart';
import '../../views/finances/business_invoices_widget.dart';
import '../../views/sales/business_bookings_page.dart';
import '../../widgets/business_menu_widget.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessPageSorted extends ConsumerStatefulWidget {
  const BusinessPageSorted({super.key});

  @override
  ConsumerState<BusinessPageSorted> createState() => _BusinessPageSortedState();
}

class _BusinessPageSortedState extends ConsumerState<BusinessPageSorted> {
  PageController? _pageController;

  @override
  void initState() {
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Sync PageController with DefaultTabController
    final tabController = DefaultTabController.of(context);
    if (_pageController == null) {
      _pageController = PageController(initialPage: tabController.index);
    } else if (_pageController!.hasClients &&
        tabController.index !=
            (_pageController!.page?.round() ?? tabController.index)) {
      _pageController!.jumpToPage(tabController.index);
    }
  }

  @override
  void dispose() {
    _pageController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tabController = DefaultTabController.of(context);
    final selectedIndex = tabController.index;
    final inShell = context.findAncestorWidgetOfExactType<AppLayout>() != null;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppBreakpoints.ultraWide),
            child: Column(
              children: [
                if (!inShell) ...[
                  const EmptySpace(),
                  BusinessMenuWidget(
                    selectedIndex: selectedIndex,
                    onTabSelected: (index) {
                      ref.read(businessTabIndexProvider.notifier).state = index;
                    },
                  ),
                  const SizedBox(height: 8),
                ],
                Expanded(
                  child: PageView.builder(
                    controller: _pageController!,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: 7,
                    onPageChanged: (index) {
                      tabController.animateTo(index);
                    },
                    itemBuilder: (context, index) => _buildBusinessView(index),
                  ),
                ),
              ],
            ),
          ),
      ),
    );
  }
}

// Redefine BusinessPage to redirect to BusinessPageSorted for consistency everywhere
class BusinessPage extends ConsumerWidget {
  const BusinessPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const DefaultTabController(
      length: 7,
      child: BusinessPageSorted(),
    );
  }
}

// Helper to build the current view for AnimatedSwitcher
Widget _buildBusinessView(int index) {
  switch (index) {
    case 0:
      return const BusinessDashboardOverview(key: ValueKey('business-0'));
    case 1:
      return const BusinessContactsWidget(key: ValueKey('business-1'));
    case 2:
      return const BusinessSalesTab(key: ValueKey('business-2'));
    case 3:
      return const BusinessProposalsWidget(key: ValueKey('business-3'));
    case 4:
      return const BusinessServicesWidget(key: ValueKey('business-4'));
    case 5:
      return const BusinessProfileWidget(key: ValueKey('business-5'));
    case 6:
      return const MarketingPage(key: ValueKey('business-6'));
    default:
      return const SizedBox.shrink(key: ValueKey('business-default'));
  }
}

class BusinessSalesTab extends ConsumerWidget {
  const BusinessSalesTab({super.key});

  static const _activeGradient = LinearGradient(
    colors: [CkColors.primary500, CkColors.primary700],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(selectedSalesViewProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final t = ref.watch(translationProvider).value ?? {};

    final chips = [
      ('invoices', t['subnav_invoices'] ?? 'Invoices'),
      ('bookings', t['subnav_bookings'] ?? 'Bookings'),
    ];

    return Column(
      children: [
        // Sub-navigation for Sales
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.08)
                    : CkColors.neutral1000.withValues(alpha: 0.06),
              ),
            ),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: chips.indexed.map((entry) {
                final i = entry.$1;
                final (id, label) = entry.$2;
                final isSelected = view == id;
                return Padding(
                  padding: EdgeInsets.only(left: i == 0 ? 0 : 8),
                  child: _SalesChip(
                    id: id,
                    label: label,
                    isSelected: isSelected,
                    isDark: isDark,
                    gradient: _activeGradient,
                    onTap: () =>
                        ref.read(selectedSalesViewProvider.notifier).state = id,
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        // Content
        Expanded(
          child: Builder(
            builder: (context) {
              switch (view) {
                case 'invoices':
                  return const BusinessInvoicesWidget();
                case 'bookings':
                  return const BusinessBookingsWidget();
                default:
                  return const BusinessInvoicesWidget();
              }
            },
          ),
        ),
      ],
    );
  }
}

class _SalesChip extends StatelessWidget {
  final String id;
  final String label;
  final bool isSelected;
  final bool isDark;
  final LinearGradient gradient;
  final VoidCallback onTap;

  const _SalesChip({
    required this.id,
    required this.label,
    required this.isSelected,
    required this.isDark,
    required this.gradient,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          gradient: isSelected ? gradient : null,
          color: isSelected
              ? null
              : (isDark
                    ? CkColors.neutral0.withValues(alpha: 0.08)
                    : CkColors.neutral1000.withValues(alpha: 0.05)),
          borderRadius: BorderRadius.circular(20),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: CkColors.primary500.withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected
                ? CkColors.neutral0
                : (isDark
                      ? CkColors.neutral0.withValues(alpha: 0.6)
                      : CkColors.neutral1000.withValues(alpha: 0.55)),
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

// ignore: unused_element
class _BusinessPlaceholder extends StatelessWidget {
  final String title;
  const _BusinessPlaceholder({required this.title});

  @override
  Widget build(BuildContext context) {
    final theme = shad.ShadTheme.of(context);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            HugeIcons.strokeRoundedPenTool01,
            size: 48,
            color: theme.colorScheme.mutedForeground.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 16),
          AppText.h3(
            '$title - Coming Soon',
            style: TextStyle(color: theme.colorScheme.mutedForeground),
          ),
        ],
      ),
    );
  }
}
