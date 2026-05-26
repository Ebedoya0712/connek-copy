import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// Dashboard Views
import 'views/overview/client_overview_page.dart';
import 'views/requests/client_requests_page.dart';
import 'views/booking/client_booking_page.dart';
import 'views/invoices/client_invoices_page.dart';
import 'views/bookmarks/client_bookmarks_page.dart';

class ClientPage extends ConsumerStatefulWidget {
  const ClientPage({super.key});

  @override
  ConsumerState<ClientPage> createState() => _ClientPageState();
}

class _ClientPageState extends ConsumerState<ClientPage> {
  PageController? _pageController;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Sync PageController with DefaultTabController (Exactly like BusinessPage)
    // AppLayout handles the URL -> Index mapping and provides the correct TabController.
    final tabController = DefaultTabController.of(context);

    if (_pageController == null) {
      // First load or rebuild
      _pageController = PageController(initialPage: tabController.index);
    } else if (_pageController!.hasClients) {
      // Check if we need to sync
      final currentPage = _pageController!.page?.round() ?? -1;
      if (currentPage != tabController.index) {
        _pageController!.jumpToPage(tabController.index);
      }
    }
  }

  @override
  void dispose() {
    _pageController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PageView(
      controller: _pageController,
      physics: const NeverScrollableScrollPhysics(),
      children: const [
        // 0. Resumen
        ClientDashboardOverview(),

        // 1. Solicitudes
        ClientDashboardRequests(),

        // 2. Bookings
        ClientDashboardBooking(),

        // 3. Mis Facturas
        ClientDashboardInvoices(),

        // 4. Empresas/Servicios guardados
        ClientDashboardBookmarks(),
      ],
    );
  }
}
