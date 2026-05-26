import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:connek_frontend/features/booking/models/booking_model.dart';
import '../../../core/network/api_client.dart';
import '../../../features/auth/providers/accounts_provider.dart';

import 'package:connek_frontend/features/booking/services/booking_service.dart';
import 'package:connek_frontend/features/booking/models/booking_resource_usage_model.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/core/services/wallet_service.dart';
import 'package:connek_frontend/features/settings/providers/profile_provider.dart';

// Global Service Instance
final bookingServiceProvider = Provider<BookingService>((ref) {
  final apiService = ref.watch(apiClientProvider);
  return BookingService(apiService, ref);
});

// Family Notifier to handle lists
final bookingListProvider =
    AsyncNotifierProvider.family<
      BookingListNotifier,
      List<BookingModel>,
      String
    >(BookingListNotifier.new);

class BookingListNotifier
    extends FamilyAsyncNotifier<List<BookingModel>, String> {
  RealtimeChannel? _channel;

  @override
  Future<List<BookingModel>> build(String arg) async {
    // React to account changes — rebuild when user switches business/client
    ref.watch(accountsProvider);

    // Supabase realtime: auto-refresh when a booking is inserted or updated.
    // We manage the channel ourselves (not inside watch) to avoid recreating
    // it on every state change, which would cause a refresh loop.
    final businessId = ref.read(businessIdProvider);
    if (businessId != null && _channel == null) {
      _channel = Supabase.instance.client
          .channel('bookings_rt_${arg}_$businessId')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'bookings',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'business_id',
              value: businessId,
            ),
            callback: (_) => _silentRefresh(),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'bookings',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'business_id',
              value: businessId,
            ),
            callback: (_) => _silentRefresh(),
          )
          .subscribe();
      ref.onDispose(() {
        _channel?.unsubscribe();
        _channel = null;
      });
    }

    final service = ref.read(bookingServiceProvider);
    return service.fetchBookings(role: arg);
  }

  // Refresh without setting loading state — keeps current data visible while
  // the new fetch completes, avoiding the timeline disappearing on every push.
  Future<void> _silentRefresh() async {
    final service = ref.read(bookingServiceProvider);
    final next = await AsyncValue.guard(() => service.fetchBookings(role: arg));
    state = next;
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    final service = ref.read(bookingServiceProvider);
    state = await AsyncValue.guard(() => service.fetchBookings(role: arg));
  }

  Future<String?> createPaymentLink(String bookingId) async {
    final service = ref.read(bookingServiceProvider);
    return service.createStripeCheckoutSession(bookingId);
  }
}

// Single Booking Provider (for Details Page).
// Detects whether the active account is acting on behalf of a business
// (owner OR staff) so the model maps the counterpart correctly
// (client name + photo when seen from the business side).
final bookingDetailsProvider = FutureProvider.family<BookingModel?, String>((
  ref,
  id,
) async {
  final service = ref.read(bookingServiceProvider);
  final accounts = ref.watch(accountsProvider).valueOrNull;
  final isBusiness =
      accounts != null && accounts.businessId != null;
  return service.getBookingById(id, isBusiness: isBusiness);
});

// Booking resource usages provider
final bookingResourceUsagesProvider =
    FutureProvider.family<List<BookingResourceUsageModel>, String>(
      (ref, id) async {
        final service = ref.read(bookingServiceProvider);
        return service.listBookingResourceUsages(id);
      },
    );

// Booking invoice provider (stored invoice for a completed booking)
final bookingInvoiceProvider =
    FutureProvider.family<Map<String, dynamic>?, String>((ref, id) {
      final service = ref.read(bookingServiceProvider);
      return service.getBookingInvoice(id);
    });

// Business resources provider (for dropdown selection when consuming)
final businessResourcesProvider =
    FutureProvider.family<List<Map<String, dynamic>>, int>((ref, businessId) {
      final repo = ref.read(businessRepositoryProvider);
      return repo.getResources(businessId);
    });

// Business staff provider — re-exported from business_employees_provider.dart
// (removed duplicate, use import from features/sell/providers/business_employees_provider.dart)

// Team members assigned to a booking
final bookingTeamProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>((ref, bookingId) {
      final service = ref.read(bookingServiceProvider);
      return service.getBookingTeam(bookingId);
    });

// Full public business profile — used by the booking details participants card
final businessPublicProfileProvider =
    FutureProvider.family<Map<String, dynamic>?, int>((ref, businessId) async {
      if (businessId == 0) return null;
      final api = ref.read(apiClientProvider);
      try {
        final res = await api.get('/business/full/$businessId');
        if (res is Map && res['success'] == true) {
          return Map<String, dynamic>.from(res['data'] as Map);
        }
      } catch (e) {
        debugPrint('businessPublicProfileProvider error: $e');
      }
      return null;
    });

