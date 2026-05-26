import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../../search/models/service_search_item.dart';
import '../../../../features/booking/providers/booking_provider.dart';
import '../../../../features/settings/providers/profile_provider.dart';
import '../../../../features/sell/presentation/providers/business_provider.dart';
import '../../../../core/theme/locale_provider.dart';
import 'package:connek_frontend/routes/app_router.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/utils/display.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';
import 'package:connek_frontend/core/ui/animations/animations.dart';

class QuickBookingSheet extends ConsumerStatefulWidget {
  final ServiceSearchItem service;

  const QuickBookingSheet({super.key, required this.service});

  @override
  ConsumerState<QuickBookingSheet> createState() => _QuickBookingSheetState();
}

class _QuickBookingSheetState extends ConsumerState<QuickBookingSheet> {
  DateTime _selectedDate = DateTime.now();
  TimeOfDay? _selectedTime;

  /// Currently selected staff IDs. All IDs = "Any", single = specific staff.
  late List<int> _selectedStaffIds;
  bool _anyStaffSelected = true; // true = "Any" option selected
  bool _isLoading = false;
  // One key per sheet open — reused across retries so the backend dedups
  // double-taps or transient-error retries on the same logical attempt.
  final String _idempotencyKey = const Uuid().v4();
  final Map<String, dynamic> _formAnswers = {};
  // multiselect answers stored as Set<String> per question id
  final Map<String, Set<String>> _multiselectAnswers = {};
  final _formKey = GlobalKey<FormState>();
  String? _apiError;
  String? _resolvedAddress;

  @override
  void initState() {
    super.initState();
    _selectedStaffIds = List<int>.from(widget.service.assignedEmployeeIds);
    _resolveAddress();
  }

  Future<void> _resolveAddress() async {
    try {
      final api = ref.read(apiClientProvider);

      // Try by address_id first if available
      final addressId = widget.service.businessAddressId;
      if (addressId != null && addressId > 0) {
        final res = await api.get('/business/addresses/?address_id=$addressId');
        if (res != null && res['success'] == true && res['data'] is Map) {
          final addr = res['data'] as Map;
          if (mounted) {
            setState(() => _resolvedAddress = formatDisplayAddress(
              line1: (addr['line_1'] ?? '').toString(),
              line2: (addr['line_2'] ?? '').toString(),
              city: (addr['city'] ?? '').toString(),
            ));
          }
          return;
        }
      }

      // Fallback: fetch by business_id
      final res = await api.get('/business/addresses/?business_id=${widget.service.businessId}');
      if (res != null && res['success'] == true && res['data'] != null) {
        final raw = res['data'];
        final Map addr;
        if (raw is List && raw.isNotEmpty) {
          addr = raw.first as Map;
        } else if (raw is Map) {
          addr = raw;
        } else {
          return;
        }
        if (mounted) {
          setState(() => _resolvedAddress = formatDisplayAddress(
            line1: (addr['line_1'] ?? '').toString(),
            line2: (addr['line_2'] ?? '').toString(),
            city: (addr['city'] ?? '').toString(),
          ));
        }
      }
    } catch (e) {
      debugPrint('QuickBookingSheet: address resolve error: $e');
    }
  }

  @override
  void dispose() {
    super.dispose();
  }

  /// Generate bookable time slots from open-slots API response.
  /// Each slot in the response is a free block (start-end). We break it into
  /// service-duration-sized chips, stopping at end - duration.
  List<TimeOfDay> _generateTimeSlotsFromApi(
    List<Map<String, dynamic>> openSlots,
  ) {
    final duration = widget.service.serviceDuration ?? 60;
    final now = DateTime.now();
    final isToday =
        _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;

    final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);
    final result = <TimeOfDay>{};

    for (final entry in openSlots) {
      if (entry['date'] != dateStr) continue;
      final slots = entry['slots'] as List<dynamic>? ?? [];
      for (final slot in slots) {
        final startParts = (slot['start'] as String).split(':');
        final endParts = (slot['end'] as String).split(':');
        final startMin =
            int.parse(startParts[0]) * 60 + int.parse(startParts[1]);
        final endMin = int.parse(endParts[0]) * 60 + int.parse(endParts[1]);
        // Last bookable slot = end - service duration
        final lastBookable = endMin - duration;

        for (int m = startMin; m <= lastBookable; m += 30) {
          final t = TimeOfDay(hour: m ~/ 60, minute: m % 60);
          if (isToday) {
            final slotDt = DateTime(
              _selectedDate.year,
              _selectedDate.month,
              _selectedDate.day,
              t.hour,
              t.minute,
            );
            if (slotDt.isAfter(now.add(const Duration(minutes: 10)))) {
              result.add(t);
            }
          } else {
            result.add(t);
          }
        }
      }
    }

