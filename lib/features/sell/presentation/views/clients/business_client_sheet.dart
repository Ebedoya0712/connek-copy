import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/business_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessClientSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic>? clientToEdit;

  const BusinessClientSheet({super.key, this.clientToEdit});

  @override
  ConsumerState<BusinessClientSheet> createState() =>
      _BusinessClientSheetState();
}

class _BusinessClientSheetState extends ConsumerState<BusinessClientSheet> {
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _notesController = TextEditingController();
  bool _isLoading = false;

  bool get _isEdit => widget.clientToEdit != null;
  bool get _isRegisteredUser {
    final uid = widget.clientToEdit?['user_id'];
    return uid != null && uid.toString().isNotEmpty;
  }

  @override
  void initState() {
    super.initState();
    if (_isEdit) {
      final c = widget.clientToEdit!;
      _firstNameController.text = c['first_name']?.toString() ?? '';
      _lastNameController.text = c['last_name']?.toString() ?? '';
      _emailController.text = c['email']?.toString() ?? '';
      _phoneController.text = c['phone']?.toString() ?? '';
      _notesController.text = c['greg_summary']?.toString() ?? '';
    }
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final fillColor = isDark ? CkBnk.bnk1 : CkColors.neutral100;

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        top: 8,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle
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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _CircleButton(
                icon: HugeIcons.strokeRoundedCancel01,
                onTap: () => Navigator.pop(context),
                isDark: isDark,
              ),
              Column(
                children: [
                  Text(
                    _isEdit ? 'Cliente' : 'Nuevo Cliente',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: textColor,
                    ),
                  ),
                  if (_isRegisteredUser) ...[
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: CkColors.primary500.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(HugeIcons.strokeRoundedCheckmarkBadge01, size: 11, color: CkColors.primary500),
                          const SizedBox(width: 4),
                          Text(
                            'Usuario Registrado',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: CkColors.primary500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              _CircleButton(
                icon: HugeIcons.strokeRoundedCheckmarkCircle01,
                onTap: _isLoading ? null : _saveClient,
                isDark: isDark,
                color: CkColors.primary500,
                iconColor: CkColors.neutral0,
              ),
            ],
          ),
          const SizedBox(height: 24),

          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // If registered user, show read-only info banner
                  if (_isRegisteredUser) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: CkColors.primary500.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: CkColors.primary500.withValues(alpha: 0.15),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(HugeIcons.strokeRoundedInformationCircle, size: 15, color: CkColors.primary500),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Este cliente tiene una cuenta activa en Connek. Los datos personales son gestionados por el usuario.',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 12,
                                color: CkColors.primary500,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  _Label('Nombre *', textColor),
                  _Field(
                    controller: _firstNameController,
                    hint: 'Ej: Juan',
                    fillColor: fillColor,
                    textColor: textColor,
                    readOnly: _isRegisteredUser,
                  ),
                  const SizedBox(height: 14),

                  _Label('Apellido', textColor),
                  _Field(
                    controller: _lastNameController,
                    hint: 'Ej: Pérez',
                    fillColor: fillColor,
                    textColor: textColor,
                    readOnly: _isRegisteredUser,
                  ),
                  const SizedBox(height: 14),

                  _Label('Email', textColor),
                  _Field(
                    controller: _emailController,
                    hint: 'Ej: juan@example.com',
                    fillColor: fillColor,
                    textColor: textColor,
                    keyboardType: TextInputType.emailAddress,
                    readOnly: _isRegisteredUser,
                    helperText: !_isEdit ? 'Si el email pertenece a un usuario, se vinculará automáticamente.' : null,
                  ),
                  const SizedBox(height: 14),

                  _Label('Teléfono', textColor),
                  _Field(
                    controller: _phoneController,
                    hint: 'Ej: +52 555 555 5555',
                    fillColor: fillColor,
                    textColor: textColor,
                    keyboardType: TextInputType.phone,
                    readOnly: _isRegisteredUser,
                  ),
                  const SizedBox(height: 14),

                  _Label('Notas internas', textColor),
                  _Field(
                    controller: _notesController,
                    hint: 'Notas sobre este cliente...',
                    fillColor: fillColor,
                    textColor: textColor,
                    maxLines: 3,
                  ),
                  const SizedBox(height: 28),

                  if (_isEdit) ...[
                    SizedBox(
                      width: double.infinity,
                      child: TextButton.icon(
                        onPressed: _isLoading ? null : _deleteClient,
                        icon: const Icon(HugeIcons.strokeRoundedLink01, color: CkColors.error500, size: 18),
                        label: const Text('Desvincular Cliente', style: TextStyle(color: CkColors.error500)),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          backgroundColor: CkColors.error500.withValues(alpha: 0.05),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _saveClient() async {
    final firstName = _firstNameController.text.trim();
    if (firstName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El nombre es requerido')),
      );
      return;
    }

    setState(() => _isLoading = true);

    final repo = ref.read(businessRepositoryProvider);
    final businessData = ref.read(businessProvider).value;

    if (businessData?.businessProfile == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }
    final businessId = businessData!.businessProfile!['id'];

    bool success = false;

    if (_isEdit) {
      final id = widget.clientToEdit!['business_client_id'] ?? widget.clientToEdit!['id'];
      final payload = <String, dynamic>{
        'first_name': firstName,
        'last_name': _lastNameController.text.trim(),
        'email': _emailController.text.trim(),
        'phone': _phoneController.text.trim(),
        'greg_summary': _notesController.text.trim(),
      };
      final result = await repo.updateBusinessClient(id as int, payload);
      success = result != null;
    } else {
      final payload = <String, dynamic>{
        'first_name': firstName,
        'last_name': _lastNameController.text.trim(),
        'email': _emailController.text.trim(),
        'phone': _phoneController.text.trim(),
        'business_id': businessId,
        'notes': _notesController.text.trim(),
      };
      final res = await repo.createBusinessClient(payload);
      success = res != null;
    }

    if (mounted) {
      setState(() => _isLoading = false);
      if (success) {
        ref.invalidate(businessProvider);
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_isEdit ? 'Cliente actualizado' : 'Cliente agregado')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error guardando cliente')),
        );
      }
    }
  }

  Future<void> _deleteClient() async {
    if (!_isEdit) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Desvincular cliente'),
        content: const Text(
          '¿Deseas desvincular este cliente de tu negocio? El cliente no será eliminado del sistema.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Desvincular', style: TextStyle(color: CkColors.error500)),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    setState(() => _isLoading = true);
    final repo = ref.read(businessRepositoryProvider);
    final id = widget.clientToEdit!['business_client_id'] ?? widget.clientToEdit!['id'];
    final success = await repo.deleteBusinessClient(id as int);

    if (mounted) {
      setState(() => _isLoading = false);
      if (success) {
        ref.invalidate(businessProvider);
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cliente desvinculado')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error desvinculando cliente')),
        );
      }
    }
  }
}

