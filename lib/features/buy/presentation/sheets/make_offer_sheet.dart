import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_tokens.dart';
import '../../../../core/theme/locale_provider.dart';
import '../../../../features/auth/providers/accounts_provider.dart';
import '../../../../core/ui/componentes/widgets/app_dialog.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import '../../../search/models/job_request_search_item.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';
import 'package:connek_frontend/core/ui/animations/animations.dart';

// ─── Gradient palette ───────────────────────────────────────────────────────
const _kStart = CkColors.primary500;
const _kEnd = CkColors.secondary500;

class MakeOfferSheet extends ConsumerStatefulWidget {
  final JobRequestSearchItem job;

  const MakeOfferSheet({super.key, required this.job});

  @override
  ConsumerState<MakeOfferSheet> createState() => _MakeOfferSheetState();
}

class _MakeOfferSheetState extends ConsumerState<MakeOfferSheet> {
  final _amountController = TextEditingController();
  final _descController = TextEditingController();
  DateTime? _expirationDate;
  Map<String, dynamic>? _selectedService;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    if (widget.job.budgetMaxCents != null) {
      _amountController.text =
          (widget.job.budgetMaxCents! / 100).toStringAsFixed(2);
    }
    _expirationDate = DateTime.now().add(const Duration(days: 7));
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final t = ref.watch(translationProvider).valueOrNull ?? const {};
    final businessData = ref.watch(businessProvider).value;
    final services = businessData?.services ?? [];
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    final bgColor = Theme.of(context).scaffoldBackgroundColor;
    final cardColor = isDark ? CkBnk.bnk2 : CkColors.neutral0;
    final jobTitle =
        widget.job.title.trim().isEmpty ? 'Job' : widget.job.title.trim();
    final clientName = widget.job.displayName;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.92,
      ),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: CkPageEntry(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Drag handle ──
          const SizedBox(height: 10),
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.15)
                    : CkColors.black12,
                borderRadius: BorderRadius.circular(100),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // ── Header ──
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: isDark
                          ? CkColors.neutral0.withValues(alpha: 0.06)
                          : CkColors.neutral1000.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      HugeIcons.strokeRoundedCancel01,
                      size: 20,
                      color: isDark ? CkColors.white70 : CkColors.black54,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t['offer_sheet_title'] ?? 'Make an Offer',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: isDark ? CkColors.neutral0 : CkColors.neutral800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        jobTitle,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 13,
                          color: isDark ? CkColors.white54 : CkColors.black45,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // ── Form body ──
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                bottom: bottom > 0 ? bottom + 16 : 32,
              ),
              child: Column(
                children: [
                  // ── Job context card ──
                  _SectionCard(
                    label: t['offer_sheet_for'] ?? 'For',
                    icon: HugeIcons.strokeRoundedUser,
                    color: CkColors.info500,
                    isDark: isDark,
                    cardColor: cardColor,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: CkColors.info500.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              widget.job.isOnBehalfOfBusiness
                                  ? HugeIcons.strokeRoundedStore01
                                  : HugeIcons.strokeRoundedUser,
                              size: 20,
                              color: CkColors.info500,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  clientName,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? CkColors.neutral0
                                        : CkColors.neutral800,
                                  ),
                                ),
                                if (widget.job.budgetMaxCents != null)
                                  Text(
                                    '${t['offer_sheet_client_budget'] ?? 'Budget'}: ${_budgetLabel(widget.job.budgetMinCents, widget.job.budgetMaxCents)}',
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: 12,
                                      color: isDark
                                          ? CkColors.white38
                                          : CkColors.black38,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // ── Offer details ──
                  _SectionCard(
                    label: t['offer_sheet_details'] ?? 'Your offer',
                    icon: HugeIcons.strokeRoundedMoney01,
                    color: CkColors.success600,
                    isDark: isDark,
                    cardColor: cardColor,
                    children: [
                      // Service selector
                      if (services.isNotEmpty) ...[
                        _FieldLabel(
                          label: t['proposal_service_label'] ?? 'Service',
                          isDark: isDark,
                        ),
                        const SizedBox(height: 8),
                        _buildDropdown(services, isDark),
                        const SizedBox(height: 16),
                      ],
                      // Amount
                      _FieldLabel(
                        label: t['proposal_amount_label'] ?? 'Amount',
                        isDark: isDark,
                      ),
                      const SizedBox(height: 8),
                      _buildAmountField(isDark),
                      const SizedBox(height: 16),
                      // Description
                      _FieldLabel(
                        label: t['proposal_description_label'] ?? 'Description',
                        isDark: isDark,
                      ),
                      const SizedBox(height: 8),
                      _buildDescField(isDark),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // ── Expiration ──
                  _SectionCard(
                    label:
                        t['proposal_expiration_label'] ?? 'Valid until',
                    icon: HugeIcons.strokeRoundedCalendar01,
                    color: CkColors.warning600,
                    isDark: isDark,
                    cardColor: cardColor,
                    children: [
                      GestureDetector(
                        onTap: _pickDate,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? CkColors.neutral0.withValues(alpha: 0.05)
                                : CkColors.neutral1000.withValues(alpha: 0.03),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isDark
                                  ? CkColors.neutral0.withValues(alpha: 0.1)
                                  : CkColors.neutral1000.withValues(alpha: 0.1),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                HugeIcons.strokeRoundedCalendar01,
                                size: 18,
                                color: isDark ? CkColors.white54 : CkColors.black45,
                              ),
                              const SizedBox(width: 12),
                              Text(
                                _expirationDate != null
                                    ? _formatDate(_expirationDate!)
                                    : (t['proposal_select_date'] ??
                                        'Select date'),
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 14,
                                  fontWeight: _expirationDate != null
                                      ? FontWeight.w500
                                      : FontWeight.w400,
                                  color: _expirationDate != null
                                      ? (isDark
                                          ? CkColors.neutral0
                                          : CkColors.neutral800)
                                      : (isDark
                                          ? CkColors.white38
                                          : CkColors.black38),
                                ),
                              ),
                              const Spacer(),
                              Icon(
                                HugeIcons.strokeRoundedArrowRight01,
                                size: 18,
                                color: isDark ? CkColors.white24 : CkColors.black26,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 28),

                  // ── Submit button ──
                  _buildSubmitButton(t),
                ],
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }

  // ── Field builders ──

  Widget _buildAmountField(bool isDark) {
    final borderColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.1)
        : CkColors.neutral1000.withValues(alpha: 0.1);
    final fillColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.05)
        : CkColors.neutral1000.withValues(alpha: 0.03);
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral900;

    return TextField(
      controller: _amountController,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      style: TextStyle(fontFamily: 'GoogleSansFlex', 
        fontSize: 14,
        color: textColor,
      ),
      decoration: InputDecoration(
        hintText: '0.00',
        hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 14,
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.3)
              : CkColors.neutral1000.withValues(alpha: 0.3),
        ),
        prefixIcon: Icon(
          HugeIcons.strokeRoundedCreditCard,
          size: 18,
          color: isDark ? CkColors.white54 : CkColors.black45,
        ),
        prefixText: '\$ ',
        prefixStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: _kStart,
        ),
        filled: true,
        fillColor: fillColor,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _kStart, width: 1.5),
        ),
      ),
    );
  }

  Widget _buildDescField(bool isDark) {
    final borderColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.1)
        : CkColors.neutral1000.withValues(alpha: 0.1);
    final fillColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.05)
        : CkColors.neutral1000.withValues(alpha: 0.03);
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral900;

    return TextField(
      controller: _descController,
      minLines: 3,
      maxLines: 6,
      keyboardType: TextInputType.multiline,
      textInputAction: TextInputAction.newline,
      style: TextStyle(fontFamily: 'GoogleSansFlex', 
        fontSize: 14,
        color: textColor,
        height: 1.6,
      ),
      decoration: InputDecoration(
        hintText: 'Describe your offer, deliverables, timeline...',
        hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 14,
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.3)
              : CkColors.neutral1000.withValues(alpha: 0.3),
        ),
        prefixIcon: Padding(
          padding: const EdgeInsets.only(bottom: 60),
          child: Icon(
            HugeIcons.strokeRoundedNote01,
            size: 18,
            color: isDark ? CkColors.white54 : CkColors.black45,
          ),
        ),
        filled: true,
        fillColor: fillColor,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _kStart, width: 1.5),
        ),
      ),
    );
  }

  Widget _buildDropdown(
      List<Map<String, dynamic>> services, bool isDark) {
    final borderColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.1)
        : CkColors.neutral1000.withValues(alpha: 0.1);
    final fillColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.05)
        : CkColors.neutral1000.withValues(alpha: 0.03);
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral900;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: fillColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<Map<String, dynamic>>(
          value: _selectedService,
          hint: Text(
            'Select a service',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.3)
                  : CkColors.neutral1000.withValues(alpha: 0.3),
              fontSize: 14,
            ),
          ),
          isExpanded: true,
          dropdownColor:
              isDark ? CkBnk.bnk2 : CkColors.neutral0,
          icon: Icon(
            HugeIcons.strokeRoundedArrowDown01,
            size: 18,
            color: isDark ? CkColors.white38 : CkColors.black38,
          ),
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: textColor),
          items: services.map((s) {
            return DropdownMenuItem<Map<String, dynamic>>(
              value: s,
              child: Text(
                s['name'] ?? 'Service',
                overflow: TextOverflow.ellipsis,
              ),
            );
          }).toList(),
          onChanged: (val) {
            setState(() {
              _selectedService = val;
              if (val != null) {
                final price = val['price_cents'] ?? 0;
                if (price > 0 && _amountController.text.isEmpty) {
                  _amountController.text =
                      (price / 100).toStringAsFixed(2);
                }
              }
            });
          },
        ),
      ),
    );
  }

  Widget _buildSubmitButton(Map<String, dynamic> t) {
    return GestureDetector(
      onTap: _isSaving ? null : _submitOffer,
      child: AnimatedOpacity(
        opacity: _isSaving ? 0.6 : 1.0,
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
            child: _isSaving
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
                        HugeIcons.strokeRoundedSent,
                        color: CkColors.neutral0,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        t['offer_sheet_submit'] ?? 'Send Offer',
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

  // ── Actions ──

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final result = await showDatePicker(
      context: context,
      initialDate: _expirationDate ?? now.add(const Duration(days: 7)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (result != null) {
      setState(() => _expirationDate = result);
    }
  }

  Future<void> _submitOffer() async {
    final t = ref.read(translationProvider).value ?? {};
    final amountDouble = double.tryParse(_amountController.text) ?? 0.0;

    if (amountDouble <= 0) {
      _showError(
          t['offer_sheet_error_amount'] ?? 'Please enter a valid amount');
      return;
    }

    if (_descController.text.trim().isEmpty) {
      _showError(
          t['offer_sheet_error_description'] ?? 'Please add a description');
      return;
    }

    setState(() => _isSaving = true);

    final activeBusiness = ref.read(activeBusinessProvider);
    if (activeBusiness == null) {
      setState(() => _isSaving = false);
      if (!mounted) return;
      showAppDialog(
        context: context,
        title: t['offer_no_business_title'] ?? 'Business Required',
        description: t['offer_no_business_desc'] ??
            'You need an active business account to make an offer.',
        icon: HugeIcons.strokeRoundedStore01,
      );
      return;
    }

    final amountCents = (amountDouble * 100).toInt();
    final payload = <String, dynamic>{
      'request_id': widget.job.id,
      'amountCents': amountCents,
      'description': _descController.text.trim(),
      'service_id': _selectedService?['id'] ?? 0,
      if (_expirationDate != null)
        'expiring': _expirationDate!.toIso8601String(),
    };

    final notifier = ref.read(businessProvider.notifier);
    final result = await notifier.createQuote(payload);

    if (!mounted) return;
    setState(() => _isSaving = false);

    if (result != null) {
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(HugeIcons.strokeRoundedCheckmarkCircle01,
                  color: CkColors.neutral0, size: 20),
              const SizedBox(width: 10),
              Text(t['offer_sheet_success'] ?? 'Offer sent successfully'),
            ],
          ),
          backgroundColor: CkColors.success600,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          margin: const EdgeInsets.all(16),
        ),
      );
    } else {
      _showError(t['offer_sheet_error_generic'] ?? 'Failed to send offer');
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(HugeIcons.strokeRoundedAlert01,
                color: CkColors.neutral0, size: 20),
            const SizedBox(width: 10),
            Flexible(child: Text(message)),
          ],
        ),
        backgroundColor: CkColors.error500,
        behavior: SnackBarBehavior.floating,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  String _budgetLabel(int? minCents, int? maxCents) {
    String money(int cents) => '\$${(cents / 100).toStringAsFixed(0)}';
    if (minCents == null && maxCents == null) return 'N/A';
    if (minCents != null && maxCents != null) {
      return '${money(minCents)} – ${money(maxCents)}';
    }
    if (maxCents != null) return 'Max: ${money(maxCents)}';
    return 'Min: ${money(minCents!)}';
  }

  String _formatDate(DateTime date) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// PRIVATE COMPONENTS — matching create_request_page.dart design
// ═══════════════════════════════════════════════════════════════════════════════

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

class _FieldLabel extends StatelessWidget {
  const _FieldLabel({required this.label, required this.isDark});

  final String label;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(fontFamily: 'GoogleSansFlex', 
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: isDark ? CkColors.white70 : CkColors.neutral600,
      ),
    );
  }
}
