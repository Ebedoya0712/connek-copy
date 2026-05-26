import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/features/booking/views/booking_details_page.dart';

/// Thin wrapper around [BookingDetailsPage] that presents it as a modal
/// bottom sheet. Kept so existing callers (`BookingDetailsSheet.show(...)`)
/// keep working while the page itself owns the UI.
class BookingDetailsSheet extends ConsumerWidget {
  final String bookingId;
  final bool isBusinessView;

  const BookingDetailsSheet({
    super.key,
    required this.bookingId,
    this.isBusinessView = false,
  });

  static void show(
    BuildContext context,
    String bookingId, {
    bool isBusinessView = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor:
          isDark ? AppColors.darkBackground : AppColors.lightBackground,
      builder: (_) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.92,
        child: BookingDetailsSheet(
          bookingId: bookingId,
          isBusinessView: isBusinessView,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return BookingDetailsPage(
      bookingId: bookingId,
      isClientView: !isBusinessView,
      inSheet: true,
    );
  }
}
