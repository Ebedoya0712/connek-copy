import 'dart:convert';
import 'package:flutter/material.dart';
import '../../../../features/discover/discover_page.dart'
    show createDiscoverPost;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/theme/locale_provider.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/ui/componentes/widgets/app_dialog.dart';
import '../../../../core/ui/componentes/widgets/picked_file_data.dart';
import '../providers/business_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Safely parses a field that may arrive as a List or as a JSON-encoded String.
List<dynamic> _safeList(dynamic value) {
  if (value == null) return [];
  if (value is List) return value;
  if (value is String && value.isNotEmpty) {
    try {
      final decoded = jsonDecode(value);
      if (decoded is List) return decoded;
    } catch (_) {}
  }
  return [];
}

class BusinessServiceSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic>? serviceToEdit;
  final String type; // 'service', 'event', 'item'
  /// True when rendered inside a modal bottom sheet (default). When false, the
  /// widget is presented as a full-screen route and renders a back button in
  /// place of the drag handle so the user can navigate out.
  final bool inSheet;

  const BusinessServiceSheet({
    super.key,
    this.serviceToEdit,
    this.type = 'service',
    this.inSheet = true,
  });

  @override
  ConsumerState<BusinessServiceSheet> createState() =>
      _BusinessServiceSheetState();
}

