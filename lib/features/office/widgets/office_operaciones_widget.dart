import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'office_bookings_widget.dart';
import 'office_invoices_widget.dart';
import 'office_resources_widget.dart';

class OfficeOperacionesWidget extends StatefulWidget {
  const OfficeOperacionesWidget({super.key});

  @override
  State<OfficeOperacionesWidget> createState() =>
      _OfficeOperacionesWidgetState();
}

class _OfficeOperacionesWidgetState extends State<OfficeOperacionesWidget>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shadTheme = ShadTheme.of(context);

    return Column(
      children: [
        const SizedBox(height: 60),
        Material(
          color: shadTheme.colorScheme.card,
          child: TabBar(
            controller: _tabController,
            labelColor: shadTheme.colorScheme.primary,
            unselectedLabelColor: shadTheme.colorScheme.mutedForeground,
            indicatorColor: shadTheme.colorScheme.primary,
            indicatorSize: TabBarIndicatorSize.label,
            dividerColor: shadTheme.colorScheme.border,
            tabs: const [
              Tab(text: 'Reservaciones'),
              Tab(text: 'Facturas'),
              Tab(text: 'Recursos'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: const [
              OfficeBookingsWidget(),
              OfficeInvoicesWidget(),
              OfficeResourcesWidget(),
            ],
          ),
        ),
      ],
    );
  }
}
