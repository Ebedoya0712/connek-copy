import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:http/http.dart' as http;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:image_picker/image_picker.dart';

import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/features/auth/providers/accounts_provider.dart';
import 'package:connek_frontend/features/settings/providers/profile_provider.dart';
import 'package:connek_frontend/features/buy/services/client_requests_service.dart';
import 'package:connek_frontend/features/buy/providers/client_requests_provider.dart';
import 'package:connek_frontend/features/buy/models/service_request_model.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/app_dialog.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─── Gradient palette ───────────────────────────────────────────────────────
const _kStart = CkColors.primary500;
const _kEnd = CkColors.secondary500;

// ─── Entry point (wrapper for router) ───────────────────────────────────────
class CreateRequestPageV2 extends ConsumerWidget {
  final ServiceRequest? request;
  const CreateRequestPageV2({super.key, this.request});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return CreateRequestPage(request: request);
  }
}

// ─── Main page ───────────────────────────────────────────────────────────────
class CreateRequestPage extends ConsumerStatefulWidget {
  final ServiceRequest? request;
  final bool inSheet;
  const CreateRequestPage({super.key, this.request, this.inSheet = false});

  @override
  ConsumerState<CreateRequestPage> createState() => _CreateRequestPageState();
}

class _CreateRequestPageState extends ConsumerState<CreateRequestPage> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _maxBudgetController = TextEditingController();
  final _locationController = TextEditingController();
  final _categoryController = TextEditingController();
  final _subcategoryController = TextEditingController();
  final _keywordsController = TextEditingController();

  bool _isSaving = false;
  List<XFile> _pickedFiles = const [];
  String? _selectedUrgency;

  @override
  void initState() {
    super.initState();
    if (widget.request != null) {
      _titleController.text = widget.request!.title;
      _descriptionController.text = widget.request!.message;
      if (widget.request!.amount > 0) {
        _maxBudgetController.text = widget.request!.amount.toStringAsFixed(0);
      }
      // Existing files from a previous request are already on the server
      // Note: role, status, etc. are currently not in controllers because they might be derived.
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _maxBudgetController.dispose();
    _locationController.dispose();
    _categoryController.dispose();
    _subcategoryController.dispose();
    _keywordsController.dispose();
    super.dispose();
  }

  int? _parseBudgetCents(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return null;
    final normalized = value.replaceAll(',', '.');
    final parsed = double.tryParse(normalized);
    if (parsed == null || parsed < 0) return null;
    return (parsed * 100).round();
  }

  Future<void> _pickImages(Map<String, String> t) async {
    final picker = ImagePicker();
    final images = await picker.pickMultiImage(imageQuality: 85);
    if (images.isEmpty || !mounted) return;
    setState(() {
      _pickedFiles = [..._pickedFiles, ...images];
    });
  }

  Future<void> _submit(Map<String, String> t) async {
    final profile = ref.read(profileProvider).value;
    if (profile == null) {
      _snack(t['create_request_error_login'] ?? 'You must be logged in.');
      return;
    }

    final title = _titleController.text.trim();
    if (title.isEmpty || title.length < 5) {
      _snack(
        t['create_request_error_title_short'] ??
            'Title is required (at least 5 characters).',
      );
      return;
    }

    final description = _descriptionController.text.trim();
    if (description.length < 10) {
      _snack(
        t['create_request_error_description_short'] ?? 'Describe the job.',
      );
      return;
    }

    final maxBudgetCents = _parseBudgetCents(_maxBudgetController.text);
    if (_maxBudgetController.text.trim().isNotEmpty && maxBudgetCents == null) {
      _snack(t['create_request_error_budget_invalid'] ?? 'Invalid budget.');
      return;
    }

    setState(() => _isSaving = true);
    try {
      final service = ref.read(clientRequestsServiceProvider);
      final activeBusiness = ref.read(activeBusinessProvider);

      final body = <String, dynamic>{
        'client_id': profile.id,
        'title': title,
        'description': description,
        'is_direct': false,
        if (activeBusiness != null) 'obo_business_id': activeBusiness.id,
        if ((_selectedUrgency ?? '').trim().isNotEmpty)
          'urgency': switch (_selectedUrgency) {
            'flexible' => 'low',
            'normal' => 'medium',
            'urgent' => 'high',
            _ => _selectedUrgency,
          },
        if (maxBudgetCents != null) 'budget_max_cents': maxBudgetCents,
      };

      // Build multipart files from picked images
      final multipartFiles = <http.MultipartFile>[];
      for (final xfile in _pickedFiles) {
        final bytes = await xfile.readAsBytes();
        multipartFiles.add(
          http.MultipartFile.fromBytes('files', bytes, filename: xfile.name),
        );
      }

      final bool ok;
      if (widget.request != null) {
        ok = await service.updateRequest(widget.request!.id, body);
      } else {
        final (created, _) =
            await service.createRequest(body, files: multipartFiles);
        ok = created;
      }

      if (!mounted) return;

      if (ok) {
        ref.invalidate(clientRequestsProvider);
        if (widget.inSheet) Navigator.of(context).pop();
        showAppDialog(
          context: context,
          title: t['create_request_success_title'] ?? 'Request Published',
          description:
              t['create_request_success_body'] ??
              'Your request has been posted. You will be notified when businesses send offers.',
          icon: HugeIcons.strokeRoundedCheckmarkCircle01,
          cancelText: t['ok'] ?? 'OK',
          cancelCallback: () {
            if (!mounted) return;
            if (widget.request != null) {
              context.pop();
            } else if (!widget.inSheet) {
              context.go('/client/requests');
            }
          },
        );
      } else {
        showAppDialog(
          context: context,
          title: t['create_request_error_title'] ?? 'Error',
          description:
              t['create_request_error_submit_failed'] ??
              'Could not post the job. Please try again.',
          icon: HugeIcons.strokeRoundedAlert01,
          destructive: true,
          cancelText: t['ok'] ?? 'OK',
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final translationsAsync = ref.watch(translationProvider);
    final t = translationsAsync.valueOrNull ?? const {};
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? CkBnk.bnk1
        : CkColors.neutral50;

    final bgColor = Theme.of(context).scaffoldBackgroundColor;

    final scrollView = CustomScrollView(
      slivers: [
        _buildHeader(context, t, isDark),
        SliverPadding(
          // Bottom inset clears the global Comprar/Vender/Buscar/Perfil
          // navbar so the purple submit button isn't hidden behind it.
          padding: EdgeInsets.fromLTRB(16, 0, 16, widget.inSheet ? 32 : 120),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              _SectionCard(
                label: t['create_request_section_basics'] ?? 'The basics',
                icon: HugeIcons.strokeRoundedEdit01,
                color: _kStart,
                isDark: isDark,
                cardColor: cardColor,
                children: [
                  _Field(
                    controller: _titleController,
                    label: t['create_request_label_title'] ?? 'Job title',
                    hint:
                        t['create_request_hint_title'] ??
                        'e.g. Fix my bathroom',
                    optional: true,
                    optionalLabel: t['create_request_optional'] ?? 'optional',
                    icon: HugeIcons.strokeRoundedText,
                    isDark: isDark,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 16),
                  _Field(
                    controller: _descriptionController,
                    label:
                        t['create_request_label_description'] ??
                        'Describe the job',
                    hint:
                        t['create_request_hint_description'] ??
                        'What needs to be done?',
                    icon: HugeIcons.strokeRoundedFile01,
                    isDark: isDark,
                    minLines: 4,
                    maxLines: 8,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _SectionCard(
                label: t['create_request_section_details'] ?? 'More details',
                icon: HugeIcons.strokeRoundedFilter,
                color: CkColors.info600,
                isDark: isDark,
                cardColor: cardColor,
                children: [
                  _UrgencyPicker(
                    selected: _selectedUrgency,
                    onSelect: (v) => setState(() => _selectedUrgency = v),
                    t: t,
                    isDark: isDark,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _SectionCard(
                label: t['create_request_section_budget'] ?? 'Budget',
                icon: HugeIcons.strokeRoundedMoney01,
                color: CkColors.success600,
                isDark: isDark,
                cardColor: cardColor,
                children: [
                  _Field(
                    controller: _maxBudgetController,
                    label: t['create_request_label_budget'] ?? 'Max budget',
                    hint: t['create_request_hint_budget'] ?? 'e.g. 250',
                    optional: true,
                    optionalLabel: t['create_request_optional'] ?? 'optional',
                    icon: HugeIcons.strokeRoundedCreditCard,
                    isDark: isDark,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.done,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _SectionCard(
                label: t['create_request_section_files'] ?? 'Files',
                icon: HugeIcons.strokeRoundedAttachment01,
                color: CkColors.warning600,
                isDark: isDark,
                cardColor: cardColor,
                children: [
                  _PhotoPicker(
                    isUploading: false,
                    isSaving: _isSaving,
                    count: _pickedFiles.length,
                    onTap: () => _pickImages(t),
                    t: t,
                    isDark: isDark,
                  ),
                ],
              ),
              const SizedBox(height: 28),
              _SubmitButton(
                isSaving: _isSaving,
                isUploading: false,
                onTap: () => _submit(t),
                t: t,
              ),
            ]),
          ),
        ),
      ],
    );

    if (widget.inSheet) {
      return Material(color: bgColor, child: scrollView);
    }

    return Scaffold(backgroundColor: bgColor, body: scrollView);
  }

  Widget _buildHeader(
    BuildContext context,
    Map<String, String> t,
    bool isDark,
  ) {
    final topPadding = MediaQuery.paddingOf(context).top;
    return SliverToBoxAdapter(
      child: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [_kStart, _kEnd],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: const BorderRadius.vertical(
            bottom: Radius.circular(32),
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              widget.inSheet ? 12 : (topPadding > 0 ? 12 : 20),
              20,
              28,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.inSheet)
                  Center(
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: CkColors.white54,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  )
                else ...[
                  // Back button
                  GestureDetector(
                    onTap: () =>
                        context.canPop() ? context.pop() : context.go('/'),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: CkColors.neutral0.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        HugeIcons.strokeRoundedArrowLeft01,
                        color: CkColors.neutral0,
                        size: 18,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
                // Icon badge
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: CkColors.neutral0.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(
                    HugeIcons.strokeRoundedBriefcase01,
                    color: CkColors.neutral0,
                    size: 28,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  t['create_request_title'] ?? 'Post a Job',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    color: CkColors.neutral0,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  t['create_request_subtitle'] ??
                      'Tell us what you need done and receive proposals',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 14,
                    color: CkColors.neutral0.withValues(alpha: 0.82),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Section card ─────────────────────────────────────────────────────────────
class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.label,
    required this.icon,
    required this.color,
    required this.isDark,
    required this.cardColor,
    required this.children,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool isDark;
  final Color cardColor;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.06)
              : CkColors.neutral1000.withValues(alpha: 0.06),
        ),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.08),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Section header
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: color, size: 17),
                ),
                const SizedBox(width: 10),
                Text(
                  label,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            ...children,
          ],
        ),
      ),
    );
  }
}

// ─── Text field ───────────────────────────────────────────────────────────────
class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    required this.isDark,
    this.optional = false,
    this.optionalLabel = 'optional',
    this.minLines = 1,
    this.maxLines = 1,
    this.keyboardType = TextInputType.text,
    this.textInputAction = TextInputAction.next,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData icon;
  final bool isDark;
  final bool optional;
  final String optionalLabel;
  final int minLines;
  final int maxLines;
  final TextInputType keyboardType;
  final TextInputAction textInputAction;

  @override
  Widget build(BuildContext context) {
    final borderColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.1)
        : CkColors.neutral1000.withValues(alpha: 0.1);
    final focusBorderColor = _kStart;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral900;
    final labelColor = isDark ? CkColors.white70 : CkColors.neutral600;
    final fillColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.05)
        : CkColors.neutral1000.withValues(alpha: 0.03);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: labelColor,
              ),
            ),
            if (optional) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: _kStart.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  optionalLabel,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 10,
                    color: _kStart,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          minLines: minLines,
          maxLines: maxLines,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 14,
            color: textColor,
            fontWeight: FontWeight.w400,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14,
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.3)
                  : CkColors.neutral1000.withValues(alpha: 0.3),
            ),
            prefixIcon: Icon(icon, size: 18, color: labelColor),
            filled: true,
            fillColor: fillColor,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: borderColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: focusBorderColor, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Urgency picker ───────────────────────────────────────────────────────────
