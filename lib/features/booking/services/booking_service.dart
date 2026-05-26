import 'dart:convert';
import 'package:flutter/foundation.dart'; // For debugPrint
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../features/auth/providers/accounts_provider.dart';
import '../../../core/network/api_client.dart';
import 'package:connek_frontend/features/settings/providers/profile_provider.dart';
import 'package:connek_frontend/features/booking/models/booking_model.dart';
import 'package:connek_frontend/features/booking/models/booking_resource_usage_model.dart';
import 'package:connek_frontend/core/utils/display.dart';

class BookingService {
  final ApiClient _apiService;
  final Ref _ref;
  SupabaseClient get _supabase => Supabase.instance.client;

  BookingService(this._apiService, this._ref);

  Future<List<BookingModel>> fetchBookings({required String role}) async {
    try {
      if (role == 'business') {
        return await _fetchBusinessBookings();
      } else {
        return await _fetchClientBookings();
      }
    } catch (e) {
      debugPrint('Error fetching bookings: $e');
      return [];
    }
  }

  Future<List<BookingModel>> _fetchBusinessBookings() async {
    final activeBusiness = _ref.read(activeBusinessProvider);
    final businessId = activeBusiness?.id;

    if (businessId == null) {
      debugPrint('⚠️ _fetchBusinessBookings: no businessId found');
      return [];
    }

    debugPrint('📋 _fetchBusinessBookings: using businessId=$businessId');

    try {
      final response = await _apiService.get('/bookings/business/$businessId');

      if (response is Map) {
        final raw = response['data'] ?? response['bookings'];
        if (raw is List && raw.isNotEmpty) {
          return _enrichAndMapList(raw, isBusiness: true);
        }
      } else if (response is List && response.isNotEmpty) {
        return _enrichAndMapList(response, isBusiness: true);
      }
    } catch (e) {
      debugPrint('API Error fetching business bookings: $e');
    }

    return [];
  }

  // Client dashboard bookings:
  //   client  active → GET /bookings/client/{client_id}
  //   business active → GET /bookings/business/{business_id}?side=buy
  Future<List<BookingModel>> _fetchClientBookings() async {
    final isBusinessActive = _ref.read(isBusinessAccountActiveProvider);
    if (isBusinessActive) {
      final activeBusiness = _ref.read(activeBusinessProvider);
      if (activeBusiness == null) {
        debugPrint('fetchClientBookings: no active business');
        return [];
      }
      try {
        final response = await _apiService.get(
          '/bookings/business/${activeBusiness.id}',
          queryParameters: {'side': 'buy'},
        );
        if (response is Map) {
          final raw = response['data'] ?? response['bookings'];
          if (raw is List) {
            return _enrichAndMapList(raw, isBusiness: false);
          }
        }
      } catch (e) {
        debugPrint('fetchClientBookings (business active) error: $e');
      }
      return [];
    }

    // Client account active — prefer accountsProvider, fallback to profileProvider
    final clientId =
        _ref.read(clientIdProvider) ?? _ref.read(profileProvider).value?.id;
    if (clientId == null) {
      debugPrint('fetchClientBookings: clientId is null');
      return [];
    }
    try {
      final response = await _apiService.get('/bookings/client/$clientId');
      if (response is Map) {
        final raw = response['data'] ?? response['bookings'];
        if (raw is List) {
          return _enrichAndMapList(raw, isBusiness: false);
        }
      }
    } catch (e) {
      debugPrint('fetchClientBookings (client active) error: $e');
    }
    return [];
  }

  Future<BookingModel?> getBookingById(
    String id, {
    bool isBusiness = false,
  }) async {
    final numericId = int.tryParse(id.replaceAll(RegExp(r'[^0-9]'), ''));
    if (numericId == null) return null;

    try {
      final response = await _apiService.get('/bookings/$numericId');
      if (response != null && response['success'] == true) {
        final data = Map<String, dynamic>.from(response['data'] as Map);
        await Future.wait([
          _enrichWithService(data),
          _enrichWithBusiness(data),
          _enrichWithAddress(data),
        ]);
        // ── TEMP DEBUG: trace payload + branch decision for participant card ──
        debugPrint(
          '[BookingDetails] id=$numericId isBusiness=$isBusiness '
          'client_id=${data['client_id']} obo=${data['obo_business_id']} '
          'business_id=${data['business_id']}',
        );
        debugPrint('[BookingDetails] client=${data['client']}');
        debugPrint('[BookingDetails] resources=${data['resources']}');
        // ──────────────────────────────────────────────────────────────────────
        return _mapBackendBookingToModel(data, isBusiness: isBusiness);
      }
    } catch (e) {
      debugPrint('Error getting booking by id: $e');
    }
    return null;
  }

  /// Fetches the service from the API and injects it into [data]
  /// when the API response has a `service_id` but no nested service object.
  Future<void> _enrichWithService(Map<String, dynamic> data) async {
    // Already has service data from a join — nothing to do.
    if (data['service'] != null || data['services'] != null) return;
    final reqSvc = (data['requests'] is Map)
        ? (data['requests']['services'] ?? data['requests']['service'])
        : null;
    if (reqSvc != null) return;

    final serviceId = (data['service_id'] as num?)?.toInt();
    if (serviceId == null) return;

    // Skip the deprecated `GET /services/{id}` endpoint. The backend never
    // exposed it (the available routes are `/services?business_id=...` and
    // `/services/search`); calling it just produced a flood of HTTP 404 +
    // RPC fallback errors, which the booking-detail page invoked on every
    // rebuild causing 'Skipped 55 frames' jank. Go straight to Supabase
    // which is the working path.
    try {
      final res = await _supabase
          .from('services')
          .select('*')
          .eq('id', serviceId)
          .maybeSingle();
      if (res != null) data['service'] = res;
    } catch (e) {
      debugPrint('_enrichWithService Supabase error: $e');
    }
  }