// Action Providers
final bookingUpdateProvider = Provider((ref) => BookingController(ref));

class BookingController {
  final Ref ref;
  BookingController(this.ref);

  Future<bool> cancelBooking(String id, String role) async {
    final service = ref.read(bookingServiceProvider);
    final success = await service.cancelBooking(id);
    if (success) {
      ref.invalidate(bookingListProvider(role));
      ref.invalidate(bookingDetailsProvider(id));
    }
    return success;
  }

  Future<Map<String, dynamic>> reschedule({
    required String id,
    required DateTime startTime,
    required DateTime endTime,
    required String role,
  }) async {
    final service = ref.read(bookingServiceProvider);
    final result = await service.rescheduleBooking(
      bookingId: id,
      startTime: startTime,
      endTime: endTime,
    );
    if (result['success'] == true) {
      ref.invalidate(bookingListProvider(role));
      ref.invalidate(bookingDetailsProvider(id));
    }
    return result;
  }

  Future<void> confirmBooking(String id, String role) async {
    final service = ref.read(bookingServiceProvider);
    await service.updateBookingStatus(id, BookingStatus.confirmed);
    
    try {
      final bk = await service.getBookingById(id);
      if (bk != null) {
        final supabase = Supabase.instance.client;
        final numericId = int.tryParse(id.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
        final clientId = int.tryParse(bk.client.id) ?? 0;
        final businessId = bk.agent.businessId ?? 0;
        
        final bookingIdForUrl = numericId > 0 ? numericId : id;

        // Notify client
        if (clientId > 0) {
          await supabase.from('notifications').insert({
            'client_id': clientId,
            'category': 'booking',
            'title': 'Reserva confirmada ✅',
            'body': 'Tu reserva con ${bk.agent.name.isNotEmpty ? bk.agent.name : "el negocio"} ha sido confirmada.',
            'metadata': {'booking_id': bookingIdForUrl, 'status': 'confirmed'},
            'action_url': '/client/booking?id=$bookingIdForUrl',
          });
        }

        // Notify business owner
        if (businessId > 0) {
          final bizData = await supabase.from('business').select('owner_user').eq('id', businessId).maybeSingle();
          if (bizData != null && bizData['owner_user'] != null) {
            await supabase.from('notifications').insert({
              'user_id': bizData['owner_user'],
              'category': 'booking',
              'title': 'Reserva confirmada ✅',
              'body': 'Has confirmado la reserva de ${bk.client.name}.',
              'metadata': {'booking_id': bookingIdForUrl, 'status': 'confirmed'},
              'action_url': '/business/bookings/$bookingIdForUrl',
              'business_bool': true,
            });
          }
        }
      }
    } catch (e) {
      debugPrint('Error creating confirmation notifications: $e');
    }

    ref.invalidate(bookingListProvider(role));
    ref.invalidate(bookingDetailsProvider(id));
  }

  Future<void> startService(String id, String role) async {
    final service = ref.read(bookingServiceProvider);
    await service.updateBookingStatus(id, BookingStatus.inProgress);
    ref.invalidate(bookingListProvider(role));
    ref.invalidate(bookingDetailsProvider(id));
  }

  Future<void> completeBooking(String id, String role) async {
    final service = ref.read(bookingServiceProvider);
    await service.completeBooking(id);
    ref.invalidate(bookingListProvider(role));
    ref.invalidate(bookingDetailsProvider(id));
  }

  Future<bool> createManualBooking({
    required int clientId,
    required int serviceId,
    required DateTime date,
    String? idempotencyKey,
  }) async {
    final service = ref.read(bookingServiceProvider);
    final success = await service.createManualBooking(
      clientId: clientId,
      serviceId: serviceId,
      date: date,
      idempotencyKey: idempotencyKey ?? const Uuid().v4(),
    );
    if (success) {
      ref.invalidate(bookingListProvider('business'));
      ref.invalidate(bookingListProvider('client'));
    }
    return success;
  }

  Future<bool> createClientBooking({
    required int businessId,
    required int serviceId,
    required DateTime date,
    int? assignedStaffId,
    int? durationMinutes,
    int? addressId,
    String? idempotencyKey,
  }) async {
    final service = ref.read(bookingServiceProvider);
    final success = await service.createClientBooking(
      businessId: businessId,
      serviceId: serviceId,
      date: date,
      assignedStaffId: assignedStaffId,
      durationMinutes: durationMinutes,
      addressId: addressId,
      idempotencyKey: idempotencyKey ?? const Uuid().v4(),
    );
    if (success) {
      ref.invalidate(bookingListProvider('business'));
      ref.invalidate(bookingListProvider('client'));
    }
    return success;
  }

  Future<bool> deleteBooking(String id, String role) async {
    final service = ref.read(bookingServiceProvider);
    final success = await service.deleteBooking(id);
    if (success) {
      ref.invalidate(bookingListProvider(role));
      // If detail view needs to pop, UI handles it
    }
    return success;
  }

  Future<bool> rebook(
    String id,
    DateTime date,
    String start,
    String end,
    String role,
  ) async {
    final service = ref.read(bookingServiceProvider);
    final success = await service.rebook(
      id,
      date: date,
      startTime: start,
      endTime: end,
    );
    if (success) {
      ref.invalidate(bookingListProvider(role));
    }
    return success;
  }

  Future<bool> consumeResourceOnBooking({
    required String bookingId,
    required int businessId,
    required int resourceId,
    required double quantity,
    bool billable = true,
    String? unit,
    int? unitPriceCents,
    int? unitCostCents,
    String? notes,
    int? createdByEmployeeId,
    Map<String, dynamic>? metadata,
  }) async {
    final service = ref.read(bookingServiceProvider);
    final result = await service.consumeBookingResourceUsage(
      bookingId: bookingId,
      businessId: businessId,
      resourceId: resourceId,
      quantity: quantity,
      billable: billable,
      unit: unit,
      unitPriceCents: unitPriceCents,
      unitCostCents: unitCostCents,
      notes: notes,
      createdByEmployeeId: createdByEmployeeId,
      metadata: metadata,
    );

    if (result != null) {
      ref.invalidate(bookingResourceUsagesProvider(bookingId));
      ref.invalidate(bookingDetailsProvider(bookingId));
      return true;
    }
    return false;
  }

  Future<bool> deleteResourceUsage({
    required String bookingId,
    required int usageId,
  }) async {
    final service = ref.read(bookingServiceProvider);
    final ok = await service.deleteBookingResourceUsage(
      bookingId: bookingId,
      usageId: usageId,
    );
    if (ok) {
      ref.invalidate(bookingResourceUsagesProvider(bookingId));
      ref.invalidate(bookingDetailsProvider(bookingId));
    }
    return ok;
  }

  Future<Map<String, dynamic>?> emitInvoiceOnBooking({
    required String bookingId,
    String? invoiceNumber,
    int? issuedByEmployeeId,
  }) async {
    final service = ref.read(bookingServiceProvider);
    final invoice = await service.emitBookingInvoice(
      bookingId: bookingId,
      invoiceNumber: invoiceNumber,
      issuedByEmployeeId: issuedByEmployeeId,
    );
    // Refresh invoice + usages + details (totals)
    ref.invalidate(bookingInvoiceProvider(bookingId));
    ref.invalidate(bookingResourceUsagesProvider(bookingId));
    ref.invalidate(bookingDetailsProvider(bookingId));
    return invoice;
  }

  Future<bool> assignEmployee(
    String bookingId,
    int employeeId, {
    String role = 'member',
    int? assignedByEmployeeId,
  }) async {
    final service = ref.read(bookingServiceProvider);
    final ok = await service.assignEmployee(
      bookingId,
      employeeId: employeeId,
      role: role,
      assignedByEmployeeId: assignedByEmployeeId,
    );
    if (ok) ref.invalidate(bookingTeamProvider(bookingId));
    return ok;
  }

  Future<bool> removeEmployee(String bookingId, int employeeId) async {
    final service = ref.read(bookingServiceProvider);
    final ok = await service.removeEmployee(bookingId, employeeId);
    if (ok) ref.invalidate(bookingTeamProvider(bookingId));
    return ok;
  }

  Future<int?> chargeBooking({
    required String bookingId,
    required int businessId,
    required int amountCents,
    int? paymentMethodId,
    String? paymentMethodStripeId,
    String? description,
    int? serviceId,
    int? oboBusinessId,
  }) async {
    final walletService = ref.read(walletServiceProvider);
    final profile = ref.read(profileProvider).value;
    if (profile == null) return null;

    try {
      final numericBookingId = int.tryParse(
        bookingId.replaceAll(RegExp(r'[^0-9]'), ''),
      );

      final transactionId = await walletService.chargePurchase(
        clientId: profile.id,
        businessId: businessId,
        amountCents: amountCents,
        paymentMethodId: paymentMethodId,
        paymentMethodStripeId: paymentMethodStripeId,
        description: description ?? 'Pago de reserva $bookingId',
        serviceId: serviceId,
        bookingId: numericBookingId,
        oboBusinessId: oboBusinessId,
      );

      // Invalidate dependencies to show it's paid
      ref.invalidate(bookingDetailsProvider(bookingId));
      ref.invalidate(bookingListProvider('client'));

      return transactionId;
    } catch (e) {
      debugPrint('Error charging booking: $e');
      rethrow;
    }
  }
}