// ─── Helpers ─────────────────────────────────────────────────────────────────

class _Label extends StatelessWidget {
  final String text;
  final Color color;
  const _Label(this.text, this.color);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w600, color: color),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final Color fillColor;
  final Color textColor;
  final TextInputType? keyboardType;
  final int maxLines;
  final bool readOnly;
  final String? helperText;

  const _Field({
    required this.controller,
    required this.hint,
    required this.fillColor,
    required this.textColor,
    this.keyboardType,
    this.maxLines = 1,
    this.readOnly = false,
    this.helperText,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          maxLines: maxLines,
          readOnly: readOnly,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            color: readOnly ? textColor.withValues(alpha: 0.5) : textColor,
            fontSize: 14,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: readOnly ? fillColor.withValues(alpha: 0.5) : fillColor,
            hintText: hint,
            hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral400, fontSize: 14),
            contentPadding: const EdgeInsets.all(14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        if (helperText != null)
          Padding(
            padding: const EdgeInsets.only(top: 5, left: 2),
            child: Text(
              helperText!,
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: CkColors.neutral500),
            ),
          ),
      ],
    );
  }
}

class _CircleButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final bool isDark;
  final Color? color;
  final Color? iconColor;

  const _CircleButton({
    required this.icon,
    required this.onTap,
    required this.isDark,
    this.color,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: 40,
        height: 40,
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
}