  /// Fetches business data from the API and injects it into [data]
  /// when the API response has a `business_id` but no nested business object.
  Future<void> _enrichWithBusiness(Map<String, dynamic> data) async {
    // Already has business data from a join — nothing to do.
    if (data['business'] != null) return;

    final businessId = (data['business_id'] as num?)?.toInt();
    if (businessId == null) return;

    try {
      final response = await _apiService.get('/business/full/$businessId');
      if (response != null &&
          response['success'] == true &&
          response['data'] is Map) {
        final biz = Map<String, dynamic>.from(response['data'] as Map);
        data['business'] = {
          'id': biz['id'],
          'name': biz['name'],
          'profile_image': biz['profile_image'],
          'client_id': biz['owner_client_id'] ?? biz['client']?['id'],
          'phone': biz['phone'],
        };
      }
    } catch (e) {
      debugPrint('_enrichWithBusiness error: $e');
    }
  }

  /// Fetches the address from the API (with Supabase fallback) and injects it into [data].
  /// If `address_id` is null, marks the booking as online.
  Future<void> _enrichWithAddress(Map<String, dynamic> data) async {
    if (data['address'] != null) return;

    final addressId = (data['address_id'] as num?)?.toInt();
    if (addressId == null || addressId == 0) {
      data['location'] = 'online';
      return;
    }

    // El endpoint REST `/business/addresses` viene fallando con HTTP
    // Exception (404 / 5xx) tanto via RPC como HTTP en el backend
    // actual. Como Supabase ya nos devuelve la fila directamente desde
    // `business_addresses`, vamos a esa fuente primero para evitar el
    // ruido en logs y la latencia del retry.
    try {
      final res = await _supabase
          .from('business_addresses')
          .select('*')
          .eq('id', addressId)
          .maybeSingle();
      if (res != null) {
        data['address'] = res;
        return;
      }
    } catch (e) {
      debugPrint('_enrichWithAddress supabase fetch error: $e');
    }

    // Fallback REST — sólo si Supabase no devolvió nada. La ruta usa
    // trailing slash que es la forma que el backend acepta.
    try {
      final res = await _apiService.get(
        '/business/addresses/?address_id=$addressId',
      );
      if (res != null && res['success'] == true && res['data'] is Map) {
        data['address'] = Map<String, dynamic>.from(res['data'] as Map);
      }
    } catch (_) {
      // Silenciado a propósito — la llamada es opcional y el caller
      // ya maneja `address == null`.
    }
  }

  Future<List<BookingModel>> _enrichAndMapList(
    List raw, {
    required bool isBusiness,
  }) async {
    final results = <BookingModel>[];
    for (final item in raw) {
      final data = Map<String, dynamic>.from(item as Map);
      await Future.wait([
        _enrichWithService(data),
        _enrichWithBusiness(data),
        _enrichWithAddress(data),
      ]);
      results.add(_mapBackendBookingToModel(data, isBusiness: isBusiness));
    }
    return results;
  }

  Future<void> updateBookingStatus(String id, BookingStatus status) async {
    final numericId = int.tryParse(id.replaceAll(RegExp(r'[^0-9]'), ''));
    if (numericId == null) throw Exception('Invalid booking id: $id');

    final statusStr = switch (status) {
      BookingStatus.cancelled => 'cancelled',
      BookingStatus.completed => 'completed',
      BookingStatus.confirmed => 'accepted',
      BookingStatus.inProgress => 'in_progress',
      BookingStatus.noShow => 'no_show',
      _ => 'pending',
    };

    final response = await _apiService.patch(
      '/bookings/$numericId/status',
      body: {'status': statusStr},
    );
    if (response is Map && response['success'] == false) {
      throw Exception(response['error'] ?? response['message'] ?? 'Status update failed');
    }
  }