class _BusinessServiceSheetState extends ConsumerState<BusinessServiceSheet> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  final _priceController = TextEditingController();
  final _durationController = TextEditingController();
  final _stockController = TextEditingController();
  final _categoryController = TextEditingController();
  bool _isFree = false;
  List<String> _existingImages = []; // filenames from DB images column
  List<String> _removedImages = []; // filenames to remove on save
  List<PickedFileData> _addedFiles = []; // picked files to upload on save

  DateTime? _eventDate;
  TimeOfDay? _eventTime;

  List<Map<String, dynamic>> _employees = [];
  List<Map<String, dynamic>> _customQuestions = [];
  List<int> _selectedEmployeeIds = [];
  String? _previewImage;
  bool _showPreview = false;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();

    if (widget.serviceToEdit != null) {
      _showPreview = true;
      final s = widget.serviceToEdit!;
      _nameController.text = s['name'] ?? '';
      _descController.text = s['description'] ?? '';
      final rawPrice = s['price'];
      final rawPriceCents = s['price_cents'];
      _priceController.text = rawPrice != null
          ? rawPrice.toString()
          : rawPriceCents != null
          ? (rawPriceCents / 100).toStringAsFixed(2)
          : '';
      _durationController.text = (s['duration_minutes'] ?? s['duration'] ?? '')
          .toString();
      _stockController.text = (s['stock_quantity'] ?? s['stock'] ?? '')
          .toString();

      _previewImage = s['image'] ?? s['image_url'] ?? s['profile_image'];
      // _previewImage URL built below after _existingImages init

      if (s['event_date'] != null) {
        try {
          final dt = DateTime.parse(s['event_date']);
          _eventDate = dt;
          _eventTime = TimeOfDay.fromDateTime(dt);
        } catch (_) {}
      }

      _categoryController.text = s['category'] ?? s['service_category'] ?? '';

      // Determine if service is free
      final editPrice = double.tryParse(_priceController.text) ?? 0;
      _isFree = editPrice == 0 && _priceController.text.isEmpty;

      final customFormRaw = _safeList(s['custom_form']);
      _customQuestions = customFormRaw
          .whereType<Map<String, dynamic>>()
          .toList();
      // Parse staff_ids — backend stores as JSON string "[1,2,3]"
      final rawStaffIds = s['staff_ids'];
      if (rawStaffIds is String && rawStaffIds.isNotEmpty) {
        try {
          final parsed = jsonDecode(rawStaffIds);
          if (parsed is List) {
            _selectedEmployeeIds = parsed
                .map((e) => (e as num).toInt())
                .toList();
          }
        } catch (_) {}
      } else if (rawStaffIds is List) {
        _selectedEmployeeIds = rawStaffIds
            .map((e) => (e as num).toInt())
            .toList();
      }
      // Fallback to legacy field
      if (_selectedEmployeeIds.isEmpty) {
        _selectedEmployeeIds = _safeList(
          s['assigned_employee_ids'],
        ).whereType<int>().toList();
      }
      _existingImages = _safeList(s['images']).whereType<String>().toList();

      // Build preview URL from first existing image if no explicit preview
      if (_previewImage == null && _existingImages.isNotEmpty) {
        final bizId = s['business_id'] ?? s['id'];
        final svcId = s['id'];
        _previewImage = Supabase.instance.client.storage
            .from('business')
            .getPublicUrl('$bizId/services/$svcId/${_existingImages[0]}');
      }
    }

    _nameController.addListener(() => setState(() {}));
    _descController.addListener(() => setState(() {}));
    _priceController.addListener(() => setState(() {}));

    // Load staff from API
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadStaff());
  }

  /// Fetch all staff for the business via GET /staff?business_id=X,
  /// then enrich each with GET /staff/{staff_id} for full details.
  Future<void> _loadStaff() async {
    final api = ref.read(apiClientProvider);
    final businessData = ref.read(businessProvider).valueOrNull;
    final businessId =
        widget.serviceToEdit?['business_id'] ??
        businessData?.businessProfile?['id'];
    if (businessId == null) return;

    try {
      // 1. Get all staff IDs for this business
      final listRes = await api.get(
        '/staff',
        queryParameters: {'business_id': businessId},
      );
      if (listRes == null || listRes['success'] != true) return;
      final staffList = (listRes['data'] as List<dynamic>?) ?? [];

      // 2. Fetch full details for each staff member via GET /staff{id}
      final List<Map<String, dynamic>> loaded = [];
      for (final entry in staffList) {
        final staffId = (entry is Map ? entry['id'] : entry) as int?;
        if (staffId == null) continue;

        try {
          final res = await api.get('/staff/$staffId');
          if (res != null && res['success'] == true && res['data'] != null) {
            loaded.add(Map<String, dynamic>.from(res['data'] as Map));
          }
        } catch (e) {
          debugPrint('[ServiceSheet] Failed to load staff $staffId: $e');
        }
      }

      if (mounted && loaded.isNotEmpty) {
        setState(() => _employees = loaded);
      }
    } catch (e) {
      debugPrint('[ServiceSheet] Failed to load staff list: $e');
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _priceController.dispose();
    _durationController.dispose();
    _stockController.dispose();
    _categoryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final businessData = ref.watch(businessProvider);

    final t = ref.watch(translationProvider).valueOrNull ?? const {};
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor = isDark ? CkBnk.bnk2 : CkColors.neutral0;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final inputFillColor = isDark
        ? CkBnk.bnk2
        : CkColors.neutral100;

    String actionLabel = 'servicio';
    if (widget.type == 'event') actionLabel = 'evento';
    if (widget.type == 'item') actionLabel = 'item';

    // Botones y acentos: invertidos al theme (negro en light / blanco en dark).
    final kIndigo = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final kViolet = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final mutedColor = isDark ? CkColors.white38 : CkColors.black38;
    final cardColor = isDark
        ? CkBnk.bnk1
        : CkColors.neutral50;
    final borderColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.08)
        : CkColors.neutral1000.withValues(alpha: 0.06);

    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            // ── Drag handle (sheet) or Back row (full-screen route) ──
            if (widget.inSheet)
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(top: 12, bottom: 8),
                  decoration: BoxDecoration(
                    color: isDark ? CkColors.white24 : CkColors.black26,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(
                      HugeIcons.strokeRoundedArrowLeft01,
                      color: textColor,
                    ),
                    tooltip: t['back'] ?? 'Atrás',
                  ),
                ),
              ),

            // ── Header ───────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: kIndigo, // adaptive: invertido al theme
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      widget.type == 'event'
                          ? HugeIcons.strokeRoundedCalendar01
                          : widget.type == 'item'
                          ? HugeIcons.strokeRoundedShoppingBag01
                          : HugeIcons.strokeRoundedPenTool01,
                      color: isDark ? CkColors.neutral1000 : CkColors.neutral0,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.serviceToEdit != null
                              ? 'Editar $actionLabel'
                              : 'Nuevo $actionLabel',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: textColor,
                          ),
                        ),
                        Text(
                          widget.serviceToEdit != null
                              ? 'Modifica los detalles de tu $actionLabel'
                              : 'Completa los detalles para publicar',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 12,
                            color: mutedColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: () => setState(() => _showPreview = !_showPreview),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: _showPreview
                            ? kIndigo.withValues(alpha: 0.1)
                            : (isDark
                                  ? CkColors.neutral0.withValues(alpha: 0.05)
                                  : CkColors.neutral1000.withValues(alpha: 0.04)),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        _showPreview
                            ? HugeIcons.strokeRoundedView
                            : HugeIcons.strokeRoundedViewOff,
                        size: 18,
                        color: _showPreview ? kIndigo : mutedColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            Divider(height: 1, color: borderColor),

            // ── Scrollable body (preview + form + everything) ────────
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 16,
                  bottom: MediaQuery.of(context).viewInsets.bottom + 20,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildPreviewSection(t, mutedColor),
                    _buildNameDescSection(t, inputFillColor, textColor),
                    _buildPriceSection(
                      t,
                      inputFillColor,
                      textColor,
                      borderColor,
                      isDark,
                    ),

                    // ── Stock (Item Only) ────────────────────────────
                    if (widget.type == 'item') ...[
                      _buildLabel(t['service_stock'] ?? 'Stock / Cantidad'),
                      _buildTextField(
                        controller: _stockController,
                        hint: 'Ej: 50',
                        fillColor: inputFillColor,
                        textColor: textColor,
                        keyboardType: TextInputType.number,
                      ),
                      const SizedBox(height: 16),
                    ],

                    _buildEventDateSection(
                      t,
                      inputFillColor,
                      textColor,
                      borderColor,
                      mutedColor,
                    ),
                    _buildDurationSection(t, inputFillColor, textColor),
                    _buildCategorySection(t, inputFillColor, textColor),
                    _buildMediaSection(
                      t,
                      cardColor,
                      textColor,
                      borderColor,
                      mutedColor,
                    ),

                    // ── Custom Form Builder ──────────────────────────
                    _buildSectionHeader(
                      icon: Icons.assignment_outlined,
                      title: 'Cuestionario del Cliente',
                      subtitle:
                          'Preguntas que el cliente debe responder al reservar.',
                      isDark: isDark,
                    ),
                    const SizedBox(height: 12),
                    if (_customQuestions.isNotEmpty)
                      ReorderableListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _customQuestions.length,
                        onReorder: (oldIndex, newIndex) {
                          setState(() {
                            if (newIndex > oldIndex) newIndex--;
                            final item = _customQuestions.removeAt(oldIndex);
                            _customQuestions.insert(newIndex, item);
                          });
                        },
                        itemBuilder: (context, index) {
                          final q = _customQuestions[index];
                          return _buildQuestionCard(
                            key: ValueKey(q['id'] ?? index),
                            q: q,
                            index: index,
                            isDark: isDark,
                            textColor: textColor,
                            inputFillColor: inputFillColor,
                          );
                        },
                      ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _showAddQuestionDialog,
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(
                          'Añadir Pregunta',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: kIndigo,
                          side: BorderSide(color: kIndigo, width: 1.5),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),

                    // ── Staff Assignment ─────────────────────────────
                    _buildSectionHeader(
                      icon: Icons.people_alt_outlined,
                      title: t['staff_assignment'] ?? 'Staff Assignment',
                      subtitle:
                          t['staff_assignment_desc'] ??
                          'Select which employees can provide this service.',
                      isDark: isDark,
                    ),
                    const SizedBox(height: 12),
                    if (_employees.isNotEmpty)
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _employees.map((emp) {
                          final empId = emp['id'] as int?;
                          if (empId == null) return const SizedBox.shrink();
                          final isSelected = _selectedEmployeeIds.contains(
                            empId,
                          );
                          final name =
                              (emp['name'] ?? (t['employee'] ?? 'Employee'))
                                  .toString();
                          return GestureDetector(
                            onTap: () => setState(() {
                              if (isSelected) {
                                _selectedEmployeeIds.remove(empId);
                              } else {
                                _selectedEmployeeIds.add(empId);
                              }
                            }),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected ? kIndigo : cardColor,
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(
                                  color: isSelected ? kIndigo : borderColor,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircleAvatar(
                                    radius: 12,
                                    backgroundColor: isSelected
                                        ? CkColors.neutral0.withValues(alpha: 0.25)
                                        : mutedColor.withValues(alpha: 0.2),
                                    backgroundImage: _isValidImg(emp['image'])
                                        ? CachedNetworkImageProvider(
                                            emp['image'].toString(),
                                          )
                                        : null,
                                    child: !_isValidImg(emp['image'])
                                        ? Text(
                                            name.substring(0, 1).toUpperCase(),
                                            style: TextStyle(
                                              fontSize: 10,
                                              color: isSelected
                                                  ? CkColors.neutral0
                                                  : textColor,
                                            ),
                                          )
                                        : null,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    name,
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: isSelected
                                          ? CkColors.neutral0
                                          : textColor,
                                    ),
                                  ),
                                  if (isSelected) ...[
                                    const SizedBox(width: 4),
                                    const Icon(
                                      Icons.check_rounded,
                                      size: 14,
                                      color: CkColors.neutral0,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          t['no_employees_registered'] ??
                              'No employees registered yet.',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 12,
                            color: mutedColor,
                          ),
                        ),
                      ),
                    const SizedBox(height: 28),

                    // ── Delete Button ────────────────────────────────
                    if (widget.serviceToEdit != null)
                      GestureDetector(
                        onTap: _deleteService,
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: CkColors.error500.withValues(alpha: 0.3),
                            ),
                            color: CkColors.error500.withValues(
                              alpha: isDark ? 0.08 : 0.04,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                HugeIcons.strokeRoundedDelete01,
                                color: CkColors.error500,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                t['delete_this_service'] ??
                                    'Delete this service',
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: CkColors.error500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ),

            // ── Footer ───────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              decoration: BoxDecoration(
                color: backgroundColor,
                border: Border(top: BorderSide(color: borderColor)),
              ),
              child: SafeArea(
                top: false,
                child: SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: _isLoading
                      ? Center(
                          child: SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: kIndigo,
                            ),
                          ),
                        )
                      : GestureDetector(
                          onTap: _saveService,
                          child: Container(
                            decoration: BoxDecoration(
                              color: kIndigo, // adaptive: white in dark, black in light
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Center(
                              child: Text(
                                widget.serviceToEdit != null
                                    ? 'Guardar cambios'
                                    : 'Publicar $actionLabel',
                                style: TextStyle(
                                  fontFamily: 'GoogleSansFlex',
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  // Invert: en dark btn=white→text=black; en light btn=black→text=white.
                                  color: isDark ? CkColors.neutral1000 : CkColors.neutral0,
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── 1. Preview Section ──────────────────────────────────────────────────
  Widget _buildPreviewSection(Map<String, dynamic> t, Color mutedColor) {
    if (!_showPreview) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          (t['preview'] ?? 'Preview').toString().toUpperCase(),
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontWeight: FontWeight.w700,
            fontSize: 10,
            color: mutedColor,
            letterSpacing: 1,
          ),
        ),
        const SizedBox(height: 8),
        _buildLivePreviewCard(),
        const SizedBox(height: 24),
      ],
    );
  }

  // ── 2. Name & Description Section ─────────────────────────────────────
  Widget _buildNameDescSection(
    Map<String, dynamic> t,
    Color inputFillColor,
    Color textColor,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel(t['service_name_label'] ?? 'Service name'),
        _buildTextField(
          controller: _nameController,
          hint: t['service_name_hint'] ?? 'e.g. Haircuts for men',
          fillColor: inputFillColor,
          textColor: textColor,
        ),
        const SizedBox(height: 16),
        _buildLabel(t['service_desc_label'] ?? 'Description'),
        _buildTextField(
          controller: _descController,
          hint:
              t['service_desc_hint'] ??
              'e.g. We offer haircut services for men.',
          maxLines: 4,
          fillColor: inputFillColor,
          textColor: textColor,
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  // ── 3. Price Section ──────────────────────────────────────────────────
  Widget _buildPriceSection(
    Map<String, dynamic> t,
    Color inputFillColor,
    Color textColor,
    Color borderColor,
    bool isDark,
  ) {
    const kIndigo = CkColors.primary500;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel(t['service_price_label'] ?? 'Price'),
        GestureDetector(
          onTap: () => setState(() {
            _isFree = !_isFree;
            if (_isFree) _priceController.clear();
          }),
          child: Row(
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: _isFree ? kIndigo : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: _isFree ? kIndigo : borderColor,
                    width: 1.5,
                  ),
                ),
                child: _isFree
                    ? const Icon(
                        Icons.check_rounded,
                        size: 14,
                        color: CkColors.neutral0,
                      )
                    : null,
              ),
              const SizedBox(width: 10),
              Text(
                t['service_free'] ?? 'Free service',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: textColor,
                ),
              ),
            ],
          ),
        ),
        if (!_isFree) ...[
          const SizedBox(height: 10),
          _buildTextField(
            controller: _priceController,
            hint: '\$ 0.00',
            fillColor: inputFillColor,
            textColor: textColor,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
        ],
        const SizedBox(height: 16),
      ],
    );
  }

  // ── 4. Event Date Section ─────────────────────────────────────────────
  Widget _buildEventDateSection(
    Map<String, dynamic> t,
    Color inputFillColor,
    Color textColor,
    Color borderColor,
    Color mutedColor,
  ) {
    if (widget.type != 'event') return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel(t['service_event_date'] ?? 'Date & Time'),
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: () async {
                  final date = await showDatePicker(
                    context: context,
                    initialDate: DateTime.now(),
                    firstDate: DateTime.now(),
                    lastDate: DateTime(2101),
                  );
                  if (date != null) setState(() => _eventDate = date);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: inputFillColor,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        HugeIcons.strokeRoundedCalendar01,
                        size: 16,
                        color: mutedColor,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _eventDate == null
                            ? (t['service_date_placeholder'] ?? 'Date')
                            : '${_eventDate!.day}/${_eventDate!.month}/${_eventDate!.year}',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: textColor,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: GestureDetector(
                onTap: () async {
                  final time = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay.now(),
                  );
                  if (time != null) setState(() => _eventTime = time);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: inputFillColor,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        HugeIcons.strokeRoundedClock01,
                        size: 16,
                        color: mutedColor,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _eventTime == null
                            ? (t['service_time_placeholder'] ?? 'Time')
                            : _eventTime!.format(context),
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: textColor,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  // ── 5. Duration Section ───────────────────────────────────────────────
  Widget _buildDurationSection(
    Map<String, dynamic> t,
    Color inputFillColor,
    Color textColor,
  ) {
    if (widget.type == 'item') return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel(
          '${t['service_duration_label'] ?? 'Duration'} (${t['service_duration_minutes'] ?? 'minutes'}) *',
        ),
        _buildTextField(
          controller: _durationController,
          hint: t['service_duration_hint'] ?? 'e.g. 30',
          fillColor: inputFillColor,
          textColor: textColor,
          keyboardType: TextInputType.number,
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  // ── 6. Category Section ───────────────────────────────────────────────
  Widget _buildCategorySection(
    Map<String, dynamic> t,
    Color inputFillColor,
    Color textColor,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel(t['service_category_label'] ?? 'Category'),
        _buildTextField(
          controller: _categoryController,
          hint: t['service_category_hint'] ?? 'e.g. Massage, Barber, Fitness',
          fillColor: inputFillColor,
          textColor: textColor,
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  // ── 7. Media Section ──────────────────────────────────────────────────

  String _imageUrl(String filename) {
    final bizId =
        widget.serviceToEdit?['business_id'] ??
        widget.serviceToEdit?['id'] ??
        0;
    final svcId = widget.serviceToEdit?['id'] ?? 'new';
    return Supabase.instance.client.storage
        .from('business')
        .getPublicUrl('$bizId/services/$svcId/$filename');
  }

  Widget _buildMediaSection(
    Map<String, dynamic> t,
    Color cardColor,
    Color textColor,
    Color borderColor,
    Color mutedColor,
  ) {
    final visibleImages = _existingImages
        .where((f) => !_removedImages.contains(f))
        .toList();
    final hasFiles = visibleImages.isNotEmpty || _addedFiles.isNotEmpty;
    const kIndigo = CkColors.primary500;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel(t['files'] ?? 'Files'),
        if (!hasFiles)
          GestureDetector(
            onTap: _pickNewFiles,
            child: Container(
              width: double.infinity,
              height: 100,
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    HugeIcons.strokeRoundedImage01,
                    size: 28,
                    color: kIndigo,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Upload images or videos',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontWeight: FontWeight.w600,
                      color: textColor,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    'Hasta 20 archivos · 50MB c/u · fotos y videos',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, color: mutedColor),
                  ),
                ],
              ),
            ),
          ),
        if (hasFiles) ...[
          SizedBox(
            height: 90,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: visibleImages.length + _addedFiles.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                if (index < visibleImages.length) {
                  return _buildExistingThumbnail(
                    visibleImages[index],
                    borderColor,
                  );
                }
                return _buildPickedThumbnail(
                  index - visibleImages.length,
                  borderColor,
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: _pickNewFiles,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderColor),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(HugeIcons.strokeRoundedAdd01, size: 18, color: kIndigo),
                  const SizedBox(width: 6),
                  Text(
                    'Add more',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: kIndigo,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 28),
      ],
    );
  }

  Widget _buildExistingThumbnail(String filename, Color borderColor) {
    final lower = filename.toLowerCase();
    final isVideo = lower.endsWith('.mp4') || lower.endsWith('.mov') ||
        lower.endsWith('.webm') || lower.endsWith('.m4v');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        Container(
          width: 90,
          height: 90,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: isVideo
                ? Container(
                    color: isDark ? CkBnk.bnk2 : CkColors.neutral200,
                    child: const Center(
                      child: Icon(
                        HugeIcons.strokeRoundedVideo01,
                        size: 28,
                        color: CkColors.primary500,
                      ),
                    ),
                  )
                : CachedNetworkImage(
                    imageUrl: _imageUrl(filename),
                    fit: BoxFit.cover,
                    width: 90,
                    height: 90,
                  ),
          ),
        ),
        if (isVideo)
          const Positioned(
            bottom: 4, left: 4,
            child: Icon(Icons.play_circle_fill, color: CkColors.neutral0, size: 22),
          ),
        Positioned(
          top: 4,
          right: 4,
          child: GestureDetector(
            onTap: () => setState(() => _removedImages.add(filename)),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: CkColors.neutral1000.withValues(alpha: 0.6),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.close, size: 12, color: CkColors.neutral0),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPickedThumbnail(int index, Color borderColor) {
    final file = _addedFiles[index];
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        Container(
          width: 90,
          height: 90,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: file.isImage
                ? Image.memory(
                    file.bytes,
                    fit: BoxFit.cover,
                    width: 90,
                    height: 90,
                  )
                : Container(
                    color: isDark
                        ? CkBnk.bnk2
                        : CkColors.neutral200,
                    child: Center(
                      child: Icon(
                        file.isVideo
                            ? HugeIcons.strokeRoundedVideo01
                            : HugeIcons.strokeRoundedFile01,
                        size: 28,
                        color: CkColors.primary500,
                      ),
                    ),
                  ),
          ),
        ),
        Positioned(
          top: 4,
          right: 4,
          child: GestureDetector(
            onTap: () => setState(() => _addedFiles.removeAt(index)),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: CkColors.neutral1000.withValues(alpha: 0.6),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.close, size: 12, color: CkColors.neutral0),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _pickNewFiles() async {
    final totalVisible =
        _existingImages.where((f) => !_removedImages.contains(f)).length +
        _addedFiles.length;
    if (totalVisible >= 20) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: const Text('Máximo 20 archivos'),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
      return;
    }

    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'webp', 'gif', 'heic', 'mp4', 'mov', 'webm', 'm4v'],
      withData: true,
    );
    if (result == null) return;

    int skippedTooBig = 0;
    for (final pf in result.files) {
      final currentTotal =
          _existingImages.where((f) => !_removedImages.contains(f)).length +
          _addedFiles.length;
      // Up to 20 media files per service.
      if (currentTotal >= 20) break;
      if (pf.bytes == null) continue;
      // 50 MB per file (enough for short videos).
      if (pf.size / (1024 * 1024) > 50) {
        skippedTooBig++;
        continue;
      }

      _addedFiles.add(
        PickedFileData(
          name: pf.name,
          extension: pf.extension?.toLowerCase() ?? '',
          bytes: pf.bytes!,
        ),
      );
    }
    if (skippedTooBig > 0 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$skippedTooBig archivo(s) excedieron 50MB y fueron omitidos'),
          backgroundColor: CkColors.warning500,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
    setState(() {});
  }

  Widget _buildLabel(String text) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: isDark ? CkColors.neutral0 : CkColors.neutral800,
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    required Color fillColor,
    required Color textColor,
    int maxLines = 1,
    TextInputType? keyboardType,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.08)
        : CkColors.neutral1000.withValues(alpha: 0.06);
    return TextField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboardType,
      style: TextStyle(fontFamily: 'GoogleSansFlex', color: textColor, fontSize: 14),
      decoration: InputDecoration(
        filled: true,
        fillColor: fillColor,
        hintText: hint,
        hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500, fontSize: 13),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: CkColors.primary500, width: 1.5),
        ),
      ),
    );
  }

  bool _isValidImg(dynamic url) =>
      url != null &&
      url.toString().isNotEmpty &&
      (url.toString().startsWith('http://') ||
          url.toString().startsWith('https://'));

  Widget _buildSectionHeader({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool isDark,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: CkColors.primary500.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: CkColors.primary500, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 12, color: CkColors.neutral500),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildQuestionCard({
    required Key key,
    required Map<String, dynamic> q,
    required int index,
    required bool isDark,
    required Color textColor,
    required Color inputFillColor,
  }) {
    final type = q['type'] as String? ?? 'text';
    final typeInfo = _questionTypeInfo(type);
    final isRequired = q['required'] == true;

    return Container(
      key: key,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: inputFillColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: (typeInfo['color'] as Color).withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: (typeInfo['color'] as Color).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              typeInfo['icon'] as IconData,
              color: typeInfo['color'] as Color,
              size: 16,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  q['label'] ?? 'Pregunta sin título',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(
                      typeInfo['label'] as String,
                      style: TextStyle(
                        fontSize: 11,
                        color: typeInfo['color'] as Color,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (isRequired)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: CkColors.error500.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'Obligatorio',
                          style: TextStyle(
                            fontSize: 10,
                            color: CkColors.error500,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    if (type == 'options' || type == 'multiselect') ...[
                      const SizedBox(width: 6),
                      Text(
                        '${_safeList(q['options']).length} opciones',
                        style: const TextStyle(
                          fontSize: 11,
                          color: CkColors.neutral500,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: CkColors.error500,
              size: 20,
            ),
            onPressed: () => setState(() => _customQuestions.removeAt(index)),
          ),
          const Icon(Icons.drag_handle_rounded, color: CkColors.neutral500, size: 20),
        ],
      ),
    );
  }

  Map<String, dynamic> _questionTypeInfo(String type) {
    switch (type) {
      case 'text':
        return {
          'icon': Icons.short_text_rounded,
          'label': 'Texto corto',
          'color': CkColors.info500,
        };
      case 'paragraph':
        return {
          'icon': Icons.notes_rounded,
          'label': 'Párrafo',
          'color': CkColors.secondary500,
        };
      case 'number':
        return {
          'icon': Icons.tag_rounded,
          'label': 'Número',
          'color': CkColors.success500,
        };
      case 'boolean':
        return {
          'icon': Icons.toggle_on_rounded,
          'label': 'Sí / No',
          'color': CkColors.warning500,
        };
      case 'options':
        return {
          'icon': Icons.radio_button_checked_rounded,
          'label': 'Selección única',
          'color': CkColors.error500,
        };
      case 'multiselect':
        return {
          'icon': Icons.check_box_rounded,
          'label': 'Selección múltiple',
          'color': CkColors.secondary500,
        };
      case 'rating':
        return {
          'icon': Icons.star_rounded,
          'label': 'Calificación (1–5)',
          'color': CkColors.warning500,
        };
      case 'date':
        return {
          'icon': Icons.calendar_today_rounded,
          'label': 'Fecha',
          'color': CkColors.info500,
        };
      case 'phone':
        return {
          'icon': Icons.phone_rounded,
          'label': 'Teléfono',
          'color': CkColors.success400,
        };
      case 'image':
        return {
          'icon': Icons.image_outlined,
          'label': 'Imagen',
          'color': CkColors.primary500,
        };
      default:
        return {
          'icon': Icons.help_outline_rounded,
          'label': type,
          'color': CkColors.neutral500,
        };
    }
  }

  Widget _buildLivePreviewCard() {
    final title = _nameController.text.isEmpty
        ? 'Nombre del servicio'
        : _nameController.text;
    final desc = _descController.text.isEmpty
        ? 'Descripción corta del servicio o evento...'
        : _descController.text;
    final price = _priceController.text.isEmpty ? '0' : _priceController.text;

    ImageProvider? imageProvider;
    if (_previewImage != null) {
      if (_previewImage!.startsWith('http')) {
        imageProvider = CachedNetworkImageProvider(_previewImage!);
      } else {
        imageProvider = NetworkImage(_previewImage!); // Placeholder
      }
    } else if (widget.serviceToEdit != null) {
      final img =
          widget.serviceToEdit!['image'] ?? widget.serviceToEdit!['image_url'];
      if (img != null) {
        imageProvider = CachedNetworkImageProvider(img);
      } else if (_existingImages.isNotEmpty) {
        final bizId =
            widget.serviceToEdit!['business_id'] ?? widget.serviceToEdit!['id'];
        final svcId = widget.serviceToEdit!['id'];
        final url = Supabase.instance.client.storage
            .from('business')
            .getPublicUrl('$bizId/services/$svcId/${_existingImages[0]}');
        imageProvider = CachedNetworkImageProvider(url);
      }
    }

    // --- EVENT STYLE ---
    if (widget.type == 'event') {
      final timeLeft = _eventDate != null
          ? 'Finaliza en ${_eventDate!.difference(DateTime.now()).inDays} días'
          : 'Finaliza en 5 días';

      return Container(
        height: 220,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          image: imageProvider != null
              ? DecorationImage(image: imageProvider, fit: BoxFit.cover)
              : null,
          color: imageProvider == null ? CkColors.neutral300 : null,
        ),
        child: Stack(
          children: [
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    CkColors.neutral1000.withValues(alpha: 0.2),
                    CkColors.neutral1000.withValues(alpha: 0.8),
                  ],
                  stops: const [0.4, 0.7, 1.0],
                ),
              ),
            ),
            // Blue Pill
            Positioned(
              top: 16,
              left: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: CkColors.info500,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.access_time,
                      color: CkColors.neutral0,
                      size: 14,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      timeLeft,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: CkColors.neutral0,
                        fontFamily: 'GoogleSansFlex',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Text
            Positioned(
              bottom: 20,
              left: 20,
              right: 20,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PROMOCIÓN',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: CkColors.white70,
                            letterSpacing: 1.0,
                            fontFamily: 'GoogleSansFlex',
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: CkColors.neutral0,
                            fontFamily: 'GoogleSansFlex',
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: CkColors.neutral0,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.arrow_forward,
                      color: CkColors.black87,
                      size: 20,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // --- SERVICE / DEFAULT STYLE ---
    return Container(
      height: 180,
      decoration: BoxDecoration(
        color: CkColors.neutral300,
        borderRadius: BorderRadius.circular(16),
        image: imageProvider != null
            ? DecorationImage(image: imageProvider, fit: BoxFit.cover)
            : null,
      ),
      child: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  CkColors.neutral1000.withValues(alpha: 0.1),
                  CkColors.neutral1000.withValues(alpha: 0.3),
                  CkColors.neutral1000.withValues(alpha: 0.8),
                ],
                stops: const [0.0, 0.5, 1.0],
              ),
            ),
          ),
          Positioned(
            top: 16,
            left: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: CkColors.neutral0.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: CkColors.neutral1000,
                  fontFamily: 'GoogleSansFlex',
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          Positioned(
            bottom: 16,
            left: 16,
            right: 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  desc,
                  style: TextStyle(
                    color: CkColors.neutral0,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    fontFamily: 'GoogleSansFlex',
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                Text(
                  '\$$price',
                  style: TextStyle(
                    color: CkColors.info500,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'GoogleSansFlex',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddQuestionDialog() async {
    String label = '';
    String type = 'text';
    bool required = false;
    String optionsText = '';
    final formKey = GlobalKey<FormState>();

    const allTypes = [
      'text',
      'paragraph',
      'number',
      'boolean',
      'options',
      'multiselect',
      'rating',
      'date',
      'phone',
      'image',
    ];

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setS) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final bg = isDark ? CkBnk.bnk2 : CkColors.neutral0;
          final fillColor = isDark
              ? CkBnk.bnk2
              : CkColors.neutral100;
          final textColor = isDark ? CkColors.neutral0 : CkColors.neutral800;
          final typeInfo = _questionTypeInfo(type);
          final needsOptions = type == 'options' || type == 'multiselect';

          return Container(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(context).viewInsets.bottom + 32,
            ),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
            ),
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Handle
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 20),
                        decoration: BoxDecoration(
                          color: CkColors.neutral400,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),

                    // Title row
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: (typeInfo['color'] as Color).withValues(
                              alpha: 0.12,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            typeInfo['icon'] as IconData,
                            color: typeInfo['color'] as Color,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'Nueva Pregunta',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: textColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // Question text
                    TextFormField(
                      autofocus: true,
                      decoration: InputDecoration(
                        labelText: 'Pregunta',
                        hintText: 'Ej: ¿Tiene alguna alergia?',
                        filled: true,
                        fillColor: fillColor,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      style: TextStyle(color: textColor),
                      onChanged: (val) => label = val,
                      validator: (val) =>
                          val == null || val.isEmpty ? 'Requerido' : null,
                    ),
                    const SizedBox(height: 16),

                    // Type picker — scrollable chips
                    Text(
                      'Tipo de respuesta',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: textColor,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: allTypes.map((t) {
                        final info = _questionTypeInfo(t);
                        final isSelected = type == t;
                        return GestureDetector(
                          onTap: () => setS(() => type = t),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? (info['color'] as Color).withValues(
                                      alpha: 0.15,
                                    )
                                  : fillColor,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: isSelected
                                    ? info['color'] as Color
                                    : Colors.transparent,
                                width: 1.5,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  info['icon'] as IconData,
                                  size: 14,
                                  color: isSelected
                                      ? info['color'] as Color
                                      : CkColors.neutral500,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  info['label'] as String,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: isSelected
                                        ? info['color'] as Color
                                        : CkColors.neutral500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),

                    // Options field (for options / multiselect)
                    if (needsOptions) ...[
                      const SizedBox(height: 16),
                      TextFormField(
                        decoration: InputDecoration(
                          labelText: 'Opciones (separadas por comas)',
                          hintText: 'Ej: Mañana, Tarde, Noche',
                          filled: true,
                          fillColor: fillColor,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        style: TextStyle(color: textColor),
                        onChanged: (val) => optionsText = val,
                        validator: (val) => val == null || val.isEmpty
                            ? 'Agrega opciones'
                            : null,
                      ),
                    ],

                    const SizedBox(height: 16),

                    // Required toggle
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: fillColor,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: SwitchListTile(
                        title: Text(
                          'Respuesta obligatoria',
                          style: TextStyle(
                            color: textColor,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        value: required,
                        activeThumbColor: CkColors.primary500,
                        contentPadding: EdgeInsets.zero,
                        onChanged: (val) => setS(() => required = val),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Save button
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        icon: const Icon(
                          Icons.check_rounded,
                          color: CkColors.neutral0,
                        ),
                        label: const Text(
                          'Guardar Pregunta',
                          style: TextStyle(
                            color: CkColors.neutral0,
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: CkColors.primary500,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: 0,
                        ),
                        onPressed: () {
                          if (formKey.currentState!.validate()) {
                            final question = <String, dynamic>{
                              'id': DateTime.now().millisecondsSinceEpoch
                                  .toString(),
                              'label': label.trim(),
                              'type': type,
                              'required': required,
                            };
                            if (needsOptions) {
                              question['options'] = optionsText
                                  .split(',')
                                  .map((e) => e.trim())
                                  .where((e) => e.isNotEmpty)
                                  .toList();
                            }
                            setState(() => _customQuestions.add(question));
                            Navigator.pop(ctx);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _saveService() async {
    if (_isLoading) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final price = _isFree
        ? 0.0
        : (double.tryParse(_priceController.text.trim()) ?? 0.0);
    final priceCents = (price * 100).toInt();

    String? eventDateIso;
    if (_eventDate != null) {
      final t = _eventTime ?? const TimeOfDay(hour: 0, minute: 0);
      final dt = DateTime(
        _eventDate!.year,
        _eventDate!.month,
        _eventDate!.day,
        t.hour,
        t.minute,
      );
      eventDateIso = dt.toIso8601String();
    }

    final payload = {
      'name': _nameController.text.trim(),
      'description': _descController.text.trim(),
      'price_cents': priceCents,
      'price_low_cents': priceCents,
      'price_high_cents': priceCents,
      'duration_minutes':
          int.tryParse(
            _durationController.text.replaceAll(RegExp(r'[^0-9]'), ''),
          ) ??
          30,
      'service_category': _categoryController.text.trim(),
      'type': widget.type,
    };

    if (widget.type == 'item') {
      payload['stock_quantity'] =
          int.tryParse(_stockController.text.trim()) ?? 0;
    }
    if (widget.type == 'event' && eventDateIso != null) {
      payload['event_date'] = eventDateIso;
    }

    // Save custom form
    payload['custom_form'] = _customQuestions;
    payload['staff_ids'] = jsonEncode(_selectedEmployeeIds);

    final businessData = ref.read(businessProvider).value;

    if (businessData?.businessProfile == null ||
        (businessData!.businessProfile!['id'] == null)) {
      if (mounted) setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Error: negocio no encontrado')),
      );
      return;
    }

    final businessId = businessData.businessProfile!['id'];
    payload['business_id'] = businessId;

    // Build multipart files from picked files
    final multipartImages = <http.MultipartFile>[];
    for (final file in _addedFiles) {
      multipartImages.add(
        http.MultipartFile.fromBytes('images', file.bytes, filename: file.name),
      );
    }

    // For updates, tell server which existing images to remove
    if (widget.serviceToEdit != null && _removedImages.isNotEmpty) {
      payload['images_to_remove'] = jsonEncode(_removedImages);
    }

    final repo = ref.read(businessRepositoryProvider);
    bool success = false;

    try {
      if (widget.serviceToEdit != null) {
        final id = widget.serviceToEdit!['id'];
        final res = await repo.updateService(
          id,
          payload,
          images: multipartImages.isNotEmpty ? multipartImages : null,
        );
        success = res != null;
      } else {
        final res = await repo.createService(
          payload,
          images: multipartImages.isNotEmpty ? multipartImages : null,
        );
        success = res != null;
        if (success && res != null) {
          // Auto-post to Discover feed
          final bizId = (res['business_id'] as num?)?.toInt();
          final svcId = (res['id'] as num?)?.toInt();
          final imgUrl = (res['profile_image'] ?? '').toString();
          createDiscoverPost(
            type: 'service',
            title: payload['name']?.toString() ?? 'Nuevo servicio',
            description: payload['description']?.toString(),
            imageUrl: imgUrl.isNotEmpty ? imgUrl : null,
            businessId: bizId,
            referenceId: svcId,
          );
        }
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }

    if (mounted) {
      if (success) {
        ref.invalidate(businessProvider);
        final t = ref.read(translationProvider).valueOrNull ?? const {};
        final isEdit = widget.serviceToEdit != null;
        final title = isEdit
            ? (t['service_updated_title'] ?? 'Service Updated!')
            : (t['service_created_title'] ?? 'Service Created!');
        final body = isEdit
            ? (t['service_updated_body'] ??
                  'Your service has been updated successfully.')
            : (t['service_created_body'] ??
                  'Your service has been created successfully.');
        await showAppDialog(
          context: context,
          title: title,
          description: body,
          cancelText: t['booking_dismiss'] ?? 'Got it',
          icon: HugeIcons.strokeRoundedCheckmarkCircle01,
          barrierDismissible: false,
        );
        if (mounted) Navigator.pop(context);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error guardando el servicio')),
        );
      }
    }
  }

  Future<void> _deleteService() async {
    if (widget.serviceToEdit == null) return;
    final t = ref.read(translationProvider).valueOrNull ?? const {};
    final repo = ref.read(businessRepositoryProvider);
    final id = widget.serviceToEdit!['id'];

    final success = await showAppAsyncDialog(
      context: context,
      loadingTitle: t['deleting_service'] ?? 'Deleting service...',
      future: () => repo.deleteService(id),
      successTitle: t['service_deleted'] ?? 'Service deleted',
      failTitle: t['error_deleting_service'] ?? 'Error deleting service',
      failDescription: t['try_again_later'] ?? 'Please try again later.',
    );

    if (success && mounted) {
      ref.invalidate(businessProvider);
      Navigator.pop(context);
    }
  }
}
