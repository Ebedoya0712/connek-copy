import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/locale_provider.dart';
import '../providers/business_provider.dart';
import '../../../leads/models/lead_model.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:connek_frontend/core/ui/componentes/form/inputs.dart';
import 'package:connek_frontend/core/ui/componentes/layout/buttons.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';
import 'package:connek_frontend/core/ui/animations/animations.dart';

class BusinessProposalSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic>? quoteToEdit;
  final Lead? prefilledLead;

  const BusinessProposalSheet({
    super.key,
    this.quoteToEdit,
    this.prefilledLead,
  });

  @override
  ConsumerState<BusinessProposalSheet> createState() =>
      _BusinessProposalSheetState();
}

class _BusinessProposalSheetState extends ConsumerState<BusinessProposalSheet> {
  final _formKey = GlobalKey<FormState>();

  // Form Fields
  final _amountController = TextEditingController();
  final _descController = TextEditingController();
  DateTime? _selectedDate;

  // Selection
  Lead? _selectedLead;
  Map<String, dynamic>? _selectedService;

  @override
  void initState() {
    super.initState();
    if (widget.quoteToEdit != null) {
      final q = widget.quoteToEdit!;
      final amountCents = q['amountCents'] ?? 0;
      _amountController.text = (amountCents / 100).toStringAsFixed(2);
      _descController.text = q['description'] ?? '';

      if (q['expiring'] != null) {
        _selectedDate = DateTime.tryParse(q['expiring']);
      }
    } else if (widget.prefilledLead != null) {
      // Prefill Logic
      _selectedLead = widget.prefilledLead;
      // Note: We can triggers _selectedService logic after build or here if we have access to services.
      // But services come from provider in build.
      // So we handle auto-selection in build or listener if we want it perfect.
      // For simplicity, we just set _selectedLead and let user confirm details,
      // or we can try to find service in build if _selectedService is null.
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};

    final shad = ShadTheme.of(context);
    final backgroundColor = shad.colorScheme.card;
    final textColor = shad.colorScheme.foreground;

    final businessData = ref.watch(businessProvider).value;
    final leads = businessData?.recentLeads ?? [];
    final services = businessData?.services ?? [];

    // Ensure _selectedLead points to an instance in the leads list (identity match)
    if (_selectedLead != null && leads.isNotEmpty) {
      final match = leads.where((l) => l.id == _selectedLead!.id).firstOrNull;
      if (match != null) {
        _selectedLead = match;
      }
    }

    // Build the final dropdown items — include prefilled lead if not in list
    final dropdownLeads = List<Lead>.from(leads);
    if (_selectedLead != null &&
        !dropdownLeads.any((l) => l.id == _selectedLead!.id)) {
      dropdownLeads.insert(0, _selectedLead!);
    }

    // Auto-select Service logic if prefilled
    if (_selectedLead != null &&
        _selectedService == null &&
        services.isNotEmpty) {
      if (_selectedLead!.serviceId > 0) {
        try {
          _selectedService = services.firstWhere(
            (s) => s['id'] == _selectedLead!.serviceId,
          );
          // Auto-fill defaults
          if (_selectedService != null) {
            final price = _selectedService!['price_cents'] ?? 0;
            if (price > 0 && _amountController.text.isEmpty) {
              _amountController.text = (price / 100).toStringAsFixed(2);
            }
            if (_descController.text.isEmpty) {
              _descController.text =
                  "Propuesta para ${_selectedService!['name']}";
            }
          }
        } catch (_) {}
      }
    }

    // Filter leads that don't have a proposal sent?
    // Or just show all. For now show all.

    // If Editing, we can't change Lead, so no dropdown needed for Lead.
    final isEditing = widget.quoteToEdit != null;

    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        top: 8,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Form(
        key: _formKey,
        child: CkPageEntry(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle Bar
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: CkColors.neutral300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Header
            Row(
              children: [
                AppButton.ghost(
                  text: '',
                  icon: HugeIcons.strokeRoundedCancel01,
                  onPressed: () => Navigator.pop(context),
                ),
                const Spacer(),
                Text(
                  isEditing
                      ? (t['proposal_edit_title'] ?? 'Editar Propuesta')
                      : (t['proposal_new_title'] ?? 'Nueva Propuesta'),
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                ),
                const Spacer(),
                AppButton.primary(
                  text: '',
                  icon: HugeIcons.strokeRoundedCheckmarkCircle01,
                  onPressed: _saveProposal,
                ),
              ],
            ),
            const SizedBox(height: 24),

            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!isEditing) ...[
                      // Select Lead
                      _buildLabel(
                        t['proposal_select_lead_label'] ??
                            'Seleccionar Cliente (Lead)',
                        context,
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: shad.colorScheme.input,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: shad.colorScheme.border),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<Lead>(
                            value: _selectedLead,
                            hint: Text(
                              t['proposal_select_lead_hint'] ??
                                  'Seleccione un lead',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                color: shad.colorScheme.mutedForeground,
                              ),
                            ),
                            isExpanded: true,
                            dropdownColor: backgroundColor,
                            icon: Icon(
                              HugeIcons.strokeRoundedArrowDown01,
                              color: textColor,
                            ),
                            style: TextStyle(fontFamily: 'GoogleSansFlex', color: textColor),
                            items: dropdownLeads.map((lead) {
                              return DropdownMenuItem<Lead>(
                                value: lead,
                                child: Text(
                                  '${lead.clientFirstName} ${lead.clientLastName} - ${lead.requestDescription}', // Assuming description is short enough
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            }).toList(),
                            onChanged: (val) {
                              setState(() {
                                _selectedLead = val;
                                // Try to auto-select service
                                if (val != null && val.serviceId > 0) {
                                  try {
                                    _selectedService = services.firstWhere(
                                      (s) => s['id'] == val.serviceId,
                                    );
                                    // Auto-fill price if available
                                    if (_selectedService != null) {
                                      final price =
                                          _selectedService!['price_cents'] ?? 0;
                                      if (price > 0 &&
                                          _amountController.text.isEmpty) {
                                        _amountController.text = (price / 100)
                                            .toStringAsFixed(2);
                                      }
                                      if (_descController.text.isEmpty) {
                                        _descController.text =
                                            "Propuesta para ${_selectedService!['name']}";
                                      }
                                    }
                                  } catch (e) {
                                    // Service not found in list
                                  }
                                }
                              });
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Select Service (Visible if not auto-selected or user wants to change?)
                      // For now allow changing it
                      _buildLabel(
                        t['proposal_service_label'] ?? 'Servicio',
                        context,
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: shad.colorScheme.input,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: shad.colorScheme.border),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<Map<String, dynamic>>(
                            value: _selectedService,
                            hint: Text(
                              t['proposal_select_service_hint'] ??
                                  'Seleccione un servicio',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                color: shad.colorScheme.mutedForeground,
                              ),
                            ),
                            isExpanded: true,
                            dropdownColor: backgroundColor,
                            icon: Icon(
                              HugeIcons.strokeRoundedArrowDown01,
                              color: textColor,
                            ),
                            style: TextStyle(fontFamily: 'GoogleSansFlex', color: textColor),
                            items: services.map((s) {
                              return DropdownMenuItem<Map<String, dynamic>>(
                                value: s,
                                child: Text(s['name'] ?? 'Servicio'),
                              );
                            }).toList(),
                            onChanged: (val) {
                              setState(() {
                                _selectedService = val;
                                // Auto-fill
                                if (val != null) {
                                  final price = val['price_cents'] ?? 0;
                                  if (price > 0 &&
                                      _amountController.text.isEmpty) {
                                    _amountController.text = (price / 100)
                                        .toStringAsFixed(2);
                                  }
                                  if (_descController.text.isEmpty) {
                                    _descController.text =
                                        "Propuesta para ${val['name']}";
                                  }
                                }
                              });
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Amount
                    _buildLabel(
                      t['proposal_amount_label'] ?? 'Monto (\$)',
                      context,
                    ),
                    AppInput.text(
                      controller: _amountController,
                      placeholder: '0.00',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Description
                    _buildLabel(
                      t['proposal_description_label'] ?? 'Descripción',
                      context,
                    ),
                    AppInput.area(
                      controller: _descController,
                      placeholder:
                          t['proposal_description_hint'] ??
                          'Detalles de la propuesta...',
                      minLines: 3,
                      maxLines: 6,
                    ),
                    const SizedBox(height: 16),

                    // Expiration Date
                    _buildLabel(
                      t['proposal_expiration_label'] ?? 'Fecha de Expiración',
                      context,
                    ),
                    GestureDetector(
                      onTap: () async {
                        final now = DateTime.now();
                        final result = await showDatePicker(
                          context: context,
                          initialDate:
                              _selectedDate ?? now.add(const Duration(days: 7)),
                          firstDate: now,
                          lastDate: now.add(const Duration(days: 365)),
                        );
                        if (result != null) {
                          setState(() => _selectedDate = result);
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: shad.colorScheme.input,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: shad.colorScheme.border),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _selectedDate != null
                                  ? DateFormat(
                                      'dd MMM yyyy',
                                    ).format(_selectedDate!)
                                  : (t['proposal_select_date'] ??
                                        'Seleccionar fecha'),
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                color: _selectedDate != null
                                    ? textColor
                                    : shad.colorScheme.mutedForeground,
                              ),
                            ),
                            Icon(
                              HugeIcons.strokeRoundedCalendar01,
                              color: textColor,
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _buildLabel(String text, BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: Theme.of(context).brightness == Brightness.dark
              ? CkColors.neutral0
              : CkColors.neutral800,
        ),
      ),
    );
  }

  // ignore: unused_element
  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    required Color fillColor,
    required Color textColor,
    int maxLines = 1,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboardType,
      style: TextStyle(fontFamily: 'GoogleSansFlex', color: textColor),
      decoration: InputDecoration(
        filled: true,
        fillColor: fillColor,
        hintText: hint,
        hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500),
        contentPadding: const EdgeInsets.all(16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  // ignore: unused_element
  Widget _buildCircleButton({
    required IconData icon,
    required VoidCallback onTap,
    required bool isDark,
    Color? color,
    Color? iconColor,
    double size = 40,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(size / 2),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color ?? (isDark ? CkColors.white10 : CkColors.neutral200),
          shape: BoxShape.circle,
        ),
        child: Icon(
          icon,
          size: 20,
          color: iconColor ?? (isDark ? CkColors.neutral0 : CkColors.black87),
        ),
      ),
    );
  }

  Future<void> _saveProposal() async {
    if (!_formKey.currentState!.validate()) return;

    final t = ref.read(translationProvider).value ?? {};

    // Parse Amount
    final amountDouble = double.tryParse(_amountController.text) ?? 0.0;
    final amountCents = (amountDouble * 100).toInt();

    final payload = {
      'amountCents': amountCents,
      'description': _descController.text.trim(),
    };

    if (_selectedDate != null) {
      payload['expiring'] = _selectedDate!.toIso8601String();
    }

    final notifier = ref.read(businessProvider.notifier);
    bool success = false;

    if (widget.quoteToEdit != null) {
      // Edit
      final quoteId = widget.quoteToEdit!['id'];
      final res = await notifier.updateQuote(quoteId, payload);
      success = res != null;
    } else {
      // Create
      if (_selectedLead == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t['proposal_error_select_lead'] ??
                  'Por favor seleccione un cliente/lead',
            ),
          ),
        );
        return;
      }
      payload['lead_id'] = _selectedLead!.id;
      if (_selectedService != null) {
        payload['service_id'] = _selectedService!['id'];
      }

      final res = await notifier.createQuote(payload);
      success = res != null;
    }

    if (mounted) {
      if (success) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.quoteToEdit != null
                  ? (t['proposal_updated_success'] ?? 'Propuesta actualizada')
                  : (t['proposal_created_success'] ?? 'Propuesta creada'),
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t['proposal_save_error'] ?? 'Error al guardar la propuesta',
            ),
          ),
        );
      }
    }
  }
}