  Future<bool> submitBookingFeedback({
    required String bookingId,
    required int rating,
    String? content,
    int? employeeId,
  }) async {
    final numericId = int.tryParse(bookingId.replaceAll(RegExp(r'[^0-9]'), ''));
    if (numericId == null) return false;

    try {
      final response = await _apiService.post(
        '/bookings/$numericId/feedback',
        body: {
          'rating': rating,
          if ((content ?? '').trim().isNotEmpty) 'content': content!.trim(),
          if (employeeId != null) 'employee_id': employeeId,
        },
      );
      return response != null && response['success'] == true;
    } catch (e) {
      debugPrint('Error submitting booking feedback: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>> rescheduleBooking({
    required String bookingId,
    required DateTime startTime,
    required DateTime endTime,
  }) async {
    final numericId = int.tryParse(bookingId.replaceAll(RegExp(r'[^0-9]'), ''));
    if (numericId == null) {
      return {'success': false, 'error': 'ID de reserva inválido'};
    }

    try {
      final response = await _apiService.put(
        '/bookings/$numericId',
        body: {
          'start_time_utc': startTime.toUtc().toIso8601String(),
          'end_time_utc': endTime.toUtc().toIso8601String(),
        },
      );

      if (response != null && response['success'] == true) {
        return {'success': true};
      }
      return {
        'success': false,
        'error':
            response?['error'] ?? response?['message'] ?? 'Error desconocido',
      };
    } catch (e) {
      debugPrint('Error rescheduling booking: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  // ============================================
  // Booking Resource Usages (materials/consumables)
  // ============================================

  int? _parseNumericBookingId(String id) {
    return int.tryParse(id.replaceAll(RegExp(r'[^0-9]'), ''));
  }

  Future<bool> completeBooking(String bookingId) async {
    final numericId = _parseNumericBookingId(bookingId);
    if (numericId == null) return false;
    try {
      final response = await _apiService.put(
        '/bookings/$numericId',
        body: {'end_time_utc': DateTime.now().toUtc().toIso8601String()},
      );
      if (response != null && response['success'] == true) return true;
      debugPrint('completeBooking failed: ${response?['error']}');
      return false;
    } catch (e) {
      debugPrint('completeBooking error: $e');
      return false;
    }
  }

  Future<bool> cancelBooking(String bookingId) async {
    final numericId = _parseNumericBookingId(bookingId);
    if (numericId == null) return false;
    try {
      final response = await _apiService.post(
        '/bookings/$numericId/cancel',
        body: {},
      );
      if (response != null && response['success'] == true) return true;
      debugPrint('cancelBooking failed: ${response?['error']}');
      return false;
    } catch (e) {
      debugPrint('cancelBooking error: $e');
      return false;
    }
  }

  Future<List<BookingResourceUsageModel>> listBookingResourceUsages(
    String bookingId,
  ) async {
    final numericId = _parseNumericBookingId(bookingId);
    if (numericId == null) return [];

    try {
      final response = await _apiService.get(
        '/bookings/$numericId/resource-usages',
      );
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is List) {
          return data
              .whereType<Map>()
              .map(
                (m) => BookingResourceUsageModel.fromJson(
                  Map<String, dynamic>.from(m),
                ),
              )
              .toList();
        }
      }
      return [];
    } catch (e) {
      debugPrint('Error listing booking resource usages: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>?> consumeBookingResourceUsage({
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
    final numericId = _parseNumericBookingId(bookingId);
    if (numericId == null) return null;

    try {
      final response = await _apiService.postForm(
        '/bookings/$numericId/resource-usages/consume',
        fields: {
          'business_id': businessId,
          'resource_id': resourceId,
          'quantity': quantity,
          'billable': billable,
          if (unit != null && unit.trim().isNotEmpty) 'unit': unit.trim(),
          if (unitPriceCents != null) 'unit_price_cents': unitPriceCents,
          if (unitCostCents != null) 'unit_cost_cents': unitCostCents,
          if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
          if (createdByEmployeeId != null)
            'created_by_employee_id': createdByEmployeeId,
          if (metadata != null) 'metadata': jsonEncode(metadata),
        },
      );

      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is Map) {
          return Map<String, dynamic>.from(data);
        }
      }
      return null;
    } catch (e) {
      debugPrint('Error consuming booking resource usage: $e');
      return null;
    }
  }

  // ============================================
  // Booking Invoices (service + materials)
  // ============================================

  Future<Map<String, dynamic>?> getBookingInvoice(String bookingId) async {
    final numericId = _parseNumericBookingId(bookingId);
    if (numericId == null) return null;

    try {
      final response = await _apiService.get('/bookings/$numericId/invoice');
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is Map) return Map<String, dynamic>.from(data);
      }
      return null;
    } catch (e) {
      debugPrint('Error getting booking invoice: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> emitBookingInvoice({
    required String bookingId,
    String? invoiceNumber,
    int? issuedByEmployeeId,
  }) async {
    final numericId = _parseNumericBookingId(bookingId);
    if (numericId == null) return null;

    try {
      final response = await _apiService.postForm(
        '/bookings/$numericId/invoice/emit',
        fields: {
          if (invoiceNumber != null && invoiceNumber.trim().isNotEmpty)
            'invoice_number': invoiceNumber.trim(),
          if (issuedByEmployeeId != null)
            'issued_by_employee_id': issuedByEmployeeId,
        },
      );
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is Map) return Map<String, dynamic>.from(data);
      }
      return null;
    } catch (e) {
      debugPrint('Error emitting booking invoice: $e');
      return null;
    }
  }

  Future<bool> deleteBookingResourceUsage({
    required String bookingId,
    required int usageId,
  }) async {
    final numericId = _parseNumericBookingId(bookingId);
    if (numericId == null) return false;

    try {
      final response = await _apiService.delete(
        '/bookings/$numericId/resource-usages/$usageId',
      );
      return response != null && response['success'] == true;
    } catch (e) {
      debugPrint('Error deleting booking resource usage: $e');
      return false;
    }
  }

  Future<bool> createManualBooking({
    required int clientId,
    required int serviceId,
    required DateTime date,
    required String idempotencyKey,
  }) async {
    try {
      final activeBusiness = _ref.read(activeBusinessProvider);
      if (activeBusiness == null) return false;
      final businessId = activeBusiness.id;

      int addressId = 0;
      try {
        final businessRes = await _apiService.get('/business/full/$businessId');
        if (businessRes != null && businessRes['success'] == true) {
          final businessData = businessRes['data'];
          addressId = businessData['address_id'] ?? 0;
        }
      } catch (_) {
        debugPrint('Could not fetch business address, trying default 0');
      }

      if (addressId == 0) {
        debugPrint('Warning: Using address_id=0 for manual booking');
      }

      await _apiService.post(
        '/bookings/create',
        body: {
          'client_id': clientId,
          'business_id': businessId,
          'address_id': addressId,
          'service_id': serviceId,
          'start_time_utc': date.toIso8601String(),
        },
        extraHeaders: {'Idempotency-Key': idempotencyKey},
      );

      return true;
    } catch (e) {
      debugPrint('Error creating manual booking: $e');
      return false;
    }
  }

  Future<bool> createClientBooking({
    required int businessId,
    required int serviceId,
    required DateTime date,
    required String idempotencyKey,
    int? assignedStaffId,
    int? durationMinutes,
    int? addressId,
  }) async {
    // If the user has a business account active they are booking on behalf of
    // that business — include obo_business_id so the server records the buyer.
    final isBusinessActive = _ref.read(isBusinessAccountActiveProvider);
    final activeBusiness = isBusinessActive
        ? _ref.read(activeBusinessProvider)
        : null;

    try {
      final profile = _ref.read(profileProvider).value;
      if (profile == null) return false;
      final clientId = profile.id;

      final Map<String, dynamic> body = {
        'business_id': businessId,
        'start_time_utc': date.toUtc().toIso8601String(),
        'duration_minutes': durationMinutes ?? 60,
        'client_id': clientId,
        if (serviceId > 0) 'service_id': serviceId,
        if (addressId != null && addressId > 0) 'address_id': addressId,
        if (assignedStaffId != null) 'assigned_staff_id': assignedStaffId,
        if (activeBusiness != null) 'obo_business_id': activeBusiness.id,
      };

      final response = await _apiService.post(
        '/bookings/create',
        body: body,
        extraHeaders: {'Idempotency-Key': idempotencyKey},
      );

      if (response != null && response['success'] == true) {
        debugPrint('✅ CreateClientBooking: Success - Booking created');
        return true;
      }

      debugPrint(
        '⚠️ CreateClientBooking: Failed - ${response?['error'] ?? 'Unknown error'}',
      );
      return false;
    } catch (e) {
      debugPrint('Error creating client booking via API: $e');
      return false;
    }
  }

  /// Update an existing booking
  /// Supports updating: start_time_utc, service_id, assigned_staff_id (staff), status
  Future<bool> updateBooking({
    required String bookingId,
    DateTime? newDate,
    int? newServiceId,
    int? newStaffId,
    String? newStatus,
  }) async {
    final numericId = int.tryParse(bookingId.replaceAll(RegExp(r'[^0-9]'), ''));
    if (numericId == null) return false;

    try {
      final Map<String, dynamic> updateData = {};

      if (newDate != null) {
        updateData['start_time_utc'] = newDate.toUtc().toIso8601String();
      }

      if (newServiceId != null) {
        updateData['service_id'] = newServiceId;
      }

      if (newStaffId != null) {
        updateData['assigned_staff_id'] = newStaffId;
      }

      if (newStatus != null) {
        updateData['status'] = newStatus;
      }

      if (updateData.isEmpty) {
        debugPrint('⚠️ UpdateBooking: No fields to update');
        return false;
      }

      debugPrint('📤 UpdateBooking [$numericId]: Sending payload: $updateData');

      final response = await _apiService.put(
        '/bookings/$numericId',
        body: updateData,
      );

      if (response != null && response['success'] == true) {
        debugPrint('✅ UpdateBooking [$numericId]: Success');
        return true;
      }

      debugPrint(
        '⚠️ UpdateBooking [$numericId]: Failed - ${response?['error'] ?? 'Unknown error'}',
      );
      return false;
    } catch (e) {
      debugPrint('❌ Error updating booking [$numericId]: $e');
      return false;
    }
  }

  Future<bool> deleteBooking(String id) async {
    final numericId = int.tryParse(id.replaceAll(RegExp(r'[^0-9]'), ''));
    if (numericId == null) return false;

    try {
      final response = await _apiService.delete('/bookings/$numericId');
      return response != null && response['success'] == true;
    } catch (e) {
      debugPrint('Error deleting booking: $e');
      return false;
    }
  }

  Future<List<dynamic>> getOpenSlots({
    required int businessId,
    required DateTime date,
  }) async {
    try {
      final dateStr = DateFormat('yyyy-MM-dd').format(date);
      final response = await _apiService.get(
        '/bookings/open-slots?business_id=$businessId&date=$dateStr',
      );
      if (response != null && response['success'] == true) {
        return response['data'] ?? [];
      }
    } catch (e) {
      debugPrint('Error getting open slots: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> checkAvailability({
    required int businessId,
    required DateTime date,
  }) async {
    try {
      final dateStr = DateFormat('yyyy-MM-dd').format(date);
      final response = await _apiService.get(
        '/bookings/availability?business_id=$businessId&date=$dateStr',
      );
      if (response != null && response['success'] == true) {
        return response['data'];
      }
    } catch (e) {
      debugPrint('Error checking availability: $e');
    }
    return null;
  }

  Future<List<dynamic>> getResourceAvailableSlots({
    required int resourceId,
    required DateTime date,
    required int serviceId,
  }) async {
    try {
      final dateStr = DateFormat('yyyy-MM-dd').format(date);
      // Backend expects 'day' parameter
      final response = await _apiService.get(
        '/bookings/resources/$resourceId/available-slots?day=$dateStr&service_id=$serviceId',
      );
      if (response != null && response['success'] == true) {
        return response['data'] ?? [];
      }
    } catch (e) {
      debugPrint('Error getting resource available slots: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>> getServiceAvailableSlots({
    required int businessId,
    required int serviceId,
    required DateTime start,
    required DateTime end,
  }) async {
    try {
      final startStr = DateFormat('yyyy-MM-dd').format(start);
      final endStr = DateFormat('yyyy-MM-dd').format(end);
      final response = await _apiService.get(
        '/bookings/service/$serviceId/available-slots?business_id=$businessId&start_day=$startStr&end_day=$endStr',
      );
      if (response != null && response['success'] == true) {
        return response['data'] ?? {};
      }
    } catch (e) {
      debugPrint('Error getting service available slots: $e');
    }
    return {};
  }

  Future<bool> sendReminder(String id) async {
    final numericId = int.tryParse(id.replaceAll(RegExp(r'[^0-9]'), ''));
    if (numericId == null) return false;

    try {
      final response = await _apiService.post(
        '/bookings/$numericId/send-reminder',
      );
      return response != null && response['success'] == true;
    } catch (e) {
      debugPrint('Error sending reminder: $e');
      return false;
    }
  }

  Future<bool> rebook(
    String id, {
    required DateTime date,
    required String startTime,
    required String endTime,
  }) async {
    final numericId = int.tryParse(id.replaceAll(RegExp(r'[^0-9]'), ''));
    if (numericId == null) return false;

    try {
      final dateStr = DateFormat('yyyy-MM-dd').format(date);
      final response = await _apiService.post(
        '/bookings/$numericId/rebook',
        body: {
          'booking_date': dateStr,
          'start_time': startTime,
          'end_time': endTime,
        },
      );
      return response != null && response['success'] == true;
    } catch (e) {
      debugPrint('Error rebooking: $e');
      return false;
    }
  }

  BookingModel _mapBackendBookingToModel(
    Map<String, dynamic> json, {
    required bool isBusiness,
  }) {
    // Map fields from Backend Response (FullBookingDataBusiness / FullBookingDataClient)

    // ID
    final idStr = json['id'].toString();

    // Status
    final statusStr = (json['status'] ?? 'pending').toString().toLowerCase();
    BookingStatus status = BookingStatus.pending;
    if (statusStr == 'accepted' ||
        statusStr == 'confirmed' ||
        statusStr == 'scheduled') {
      status = BookingStatus.confirmed;
    } else if (statusStr == 'in_progress') {
      status = BookingStatus.inProgress;
    } else if (statusStr == 'completed') {
      status = BookingStatus.completed;
    } else if (statusStr == 'paid') {
      status = BookingStatus.paid;
    } else if (statusStr == 'cancelled' || statusStr == 'declined') {
      status = BookingStatus.cancelled;
    } else if (statusStr == 'no_show') {
      status = BookingStatus.noShow;
    }

    // Date
    DateTime date = DateTime.now();
    String? startStr = json['start_time_utc'];
    if (startStr != null) {
      // Ensure it's treated as UTC if it doesn't have a timezone indicator
      if (!startStr.contains('Z') && !startStr.contains('+')) {
        startStr = '${startStr.replaceFirst(' ', 'T')}Z';
      }
      date = DateTime.tryParse(startStr)?.toLocal() ?? DateTime.now();
    } else {
      date =
          DateTime.tryParse(json['created_at'] ?? '')?.toLocal() ??
          DateTime.now();
    }

    // Participants & Metadata
    String clientName = 'Cliente';
    String clientImg = '';
    String businessName = 'Negocio';
    String businessImg = '';

    String serviceName = 'Servicio';
    String serviceImg = 'https://via.placeholder.com/150';
    double price = 0.0;

    int? clientOwnerId;
    int? businessIdInt;
    int? businessOwnerId;

    if (isBusiness) {
      // Mapping FullBookingDataBusiness
      // Has: client (ClientData), requests (RequestData), quote (QuoteData)

      final clientJson = (json['client'] is Map)
          ? Map<String, dynamic>.from(json['client'] as Map)
          : <String, dynamic>{};
      // Some endpoints nest the user record inside `client.profile` / `client.user`.
      Map<String, dynamic>? nestedProfile;
      if (clientJson['profile'] is Map) {
        nestedProfile = Map<String, dynamic>.from(clientJson['profile'] as Map);
      } else if (clientJson['user'] is Map) {
        nestedProfile = Map<String, dynamic>.from(clientJson['user'] as Map);
      }
      String pick(String key) {
        final v = clientJson[key] ?? nestedProfile?[key];
        return v?.toString() ?? '';
      }

      final composed = '${pick('first_name')} ${pick('last_name')}'.trim();
      clientName = composed.isNotEmpty
          ? composed
          : (pick('full_name').isNotEmpty
              ? pick('full_name')
              : (pick('name').isNotEmpty
                  ? pick('name')
                  : (pick('username').isNotEmpty
                      ? pick('username')
                      : (pick('email').isNotEmpty ? pick('email') : 'Cliente'))));

      clientImg = _resolveImage(
        clientJson['profile_url'] ??
            clientJson['photo_id'] ??
            nestedProfile?['profile_url'] ??
            nestedProfile?['photo_id'] ??
            nestedProfile?['avatar_url'],
        bucket: 'client',
        id: (json['client_id'] ?? 0).toString(),
      );
      clientOwnerId = (clientJson['id'] ?? json['client_id']) as int?;

      // final businessJson = json['assigned_business'] ?? {};
      businessName = 'Tu Negocio';

      // Assigned resource (employee/room/etc) for business view
      final resJson = json['resources'];
      if (resJson is Map) {
        final assignedName = resJson['name']?.toString();
        if (assignedName != null && assignedName.trim().isNotEmpty) {
          businessName = assignedName.trim();
        }
        final rawImg = resJson['profile_image']?.toString();
        businessImg = _resolveImage(
          rawImg,
          bucket: 'business',
          id: (json['business_id'] ?? 0).toString(),
        );
      }

      final quoteJson = json['quote'] ?? {};
      price = ((quoteJson['amountCents'] ?? 0) / 100).toDouble();

      // Service name/image from requests data (Supabase fallback path)
      final reqJson = json['requests'];
      Map<String, dynamic>? svcJson;
      if (reqJson is List &&
          reqJson.isNotEmpty &&
          reqJson[0]['services'] is Map) {
        svcJson = Map<String, dynamic>.from(reqJson[0]['services'] as Map);
      } else if (reqJson is Map && reqJson['services'] is Map) {
        svcJson = Map<String, dynamic>.from(reqJson['services'] as Map);
      } else if (json['service'] is Map) {
        svcJson = Map<String, dynamic>.from(json['service'] as Map);
      }
      if (svcJson != null) {
        serviceName = svcJson['name']?.toString() ?? serviceName;
        final bId = (json['business_id'] ?? 0).toString();
        final sId = (svcJson['id'] ?? 0).toString();
        final pImg = svcJson['profile_image']?.toString();
        if (pImg != null && pImg.isNotEmpty && sId != '0' && bId != '0') {
          serviceImg =
              'https://bzndcfewyihbytjpitil.supabase.co/storage/v1/object/public/business/$bId/services/$sId/$pImg';
        } else {
          serviceImg = _resolveServiceImage(svcJson['images'], businessId: bId);
        }
      } else if (quoteJson['description'] != null) {
        final desc = quoteJson['description'].toString();
        if (desc.isNotEmpty) serviceName = desc;
      }

      businessIdInt = (json['business_id'] as num?)?.toInt();
      businessOwnerId =
          (json['business']?['client_id'] as num?)?.toInt() ??
          (json['assigned_business']?['client_id'] as num?)?.toInt();
    } else {
      // Mapping FullBookingDataClient (or business-as-buyer via side=buy).
      // business_id is always the PROVIDER (seller).
      // obo_business_id (if set) identifies the buyer when it's a business, not a person.

      final businessJson = json['business'] ?? {};
      businessName = businessJson['name'] ?? 'Negocio';
      businessImg = _resolveImage(
        businessJson['profile_image'] ?? businessJson['logo_url'],
        bucket: 'business',
        id: (json['business_id'] ?? 0).toString(),
      );

      // 'requests.services' from API / business fallback; 'service' alias from client Supabase fallback
      final requestJson = json['requests'] ?? {};
      final serviceJson = requestJson['services'] ?? json['service'] ?? {};
      serviceName = serviceJson['name'] ?? 'Servicio';

      // Service Image — prefer profile_image at business/{bId}/services/{sId}/{filename}
      final bId = (json['business_id'] ?? 0).toString();
      final sId = (serviceJson['id'] ?? 0).toString();
      final profileImg = serviceJson['profile_image']?.toString();
      if (profileImg != null &&
          profileImg.isNotEmpty &&
          sId != '0' &&
          bId != '0') {
        serviceImg =
            'https://bzndcfewyihbytjpitil.supabase.co/storage/v1/object/public/business/$bId/services/$sId/$profileImg';
      } else {
        serviceImg = _resolveServiceImage(
          serviceJson['images'],
          businessId: bId,
        );
      }

      // Determine client label:
      // - obo_business_id set → a business is the buyer (show its id as label until name is fetched)
      // - null → regular client booking
      final oboId = (json['obo_business_id'] as num?)?.toInt();
      clientName = oboId != null ? 'Negocio #$oboId' : 'Yo';

      clientOwnerId = (json['client_id'] as num?)?.toInt();
      businessIdInt = (json['business_id'] as num?)?.toInt();
      businessOwnerId = (businessJson['client_id'] as num?)?.toInt();
    }

    // --- REFACTORED PRICE & QUOTE EXTRACTION ---
    // Strictly follow instructions: Use booking['quote']['amountCents']
    BookingQuote? quote;
    var quoteJsonRaw = json['quote'] ?? json['quotes'];
    if (quoteJsonRaw is List && quoteJsonRaw.isNotEmpty) {
      // Find the most relevant quote: favor accepted/contracted ones if they exist,
      // otherwise just take the last (most recent) one.
      Map<String, dynamic>? bestQuote;
      for (final q in quoteJsonRaw) {
        if (q is Map) {
          final s = q['status']?.toString().toLowerCase();
          if (s == 'accepted' || s == 'contracted') {
            bestQuote = Map<String, dynamic>.from(q);
            break;
          }
        }
      }
      quoteJsonRaw =
          bestQuote ?? Map<String, dynamic>.from(quoteJsonRaw.last as Map);
    }

    if (quoteJsonRaw is Map) {
      final cents = quoteJsonRaw['amountCents'] ?? quoteJsonRaw['amount_cents'];
      if (cents != null) {
        final int centsInt = (cents as num).toInt();
        price = centsInt.toDouble() / 100.0;
        quote = BookingQuote(
          amountCents: centsInt,
          description: quoteJsonRaw['description']?.toString(),
        );
      }
    }

    // 2. Fallback to service price if price is still 0.0 AND no quote was found
    if (price == 0.0 && quote == null) {
      // Find serviceJson (populated differently for business/client above)
      Map<String, dynamic>? serviceJson;

      // Unify service extraction
      final rootSvc = json['service'] ?? json['services'];
      final reqObj = json['requests'];
      Map<String, dynamic>? reqSvc;
      if (reqObj is Map) {
        reqSvc = reqObj['services'] ?? reqObj['service'];
      } else if (reqObj is List && reqObj.isNotEmpty) {
        reqSvc = reqObj[0]['services'] ?? reqObj[0]['service'];
      }

      final svcObj = rootSvc ?? reqSvc;
      if (svcObj is Map) serviceJson = Map<String, dynamic>.from(svcObj);

      if (serviceJson != null) {
        final sPriceCents =
            serviceJson['price_cents'] ??
            serviceJson['priceCents'] ??
            serviceJson['amount_cents'] ??
            serviceJson['amountCents'];
        final sPrice = serviceJson['price'];

        if (sPriceCents != null) {
          price = (sPriceCents as num).toDouble() / 100.0;
        } else if (sPrice != null) {
          price = (sPrice as num).toDouble();
        }

        // Also update name if it was generic
        if (serviceName == 'Servicio' ||
            serviceName == 'Negocio' ||
            serviceName.isEmpty) {
          final sName = serviceJson['name']?.toString();
          if (sName != null && sName.isNotEmpty) {
            serviceName = sName;
          }
        }
      }
    }

    // 3. Last resort fallback to root fields
    if (price == 0.0 && quote == null) {
      final rootCents =
          json['amount_cents'] ??
          json['amountCents'] ??
          json['price_cents'] ??
          json['priceCents'];
      if (rootCents != null) {
        price = (rootCents as num).toDouble() / 100.0;
      }
    }
    // -------------------------------------------

    // Location
    String location = '';
    if (json['address'] != null) {
      if (json['address'] is String) {
        location = json['address'];
      } else if (json['address'] is Map) {
        final addr = json['address'];
        final line1 = addr['line_1']?.toString() ?? '';
        if (line1.isNotEmpty) {
          location = formatDisplayAddress(
            line1: line1,
            line2: addr['line_2']?.toString(),
            city: addr['city']?.toString(),
          );
        } else {
          // Fallback to old format if line_1 is missing
          location = addr['address']?.toString() ?? '';
          if (addr['city'] != null) {
            location = '$location, ${addr['city']}';
          }
        }
      }
    } else if (json['location'] != null) {
      location = json['location'].toString();
    }

    final String timeStart = DateFormat('HH:mm').format(date);
    final int durationMin = (json['duration_minutes'] as num? ?? 0).toInt();
    final int? parsedServiceId = (json['service_id'] as num?)?.toInt();
    final int amountCents = quote?.amountCents ?? (price * 100).toInt();

    final model = BookingModel(
      id: idStr,
      title: json['description']?.toString() ?? serviceName,
      type: json['type']?.toString() ?? 'Cita',
      status: status,
      date: date,
      timeRange: "$timeStart • $durationMin min",
      durationMinutes: durationMin,
      price: price,
      quote: quote,
      client: BookingParticipant(
        id: (json['client_id'] ?? 0).toString(),
        name: clientName,
        role: 'Cliente',
        image: clientImg,
        phone: json['client']?['phone']?.toString(),
        ownerClientId: clientOwnerId,
        businessId: (json['obo_business_id'] as num?)?.toInt(),
      ),
      agent: BookingParticipant(
        id: (json['business_id'] ?? 0).toString(),
        name: businessName,
        role: 'Agente',
        image: businessImg,
        phone: json['business']?['phone']?.toString(),
        ownerClientId: businessOwnerId,
        businessId: businessIdInt,
      ),
      serviceName: serviceName,
      serviceImage: serviceImg,
      location: location,
      progress: (json['progress'] as num? ?? 0.0).toDouble(),
      qualityScore: (json['quality_score'] as num? ?? 0).toInt(),
      customFormAnswers: json['custom_form_answers'] as Map<String, dynamic>?,
      paymentStatus: json['payment_status']?.toString(),
      paymentIntentId: json['payment_intent_id']?.toString(),
      amountCents: amountCents,
      serviceId: parsedServiceId,
    );

    return model;
  }

  String _resolveImage(String? path, {required String bucket, String? id}) {
    if (path == null || path.isEmpty) return '';
    if (path.startsWith('http')) return path;
    // If path has no slash and ID is provided, assume structure bucket/id/path
    if (!path.contains('/') && id != null) {
      return 'https://bzndcfewyihbytjpitil.supabase.co/storage/v1/object/public/$bucket/$id/$path';
    }
    return 'https://bzndcfewyihbytjpitil.supabase.co/storage/v1/object/public/$bucket/$path';
  }

  // ── GPS Ping ───────────────────────────────────────────────────────────────

  Future<bool> sendGpsPing(
    String bookingId, {
    required double lat,
    required double lng,
    required String role, // 'client' | 'business'
    double? accuracyM,
  }) async {
    final numericId = int.tryParse(bookingId.replaceAll(RegExp(r'[^0-9]'), ''));
    if (numericId == null) return false;
    try {
      final body = {
        'role': role,
        'lat': lat,
        'lng': lng,
        if (accuracyM != null) 'accuracy_m': accuracyM,
      };
      final response = await _apiService.post(
        '/bookings/$numericId/gps-ping',
        body: body,
      );
      return response != null && response['success'] == true;
    } catch (e) {
      debugPrint('GPS ping error: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> getLatestGpsPing(
    String bookingId, {
    String? role,
  }) async {
    final numericId = int.tryParse(bookingId.replaceAll(RegExp(r'[^0-9]'), ''));
    if (numericId == null) return null;
    try {
      final response = await _apiService.get(
        '/bookings/$numericId/gps-pings/latest',
        queryParameters: {if (role != null && role.isNotEmpty) 'role': role},
      );
      if (response != null && response['success'] == true) {
        return response['data'] as Map<String, dynamic>?;
      }
      return null;
    } catch (e) {
      debugPrint('Get GPS ping error: $e');
      return null;
    }
  }

  // ── Team assignment ────────────────────────────────────────────────────────

  Future<bool> assignEmployee(
    String bookingId, {
    required int employeeId,
    String role = 'member',
    int? assignedByEmployeeId,
  }) async {
    final numericId = int.tryParse(bookingId.replaceAll(RegExp(r'[^0-9]'), ''));
    if (numericId == null) return false;

    bool ok = false;
    try {
      final body = {
        'employee_id': employeeId,
        'role': role,
        if (assignedByEmployeeId != null)
          'assigned_by_employee_id': assignedByEmployeeId,
      };
      final response = await _apiService.post(
        '/bookings/$numericId/team/assign',
        body: body,
      );
      ok = response != null && response['success'] == true;
    } catch (e) {
      debugPrint('Assign employee error: $e');
      ok = false;
    }

    // Auto-crear/asignar tarea para que la asignación aparezca en la
    // pestaña "Tareas" del empleado. Fire-and-forget: si falla, no rompe la
    // asignación principal del booking.
    try {
      await _ensureBookingTaskForEmployee(
        bookingId: numericId,
        employeeId: employeeId,
      );
    } catch (e) {
      debugPrint('⚠️ Auto-create booking task failed: $e');
    }

    return ok;
  }

  /// Crea una task en Supabase a partir del booking y la asigna al empleado.
  /// Idempotente: si ya existe una task vinculada al booking, sólo agrega la
  /// asignación si falta.
  Future<void> _ensureBookingTaskForEmployee({
    required int bookingId,
    required int employeeId,
  }) async {
    final db = Supabase.instance.client;

    // Cargar el booking con datos relevantes.
    BookingModel? booking;
    try {
      booking = await getBookingById(bookingId.toString());
    } catch (_) {}
    if (booking == null) {
      debugPrint('⚠️ ensureBookingTask: booking $bookingId not found');
      return;
    }

    final bizIdRaw = booking.agent.businessId ?? booking.agent.ownerClientId;
    if (bizIdRaw == null) {
      debugPrint('⚠️ ensureBookingTask: missing businessId on booking $bookingId');
      return;
    }
    final businessId = bizIdRaw;

    // Buscar tarea existente vinculada a este booking.
    int? taskId;
    try {
      final found = await db
          .from('tasks')
          .select('id')
          .eq('booking_id', bookingId)
          .maybeSingle();
      if (found != null) taskId = (found['id'] as num).toInt();
    } catch (_) {
      // Si la columna booking_id no existe, fallback: buscar por título.
      try {
        final found = await db
            .from('tasks')
            .select('id')
            .eq('business_id', businessId)
            .eq('title', 'Booking #$bookingId · ${booking.serviceName}')
            .maybeSingle();
        if (found != null) taskId = (found['id'] as num).toInt();
      } catch (_) {}
    }

    // Crear la tarea si no existe.
    if (taskId == null) {
      final descParts = <String>[
        'Cliente: ${booking.client.name}',
        if (booking.client.phone != null && booking.client.phone!.isNotEmpty)
          'Teléfono: ${booking.client.phone}',
        if (booking.location != null && booking.location!.isNotEmpty)
          'Ubicación: ${booking.location}',
        if (booking.timeRange.isNotEmpty) 'Horario: ${booking.timeRange}',
      ];

      final insertPayload = <String, dynamic>{
        'business_id': businessId,
        'title': '${booking.serviceName} · ${booking.client.name}',
        'description': descParts.join('\n'),
        'status': 'pending',
        'priority': 'medium',
        'due_date': booking.date.toIso8601String(),
      };
      // Intentar agregar booking_id si la columna existe; si no, retry sin él.
      try {
        final res = await db
            .from('tasks')
            .insert({...insertPayload, 'booking_id': bookingId})
            .select('id')
            .single();
        taskId = (res['id'] as num).toInt();
      } catch (e) {
        if (e.toString().toLowerCase().contains('booking_id')) {
          final res = await db
              .from('tasks')
              .insert(insertPayload)
              .select('id')
              .single();
          taskId = (res['id'] as num).toInt();
        } else {
          rethrow;
        }
      }
    }

    // Asignar empleado a la tarea (idempotente).
    try {
      await db.from('task_assignments').insert({
        'task_id': taskId,
        'employee_id': employeeId,
        'assigned_at': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      final msg = e.toString().toLowerCase();
      final isDuplicate = msg.contains('duplicate key') || msg.contains('23505');
      if (!isDuplicate) {
        debugPrint('⚠️ ensureBookingTask: could not assign task: $e');
      }
    }
  }

  Future<bool> removeEmployee(String bookingId, int employeeId) async {
    final numericId = int.tryParse(bookingId.replaceAll(RegExp(r'[^0-9]'), ''));
    if (numericId == null) return false;
    try {
      final response = await _apiService.delete(
        '/bookings/$numericId/team/$employeeId',
      );
      return response != null && response['success'] == true;
    } catch (e) {
      debugPrint('Remove employee error: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> getBookingTeam(String bookingId) async {
    final numericId = int.tryParse(bookingId.replaceAll(RegExp(r'[^0-9]'), ''));
    if (numericId == null) return [];
    try {
      final response = await _apiService.get('/bookings/$numericId/team');
      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is List) return data.cast<Map<String, dynamic>>();
      }
      return [];
    } catch (e) {
      debugPrint('Get booking team error: $e');
      return [];
    }
  }

  String _resolveServiceImage(dynamic rawImgs, {required String businessId}) {
    if (rawImgs == null) return 'https://via.placeholder.com/150';
    List imgs = [];
    try {
      if (rawImgs is String) {
        imgs = jsonDecode(rawImgs);
      } else if (rawImgs is List) {
        imgs = rawImgs;
      }
    } catch (_) {}

    if (imgs.isNotEmpty) {
      String img = imgs.first;
      if (img.startsWith('http')) return img;
      // Services are typically under business folder
      if (!img.contains('/') && businessId.isNotEmpty && businessId != '0') {
        return 'https://bzndcfewyihbytjpitil.supabase.co/storage/v1/object/public/business/$businessId/$img';
      }
      return 'https://bzndcfewyihbytjpitil.supabase.co/storage/v1/object/public/business/$img';
    }
    return 'https://via.placeholder.com/150';
  }

  Future<String?> createStripeCheckoutSession(String bookingId) async {
    final numericId = int.tryParse(bookingId.replaceAll(RegExp(r'[^0-9]'), ''));
    if (numericId == null) {
      debugPrint(
        '❌ createStripeCheckoutSession: could not parse bookingId=$bookingId',
      );
      return null;
    }

    try {
      final response = await _apiService.post(
        '/payments/checkout/booking?booking_id=$numericId',
        body: {'booking_id': numericId},
      );

      if (response == null) {
        debugPrint('❌ createStripeCheckoutSession: null response');
        return null;
      }

      // Skip queued offline responses
      if (response['queued'] == true) {
        debugPrint('⚠️ createStripeCheckoutSession: request queued offline');
        return null;
      }

      if (response['success'] == true) {
        final url = response['data']?['redirect_url']?.toString();
        if (url == null || url.isEmpty) {
          debugPrint(
            '❌ createStripeCheckoutSession: success=true but no redirect_url in response: $response',
          );
        }
        return url;
      }

      debugPrint(
        '❌ createStripeCheckoutSession: success=${response['success']}, message=${response['message']}',
      );
    } catch (e) {
      debugPrint('❌ createStripeCheckoutSession error: $e');
      rethrow;
    }
    return null;
  }
}