class _UrgencyPicker extends StatelessWidget {
  const _UrgencyPicker({
    required this.selected,
    required this.onSelect,
    required this.t,
    required this.isDark,
  });

  final String? selected;
  final ValueChanged<String?> onSelect;
  final Map<String, String> t;
  final bool isDark;

  static const _options = [
    ('flexible', HugeIcons.strokeRoundedTime01, CkColors.success600),
    ('normal', HugeIcons.strokeRoundedTime01, CkColors.info600),
    ('urgent', HugeIcons.strokeRoundedFlash, CkColors.error600),
  ];

  @override
  Widget build(BuildContext context) {
    final labelColor = isDark ? CkColors.white70 : CkColors.neutral600;

    String labelFor(String key) {
      switch (key) {
        case 'flexible':
          return t['create_request_urgency_flexible'] ?? 'Flexible';
        case 'normal':
          return t['create_request_urgency_normal'] ?? 'Normal';
        case 'urgent':
          return t['create_request_urgency_urgent'] ?? 'Urgent';
        default:
          return key;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              t['create_request_label_urgency'] ?? 'Urgency',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: labelColor,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: _kStart.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                t['create_request_optional'] ?? 'optional',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 10,
                  color: _kStart,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: _options.map((opt) {
            final (value, icon, color) = opt;
            final isSelected = selected == value;
            return Expanded(
              child: GestureDetector(
                onTap: () => onSelect(isSelected ? null : value),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  margin: EdgeInsets.only(right: opt != _options.last ? 8 : 0),
                  padding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? color.withValues(alpha: 0.12)
                        : (isDark
                              ? CkColors.neutral0.withValues(alpha: 0.05)
                              : CkColors.neutral1000.withValues(alpha: 0.03)),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isSelected
                          ? color
                          : (isDark
                                ? CkColors.neutral0.withValues(alpha: 0.1)
                                : CkColors.neutral1000.withValues(alpha: 0.1)),
                      width: isSelected ? 1.5 : 1,
                    ),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        icon,
                        size: 20,
                        color: isSelected ? color : labelColor,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        labelFor(value),
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 11,
                          fontWeight: isSelected
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: isSelected ? color : labelColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

// ─── Photo picker button ──────────────────────────────────────────────────────
class _PhotoPicker extends StatelessWidget {
  const _PhotoPicker({
    required this.isUploading,
    required this.isSaving,
    required this.count,
    required this.onTap,
    required this.t,
    required this.isDark,
  });

  final bool isUploading;
  final bool isSaving;
  final int count;
  final VoidCallback onTap;
  final Map<String, String> t;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final label = count == 0
        ? (t['create_request_add_photos'] ?? 'Add photos')
        : (t['create_request_photos_attached'] ?? '{n} photo(s) attached')
              .replaceAll('{n}', '$count');

    final disabled = isUploading || isSaving;
    final color = CkColors.success600;

    return GestureDetector(
      onTap: disabled ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 18),
        decoration: BoxDecoration(
          color: count > 0
              ? color.withValues(alpha: 0.08)
              : (isDark
                    ? CkColors.neutral0.withValues(alpha: 0.05)
                    : CkColors.neutral1000.withValues(alpha: 0.03)),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: count > 0
                ? color
                : (isDark
                      ? CkColors.white12
                      : CkColors.black12),
            style: BorderStyle.solid,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isUploading)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              Icon(
                count > 0
                    ? HugeIcons.strokeRoundedCheckmarkCircle01
                    : HugeIcons.strokeRoundedImageAdd01,
                size: 20,
                color: count > 0
                    ? color
                    : (isDark ? CkColors.white60 : CkColors.black38),
              ),
            const SizedBox(width: 10),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: count > 0
                    ? color
                    : (isDark ? CkColors.white60 : CkColors.black45),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Submit button ────────────────────────────────────────────────────────────
class _SubmitButton extends StatelessWidget {
  const _SubmitButton({
    required this.isSaving,
    required this.isUploading,
    required this.onTap,
    required this.t,
  });

  final bool isSaving;
  final bool isUploading;
  final VoidCallback onTap;
  final Map<String, String> t;

  @override
  Widget build(BuildContext context) {
    final disabled = isSaving || isUploading;
    final label = isSaving
        ? (t['create_request_submitting'] ?? 'Posting...')
        : (t['create_request_submit'] ?? 'Post Job');

    return GestureDetector(
      onTap: disabled ? null : onTap,
      child: AnimatedOpacity(
        opacity: disabled ? 0.6 : 1.0,
        duration: const Duration(milliseconds: 200),
        child: Container(
          height: 56,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [_kStart, _kEnd],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: _kStart.withValues(alpha: 0.35),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Center(
            child: isSaving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: CkColors.neutral0,
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        HugeIcons.strokeRoundedRocket01,
                        color: CkColors.neutral0,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        label,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: CkColors.neutral0,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
