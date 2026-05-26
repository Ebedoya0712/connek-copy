import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ClientDashboardOrders extends ConsumerStatefulWidget {
  const ClientDashboardOrders({super.key});

  @override
  ConsumerState<ClientDashboardOrders> createState() =>
      _ClientDashboardOrdersState();
}

class _ClientDashboardOrdersState extends ConsumerState<ClientDashboardOrders>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: SafeArea(child: Center(child: Text('Orders - Work in Progress'))),
    );
  }
}
