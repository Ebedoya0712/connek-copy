import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'business_service_sheet.dart';

class BusinessSheetCreateService extends StatelessWidget {
  const BusinessSheetCreateService({super.key});

  @override
  Widget build(BuildContext context) {
    Map<String, dynamic>? serviceToEdit;

    try {
      final extra = GoRouterState.of(context).extra;
      serviceToEdit = (extra is Map<String, dynamic>?) ? extra : null;
    } catch (_) {
      // Not in a GoRouter context or no state available
      serviceToEdit = null;
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: BusinessServiceSheet(
          serviceToEdit: serviceToEdit,
          inSheet: false,
        ),
      ),
    );
  }
}