    final sorted = result.toList()
      ..sort(
        (a, b) => (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute),
      );
    return sorted;
  }

  Future<void> _handleBooking() async {
    if (_selectedTime == null) return;
    final t = ref.read(translationProvider).value ?? {};

    if (widget.service.customForm != null &&
        widget.service.customForm!.isNotEmpty) {
      if (!_formKey.currentState!.validate()) {
        ShadToaster.of(context).show(
          ShadToast.destructive(
            title: Text(
              t['booking_required_fields_title'] ?? 'Required Fields',
            ),
            description: Text(
              t['booking_required_fields_body'] ??
                  'Please answer all required questions.',
            ),
          ),
        );
        return;
      }
      _formKey.currentState!.save();
    }

    final profile = ref.read(profileProvider).value;
    if (profile == null) {
      // No longer using toast for auth error, UI will show it
      return;
    }

    setState(() {
      _isLoading = true;
      _apiError = null;
    });

    final bookingDate = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      _selectedTime!.hour,
      _selectedTime!.minute,
    );

    try {
      // If a specific staff is selected, pass that ID.
      // If "Anyone" is selected, pick a random staff from the available list.
      final int? staffId;
      if (!_anyStaffSelected && _selectedStaffIds.length == 1) {
        staffId = _selectedStaffIds.first;
      } else if (_selectedStaffIds.isNotEmpty) {
        staffId = _selectedStaffIds[Random().nextInt(_selectedStaffIds.length)];
      } else {
        staffId = null;
      }

      final success = await ref
          .read(bookingUpdateProvider)
          .createClientBooking(
            businessId: widget.service.businessId,
            serviceId: widget.service.serviceId,
            date: bookingDate,
            assignedStaffId: staffId,
            durationMinutes: widget.service.serviceDuration,
            addressId: widget.service.businessAddressId,
            idempotencyKey: _idempotencyKey,
          );

      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        if (success) {
          Navigator.pop(context);
          _showSuccessDialog(t);
        } else {
          // Capturing error from service if possible, or using fallback
          setState(() {
            _apiError =
                t['booking_error_booking'] ??
                'Failed to create the booking. Please try again.';
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _apiError = e.toString();
        });
      }
    }
  }

  void _showSuccessDialog(Map<String, dynamic> t) {
    final locale = ref.read(localeProvider);
    final formattedDate = DateFormat('EEEE d, HH:mm', locale).format(
      DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _selectedTime!.hour,
        _selectedTime!.minute,
      ),
    );
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
        actionsPadding: const EdgeInsets.all(16),
        title: const Icon(
          HugeIcons.strokeRoundedCheckmarkCircle01,
          color: CkColors.success500,
          size: 64,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              t['booking_success_title'] ?? 'Booking Successful!',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontWeight: FontWeight.bold,
                fontSize: 22,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              (t['booking_success_body'] ??
                      'Your appointment for {service} has been booked.')
                  .replaceAll('{service}', widget.service.serviceName),
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral600, fontSize: 14),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: CkColors.success500.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                formattedDate,
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: CkColors.success600,
                ),
              ),
            ),
            const SizedBox(height: 4),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                backgroundColor: CkColors.success500,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: Text(
                t['booking_dismiss'] ?? 'Got it',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontWeight: FontWeight.bold,
                  color: CkColors.neutral0,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static const _kIndigo = CkColors.primary500;
  static const _kViolet = CkColors.secondary500;

  String _fmtTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final t = ref.watch(translationProvider).value ?? {};
    final locale = ref.watch(localeProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final profile = ref.watch(profileProvider).value;
    final bottomPad = MediaQuery.of(context).padding.bottom;

    // Fetch open slots from API
    final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);
    final openSlotsAsync = ref.watch(
      openSlotsProvider((
        businessId: widget.service.businessId,
        startDate: dateStr,
        staffIds: _selectedStaffIds,
        serviceId: widget.service.serviceId,
      )),
    );

    final bg = Theme.of(context).scaffoldBackgroundColor;
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.secondary50;
    final borderClr = isDark
        ? CkColors.neutral0.withValues(alpha: 0.08)
        : CkColors.neutral1000.withValues(alpha: 0.07);
    final mutedText = isDark
        ? CkColors.neutral0.withValues(alpha: 0.42)
        : CkColors.neutral1000.withValues(alpha: 0.4);

    return Container(
      height: MediaQuery.of(context).size.height * 0.92,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: CkPageEntry(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Drag handle ───────────────────────────────────────────────
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 4),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.18)
                    : CkColors.neutral1000.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // ── Header ────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 16, 0),
            child: Row(
              children: [
                // Service thumbnail
                Container(
                  width: 50,
                  height: 50,
                  margin: const EdgeInsets.only(right: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    gradient: const LinearGradient(
                      colors: [_kIndigo, _kViolet],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child:
                        widget.service.serviceProfileImage != null ||
                            widget.service.serviceImage != null
                        ? CachedNetworkImage(
                            imageUrl:
                                widget.service.serviceProfileImage ??
                                widget.service.serviceImage!,
                            fit: BoxFit.cover,
                            errorWidget: (_, e, s) => const Icon(
                              HugeIcons.strokeRoundedPenTool01,
                              color: CkColors.neutral0,
                              size: 22,
                            ),
                          )
                        : const Icon(
                            HugeIcons.strokeRoundedPenTool01,
                            color: CkColors.neutral0,
                            size: 22,
                          ),
                  ),
                ),

                // Title area
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t['booking_title'] ?? 'Book Appointment',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: mutedText,
                          letterSpacing: 0.5,
                        ),
                      ),
                      Text(
                        widget.service.serviceName,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                          color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                          height: 1.2,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              '${t['booking_with'] ?? 'with'} ${widget.service.businessName}',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 12,
                                color: mutedText,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (widget.service.servicePrice > 0) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: _kIndigo.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                '\$${widget.service.servicePrice.toStringAsFixed(2)}',
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: _kIndigo,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),

                // Close
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: isDark
                          ? CkColors.neutral0.withValues(alpha: 0.08)
                          : CkColors.neutral1000.withValues(alpha: 0.05),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      HugeIcons.strokeRoundedCancel01,
                      size: 18,
                      color: isDark
                          ? CkColors.neutral0.withValues(alpha: 0.65)
                          : CkColors.neutral1000.withValues(alpha: 0.55),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),
          Divider(height: 1, thickness: 0.5, color: borderClr),

          // ── Scrollable body ───────────────────────────────────────────
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (profile == null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 20),
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: CkColors.warning500.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: CkColors.warning500.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  HugeIcons.strokeRoundedLock,
                                  color: CkColors.warning500,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    t['booking_error_login_body'] ??
                                        'Debes iniciar sesión para reservar.',
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14,
                                      color: isDark
                                          ? CkColors.warning100
                                          : CkColors.warning900,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: ShadButton(
                                onPressed: () {
                                  Navigator.pop(context);
                                  // Assuming /login is the route
                                  ref.read(routerProvider).go('/login');
                                },
                                child: Text(
                                  t['login_title'] ?? 'Iniciar Sesión',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  if (_apiError != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 20),
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.destructive.withValues(
                            alpha: 0.1,
                          ),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: theme.colorScheme.destructive.withValues(
                              alpha: 0.5,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              HugeIcons.strokeRoundedAlert01,
                              color: theme.colorScheme.destructive,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                _apiError!,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontWeight: FontWeight.w500,
                                  fontSize: 14,
                                  color: theme.colorScheme.destructive,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                HugeIcons.strokeRoundedCancel01,
                                size: 18,
                              ),
                              onPressed: () => setState(() => _apiError = null),
                              color: theme.colorScheme.destructive,
                            ),
                          ],
                        ),
                      ),
                    ),

                  // ── Location (non-selectable) ──
                  _SectionLabel(
                    icon: HugeIcons.strokeRoundedLocation01,
                    label: t['booking_location'] ?? 'Location',
                  ),
                  const SizedBox(height: 8),
                  Builder(builder: (_) {
                    final hasAddress = _resolvedAddress != null &&
                        _resolvedAddress!.isNotEmpty;
                    final isOnline = !hasAddress;

                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isDark
                            ? CkColors.neutral0.withValues(alpha: 0.05)
                            : CkColors.secondary50,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: borderClr),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isOnline
                                ? HugeIcons.strokeRoundedGlobe02
                                : HugeIcons.strokeRoundedLocation04,
                            size: 18,
                            color: _kIndigo,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              isOnline
                                  ? (t['booking_online'] ?? 'Online')
                                  : _resolvedAddress!,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: isDark ? CkColors.white70 : CkColors.black87,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 24),

                  // ── Professional (shown if staff_ids present or allowStaffAssignment) ──
                  if (widget.service.allowStaffAssignment ||
                      widget.service.assignedEmployeeIds.isNotEmpty) ...[
                    _SectionLabel(
                      icon: HugeIcons.strokeRoundedUser,
                      label:
                          t['booking_select_professional'] ??
                          'Select Professional',
                    ),
                    const SizedBox(height: 10),
                    _EmployeeSelection(
                      businessId: widget.service.businessId,
                      assignedEmployeeIds: widget.service.assignedEmployeeIds,
                      selectedId: _anyStaffSelected
                          ? null
                          : (_selectedStaffIds.isNotEmpty
                                ? _selectedStaffIds.first
                                : null),
                      staffSelected: true,
                      t: t,
                      onSelect: (id) => setState(() {
                        if (id == null) {
                          // "Any" selected
                          _anyStaffSelected = true;
                          _selectedStaffIds = List<int>.from(
                            widget.service.assignedEmployeeIds,
                          );
                        } else {
                          _anyStaffSelected = false;
                          _selectedStaffIds = [id];
                        }
                        _selectedTime = null;
                      }),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // ── Calendar ──
                  _SectionLabel(
                    icon: HugeIcons.strokeRoundedCalendar01,
                    label: t['booking_select_date'] ?? 'Select Date',
                  ),
                  const SizedBox(height: 10),
                  _buildCalendar(isDark, cardBg, borderClr),
                  const SizedBox(height: 24),

                  // ── Time slots ──
                  _SectionLabel(
                    icon: HugeIcons.strokeRoundedTime01,
                    label: t['booking_available_slots'] ?? 'Available Slots',
                  ),
                  const SizedBox(height: 4),
                  Text(
                    DateFormat('EEEE d, MMMM', locale).format(_selectedDate),
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: mutedText),
                  ),
                  const SizedBox(height: 12),
                  openSlotsAsync.when(
                    data: (openSlots) {
                      final timeSlots = _generateTimeSlotsFromApi(openSlots);
                      return _buildTimeSlots(timeSlots, theme, isDark, t);
                    },
                    loading: () => const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (e, _) => Text(
                      t['booking_error_slots'] ??
                          'Error loading available slots',
                      style: TextStyle(color: theme.colorScheme.destructive),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // ── Custom form ──
                  if (widget.service.customForm != null &&
                      widget.service.customForm!.isNotEmpty) ...[
                    _SectionLabel(
                      icon: HugeIcons.strokeRoundedTask01,
                      label: t['booking_service_details'] ?? 'Service Details',
                    ),
                    const SizedBox(height: 12),
                    _buildCustomForm(theme, t),
                    const SizedBox(height: 24),
                  ],
                ],
              ),
            ),
          ),

          // ── Sticky confirm footer ─────────────────────────────────────
          _buildConfirmButton(theme, t, isDark, bottomPad),
        ],
      ),
      ),
    );
  }

  Widget _buildCalendar(bool isDark, Color cardBg, Color borderClr) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderClr),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
            primary: _kIndigo,
            onPrimary: CkColors.neutral0,
            surface: cardBg,
            onSurface: isDark ? CkColors.neutral0 : CkColors.neutral1000,
          ),
        ),
        child: CalendarDatePicker(
          initialDate: _selectedDate.isBefore(DateTime.now())
              ? DateTime.now()
              : _selectedDate,
          firstDate: DateTime.now(),
          lastDate: DateTime.now().add(const Duration(days: 365)),
          onDateChanged: (date) {
            setState(() {
              _selectedDate = date;
              _selectedTime = null;
            });
          },
        ),
      ),
    );
  }

  Widget _buildTimeSlots(
    List<TimeOfDay> slots,
    ShadThemeData theme,
    bool isDark,
    Map<String, dynamic> t,
  ) {
    if (slots.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.colorScheme.muted.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: theme.colorScheme.border.withValues(alpha: 0.3),
          ),
        ),
        child: Row(
          children: [
            Icon(
              HugeIcons.strokeRoundedInformationCircle,
              size: 16,
              color: theme.colorScheme.mutedForeground,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                t['booking_no_slots'] ?? 'No available slots for this date',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 13,
                  color: theme.colorScheme.mutedForeground,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: slots.map((time) {
        final isSelected = _selectedTime == time;
        return GestureDetector(
          onTap: () => setState(() => _selectedTime = time),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 82,
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              gradient: isSelected
                  ? const LinearGradient(
                      colors: [CkColors.primary500, CkColors.primary700],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    )
                  : null,
              color: isSelected ? null : theme.colorScheme.card,
              border: Border.all(
                color: isSelected
                    ? Colors.transparent
                    : theme.colorScheme.border,
              ),
              borderRadius: BorderRadius.circular(14),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: CkColors.primary500.withValues(alpha: 0.35),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : [],
            ),
            child: Center(
              child: Text(
                '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: isSelected
                      ? CkColors.neutral0
                      : theme.colorScheme.foreground,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  fontSize: 13,
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildCustomForm(ShadThemeData theme, Map<String, dynamic> t) {
    final cardBg = theme.colorScheme.card;
    final borderClr = theme.colorScheme.border;

    return Form(
      key: _formKey,
      child: Column(
        children: widget.service.customForm!.map((q) {
          final id = q['id'].toString();
          final type = (q['type'] ?? 'text') as String;
          final label = (q['label'] ?? '') as String;
          final isRequired = q['required'] == true;
          final options =
              (q['options'] as List<dynamic>?)
                  ?.map((e) => e.toString())
                  .toList() ??
              [];

          final decoration = InputDecoration(
            hintText: t['booking_write_answer'] ?? 'Escribe tu respuesta',
            filled: true,
            fillColor: cardBg,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: borderClr),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: borderClr),
            ),
          );

          Widget input;

          switch (type) {
            // ── Boolean (Yes/No) ──────────────────────────────────────────
            case 'boolean':
              input = Row(
                children: [
                  Expanded(
                    child: _BoolChip(
                      label: t['booking_yes'] ?? 'Sí',
                      selected: _formAnswers[id] == true,
                      color: CkColors.success500,
                      icon: HugeIcons.strokeRoundedCheckmarkCircle01,
                      onTap: () => setState(() => _formAnswers[id] = true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _BoolChip(
                      label: t['booking_no'] ?? 'No',
                      selected: _formAnswers[id] == false,
                      color: CkColors.error500,
                      icon: HugeIcons.strokeRoundedCancel01,
                      onTap: () => setState(() => _formAnswers[id] = false),
                    ),
                  ),
                ],
              );
              break;

            // ── Single choice ─────────────────────────────────────────────
            case 'options':
              input = Wrap(
                spacing: 8,
                runSpacing: 8,
                children: options.map((opt) {
                  final selected = _formAnswers[id] == opt;
                  return GestureDetector(
                    onTap: () => setState(() => _formAnswers[id] = opt),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: selected ? CkColors.primary500 : cardBg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: selected ? CkColors.primary500 : borderClr,
                          width: selected ? 1.5 : 1,
                        ),
                      ),
                      child: Text(
                        opt,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 13,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: selected
                              ? CkColors.neutral0
                              : theme.colorScheme.foreground,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              );
              break;

            // ── Multi select ──────────────────────────────────────────────
            case 'multiselect':
              _multiselectAnswers[id] ??= {};
              input = Wrap(
                spacing: 8,
                runSpacing: 8,
                children: options.map((opt) {
                  final selected = _multiselectAnswers[id]!.contains(opt);
                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        if (selected) {
                          _multiselectAnswers[id]!.remove(opt);
                        } else {
                          _multiselectAnswers[id]!.add(opt);
                        }
                        _formAnswers[id] = _multiselectAnswers[id]!.toList();
                      });
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? CkColors.secondary500.withValues(alpha: 0.12)
                            : cardBg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: selected ? CkColors.secondary500 : borderClr,
                          width: selected ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (selected) ...[
                            const Icon(
                              HugeIcons.strokeRoundedCheckmarkCircle01,
                              size: 14,
                              color: CkColors.secondary500,
                            ),
                            const SizedBox(width: 4),
                          ],
                          Text(
                            opt,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 13,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: selected
                                  ? CkColors.secondary500
                                  : theme.colorScheme.foreground,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              );
              break;

            // ── Rating (1–5 stars) ────────────────────────────────────────
            case 'rating':
              final currentRating = (_formAnswers[id] as int?) ?? 0;
              input = Row(
                children: List.generate(5, (i) {
                  final star = i + 1;
                  return GestureDetector(
                    onTap: () => setState(() => _formAnswers[id] = star),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Icon(
                        star <= currentRating
                            ? HugeIcons.strokeRoundedStar
                            : HugeIcons.strokeRoundedStarOff,
                        size: 36,
                        color: star <= currentRating
                            ? CkColors.warning500
                            : borderClr,
                      ),
                    ),
                  );
                }),
              );
              break;

            // ── Number ────────────────────────────────────────────────────
            case 'number':
              input = TextFormField(
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: decoration.copyWith(
                  hintText: 'Ej: 42',
                  prefixIcon: const Icon(
                    HugeIcons.strokeRoundedTag01,
                    size: 18,
                  ),
                ),
                style: TextStyle(fontFamily: 'GoogleSansFlex', color: theme.colorScheme.foreground),
                onSaved: (val) => _formAnswers[id] = val,
                validator: isRequired
                    ? (val) => val == null || val.isEmpty
                          ? (t['booking_required'] ?? 'Requerido')
                          : null
                    : null,
              );
              break;

            // ── Phone ─────────────────────────────────────────────────────
            case 'phone':
              input = TextFormField(
                keyboardType: TextInputType.phone,
                decoration: decoration.copyWith(
                  hintText: 'Ej: +1 555 000 0000',
                  prefixIcon: const Icon(HugeIcons.strokeRoundedCall, size: 18),
                ),
                style: TextStyle(fontFamily: 'GoogleSansFlex', color: theme.colorScheme.foreground),
                onSaved: (val) => _formAnswers[id] = val,
                validator: isRequired
                    ? (val) => val == null || val.isEmpty
                          ? (t['booking_required'] ?? 'Requerido')
                          : null
                    : null,
              );
              break;

            // ── Date picker ───────────────────────────────────────────────
            case 'date':
              final picked = _formAnswers[id] as DateTime?;
              input = GestureDetector(
                onTap: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: DateTime.now(),
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (d != null) setState(() => _formAnswers[id] = d);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderClr),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        HugeIcons.strokeRoundedCalendar01,
                        size: 18,
                        color: CkColors.info500,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        picked != null
                            ? '${picked.day}/${picked.month}/${picked.year}'
                            : 'Seleccionar fecha',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: picked != null
                              ? theme.colorScheme.foreground
                              : theme.colorScheme.mutedForeground,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              );
              break;

            // ── Paragraph ─────────────────────────────────────────────────
            case 'paragraph':
              input = TextFormField(
                maxLines: 4,
                decoration: decoration.copyWith(
                  hintText:
                      t['booking_write_answer'] ?? 'Escribe tu respuesta...',
                  alignLabelWithHint: true,
                ),
                style: TextStyle(fontFamily: 'GoogleSansFlex', color: theme.colorScheme.foreground),
                onSaved: (val) => _formAnswers[id] = val,
                validator: isRequired
                    ? (val) => val == null || val.isEmpty
                          ? (t['booking_required'] ?? 'Requerido')
                          : null
                    : null,
              );
              break;

            // ── Image upload placeholder ───────────────────────────────────
            case 'image':
              final hasImg = _formAnswers[id] != null;
              input = GestureDetector(
                onTap: () {
                  // Image picker would go here — for now mark as acknowledged
                  setState(() => _formAnswers[id] = 'pending_upload');
                },
                child: Container(
                  height: 80,
                  decoration: BoxDecoration(
                    color: CkColors.primary500.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: hasImg ? CkColors.primary500 : borderClr,
                      style: BorderStyle.solid,
                    ),
                  ),
                  child: Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          hasImg
                              ? HugeIcons.strokeRoundedCheckmarkCircle01
                              : HugeIcons.strokeRoundedUpload01,
                          color: hasImg
                              ? CkColors.primary500
                              : theme.colorScheme.mutedForeground,
                          size: 22,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          hasImg ? 'Imagen lista' : 'Subir imagen',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: hasImg
                                ? CkColors.primary500
                                : theme.colorScheme.mutedForeground,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
              break;

            // ── Default: text ─────────────────────────────────────────────
            default:
              input = TextFormField(
                decoration: decoration,
                style: TextStyle(fontFamily: 'GoogleSansFlex', color: theme.colorScheme.foreground),
                onSaved: (val) => _formAnswers[id] = val,
                validator: isRequired
                    ? (val) => val == null || val.isEmpty
                          ? (t['booking_required'] ?? 'Requerido')
                          : null
                    : null,
              );
          }

          return Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label + (isRequired ? ' *' : ''),
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: theme.colorScheme.foreground,
                        ),
                      ),
                    ),
                    if (!isRequired)
                      Text(
                        'Opcional',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 11,
                          color: theme.colorScheme.mutedForeground,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                input,
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildConfirmButton(
    ShadThemeData theme,
    Map<String, dynamic> t,
    bool isDark,
    double bottomPad,
  ) {
    final canBook = _selectedTime != null && !_isLoading;
    final timeStr = _selectedTime != null ? _fmtTime(_selectedTime!) : null;
    final borderClr = isDark
        ? CkColors.neutral0.withValues(alpha: 0.08)
        : CkColors.neutral1000.withValues(alpha: 0.07);

    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, bottomPad + 12),
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        border: Border(top: BorderSide(color: borderClr, width: 0.5)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Selection summary chips (visible once time is picked)
          if (_selectedTime != null) ...[
            Row(
              children: [
                _SummaryChip(
                  icon: HugeIcons.strokeRoundedCalendar01,
                  label: DateFormat('MMM d', ref.read(localeProvider)).format(_selectedDate),
                ),
                const SizedBox(width: 6),
                _SummaryChip(
                  icon: HugeIcons.strokeRoundedTime01,
                  label: timeStr!,
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],

          // Confirm button
          SizedBox(
            width: double.infinity,
            height: 54,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: canBook
                    ? const LinearGradient(
                        colors: [_kIndigo, _kViolet],
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                      )
                    : null,
                color: canBook
                    ? null
                    : isDark
                    ? CkColors.neutral0.withValues(alpha: 0.07)
                    : CkColors.neutral1000.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(16),
                boxShadow: canBook
                    ? [
                        BoxShadow(
                          color: _kIndigo.withValues(alpha: 0.38),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ]
                    : null,
              ),
              child: ElevatedButton(
                onPressed: canBook ? _handleBooking : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  disabledBackgroundColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: _isLoading
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation(CkColors.neutral0),
                        ),
                      )
                    : Text(
                        canBook
                            ? '${t['booking_confirm'] ?? 'Confirm Booking'}  ·  $timeStr'
                            : t['booking_confirm'] ?? 'Confirm Booking',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: canBook
                              ? CkColors.neutral0
                              : isDark
                              ? CkColors.neutral0.withValues(alpha: 0.28)
                              : CkColors.neutral1000.withValues(alpha: 0.25),
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Section Label ────────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final IconData icon;
  final String label;

  const _SectionLabel({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Row(
      children: [
        Icon(icon, size: 16, color: theme.colorScheme.primary),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: theme.colorScheme.foreground,
          ),
        ),
      ],
    );
  }
}

// ─── Summary Chip ─────────────────────────────────────────────────────────────

class _SummaryChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _SummaryChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: CkColors.primary500.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: CkColors.primary500.withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: CkColors.primary500),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.85)
                  : CkColors.neutral1000.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Employee Selection ───────────────────────────────────────────────────────

class _EmployeeSelection extends ConsumerWidget {
  final int businessId;
  final List<int> assignedEmployeeIds;
  final int? selectedId;
  final bool staffSelected;
  final Function(int?) onSelect;
  final Map<String, dynamic> t;

  const _EmployeeSelection({
    required this.businessId,
    required this.assignedEmployeeIds,
    required this.selectedId,
    required this.staffSelected,
    required this.onSelect,
    required this.t,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ShadTheme.of(context);

    // If we have assigned staff IDs, fetch from staff table directly.
    // Otherwise fall back to all employees for this business.
    final AsyncValue<List<Map<String, dynamic>>> staffFuture;
    final bool usingStaffTable;
    if (assignedEmployeeIds.isNotEmpty) {
      staffFuture = ref.watch(assignedStaffProvider(assignedEmployeeIds));
      usingStaffTable = true;
    } else {
      staffFuture = ref.watch(employeesProvider(businessId));
      usingStaffTable = false;
    }

    return staffFuture.when(
      data: (staffList) {
        if (staffList.isEmpty) {
          return Text(
            t['booking_any_professional'] ?? 'Cualquier profesional disponible',
            style: TextStyle(fontFamily: 'GoogleSansFlex', color: theme.colorScheme.mutedForeground),
          );
        }
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _buildAvatarItem(
                context,
                id: null,
                name: t['booking_anyone'] ?? 'Cualquiera',
                imageUrl: null,
                isSelected: staffSelected && selectedId == null,
                theme: theme,
              ),
              ...staffList.map(
                (e) => _buildAvatarItem(
                  context,
                  id: e['id'],
                  name: usingStaffTable
                      ? (e['name'] ?? 'Staff')
                      : (e['first_name'] ?? 'Staff'),
                  imageUrl: e['photo_url'],
                  isSelected: staffSelected && selectedId == e['id'],
                  theme: theme,
                ),
              ),
            ],
          ),
        );
      },
      loading: () => const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Text(
        t['booking_error_staff'] ?? 'Error loading staff',
        style: const TextStyle(color: CkColors.error500),
      ),
    );
  }

  Widget _buildAvatarItem(
    BuildContext context, {
    required int? id,
    required String name,
    String? imageUrl,
    required bool isSelected,
    required ShadThemeData theme,
  }) {
    return GestureDetector(
      onTap: () => onSelect(id),
      child: Container(
        margin: const EdgeInsets.only(right: 16),
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: isSelected
                    ? const LinearGradient(
                        colors: [CkColors.primary500, CkColors.primary700],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      )
                    : null,
                border: isSelected
                    ? null
                    : Border.all(color: theme.colorScheme.border, width: 1.5),
              ),
              padding: const EdgeInsets.all(2),
              child: CircleAvatar(
                radius: 28,
                backgroundColor: theme.colorScheme.muted,
                backgroundImage: imageUrl != null && imageUrl.isNotEmpty
                    ? CachedNetworkImageProvider(imageUrl)
                    : null,
                child: imageUrl == null || imageUrl.isEmpty
                    ? Icon(
                        id == null
                            ? HugeIcons.strokeRoundedUserGroup
                            : HugeIcons.strokeRoundedUser,
                        color: theme.colorScheme.mutedForeground,
                        size: 22,
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              name,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w400,
                color: isSelected
                    ? CkColors.primary500
                    : theme.colorScheme.foreground,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Bool Chip ────────────────────────────────────────────────────────────────

class _BoolChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color color;
  final IconData icon;
  final VoidCallback onTap;

  const _BoolChip({
    required this.label,
    required this.selected,
    required this.color,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.12)
              : (isDark
                    ? CkColors.neutral0.withValues(alpha: 0.06)
                    : CkColors.neutral100),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? color : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: selected ? color : CkColors.neutral500),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                fontSize: 14,
                color: selected ? color : CkColors.neutral500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Employees Provider ───────────────────────────────────────────────────────

final employeesProvider =
    FutureProvider.family<List<Map<String, dynamic>>, int>((
      ref,
      businessId,
    ) async {
      final repo = ref.read(businessRepositoryProvider);
      return repo.getStaff(businessId);
    });

// ─── Assigned Staff Provider ─────────────────────────────────────────────────
// Fetches staff records by their IDs from the staff table.

final assignedStaffProvider =
    FutureProvider.family<List<Map<String, dynamic>>, List<int>>((
      ref,
      staffIds,
    ) async {
      if (staffIds.isEmpty) return [];
      final db = Supabase.instance.client;
      final rows = await db
          .from('staff')
          .select('id, name, role')
          .inFilter('id', staffIds);
      return List<Map<String, dynamic>>.from(rows);
    });

// ─── Open Slots Provider ─────────────────────────────────────────────────────
// Fetches available time slots from GET /bookings/open-slots.

final openSlotsProvider =
    FutureProvider.family<
      List<Map<String, dynamic>>,
      ({int businessId, String startDate, List<int> staffIds, int serviceId})
    >((ref, params) async {
      final api = ref.read(apiClientProvider);
      final queryParams = <String, dynamic>{
        'business_id': params.businessId,
        'start_date': params.startDate,
        'service_ids': jsonEncode([params.serviceId]),
      };
      if (params.staffIds.isNotEmpty) {
        queryParams['staff_ids'] = jsonEncode(params.staffIds);
      }
      final response = await api.get(
        '/bookings/open-slots',
        queryParameters: queryParams,
      );
      if (response == null) return [];
      final data = response['data'];
      if (data is List) return List<Map<String, dynamic>>.from(data);
      return [];
    });
