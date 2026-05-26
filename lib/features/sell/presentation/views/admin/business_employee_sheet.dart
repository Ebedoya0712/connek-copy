import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/business_provider.dart';
import '../../../../../core/theme/locale_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessEmployeeSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic>? employeeToEdit;

  const BusinessEmployeeSheet({super.key, this.employeeToEdit});

  @override
  ConsumerState<BusinessEmployeeSheet> createState() =>
      _BusinessEmployeeSheetState();
}

class _BusinessEmployeeSheetState extends ConsumerState<BusinessEmployeeSheet> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _customCategoryController = TextEditingController();
  final _imageController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _hourlyRateController = TextEditingController();
  final _scheduleController = TextEditingController();
  final _passwordController = TextEditingController();

  String _selectedCategory = 'Vendedor';
  bool _isActive = true;

  // Auth provisioning for the employee user
  String _authMode = 'invite'; // invite | password | none

  final List<String> _categories = [
    'Gerente',
    'Vendedor',
    'Técnico',
    'Limpieza',
    'Seguridad',
    'Administración',
    'Otro',
  ];

  @override
  void initState() {
    super.initState();
    if (widget.employeeToEdit != null) {
      final e = widget.employeeToEdit!;
      _nameController.text = e['name'] ?? '';
      _imageController.text = e['image'] ?? '';
      _isActive = e['status'] == 'Activo';

      // Optional fields (may not exist on current schema)
      _emailController.text = e['email']?.toString() ?? '';
      _phoneController.text = e['phone']?.toString() ?? '';
      _hourlyRateController.text = e['hourly_rate']?.toString() ?? '';
      _scheduleController.text = e['schedule_text']?.toString() ?? '';

      String role = e['role'] ?? 'Vendedor';
      if (_categories.contains(role)) {
        _selectedCategory = role;
      } else {
        _selectedCategory = 'Otro';
        _customCategoryController.text = role;
      }

      // Handle custom category field if needed
      if (e['custom_category'] != null) {
        _selectedCategory = 'Otro';
        _customCategoryController.text = e['custom_category'];
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _customCategoryController.dispose();
    _imageController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _hourlyRateController.dispose();
    _scheduleController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final inputFillColor = isDark ? CkBnk.bnk1
        : CkColors.neutral100;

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
        child: SingleChildScrollView(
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
                  _buildCircleButton(
                    icon: HugeIcons.strokeRoundedCancel01,
                    onTap: () => Navigator.pop(context),
                    isDark: isDark,
                  ),
                  Text(
                    widget.employeeToEdit != null
                        ? t['business_employee_sheet_edit_title'] ??
                              'Editar Empleado'
                        : t['business_employee_sheet_add_title'] ??
                              'Añadir Empleado',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: textColor,
                    ),
                  ),
                  _buildCircleButton(
                    icon: HugeIcons.strokeRoundedCheckmarkCircle01,
                    onTap: _saveEmployee,
                    isDark: isDark,
                    color: CkColors.info500,
                    iconColor: CkColors.neutral0,
                  ),
                ],
              ),
              const SizedBox(height: 24),

              _buildLabel(
                t['business_employee_sheet_name_label'] ?? 'Nombre',
                context,
              ),
              _buildTextField(
                controller: _nameController,
                hint: 'Ej: Maria Sanchez', // Name hint usually stays or simple
                fillColor: inputFillColor,
                textColor: textColor,
              ),
              const SizedBox(height: 16),

              _buildLabel('Email', context),
              _buildTextField(
                controller: _emailController,
                hint: 'empleado@correo.com',
                fillColor: inputFillColor,
                textColor: textColor,
                isRequired: widget.employeeToEdit == null,
              ),
              const SizedBox(height: 16),

              _buildLabel('Teléfono', context),
              _buildTextField(
                controller: _phoneController,
                hint: '+1 555 123 4567',
                fillColor: inputFillColor,
                textColor: textColor,
                isRequired: false,
              ),
              const SizedBox(height: 16),

              _buildLabel('Tarifa por hora (USD)', context),
              _buildTextField(
                controller: _hourlyRateController,
                hint: 'Ej: 15.50',
                fillColor: inputFillColor,
                textColor: textColor,
                isRequired: false,
              ),
              const SizedBox(height: 16),

              _buildLabel('Horario', context),
              _buildTextField(
                controller: _scheduleController,
                hint: 'Ej: Lun-Vie 9am-6pm',
                fillColor: inputFillColor,
                textColor: textColor,
                isRequired: false,
              ),
              const SizedBox(height: 16),

              if (widget.employeeToEdit == null) ...[
                _buildLabel('Acceso del empleado', context),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: inputFillColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _authMode,
                      isExpanded: true,
                      dropdownColor: backgroundColor,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', color: textColor),
                      items: const [
                        DropdownMenuItem(
                          value: 'invite',
                          child: Text('Invitar por email'),
                        ),
                        DropdownMenuItem(
                          value: 'password',
                          child: Text('Crear con contraseña'),
                        ),
                        DropdownMenuItem(
                          value: 'none',
                          child: Text('Sin acceso (solo registro)'),
                        ),
                      ],
                      onChanged: (String? newValue) {
                        setState(() {
                          _authMode = newValue ?? 'invite';
                        });
                      },
                    ),
                  ),
                ),

                if (_authMode == 'password') ...[
                  const SizedBox(height: 16),
                  _buildLabel('Contraseña', context),
                  _buildTextField(
                    controller: _passwordController,
                    hint: 'Crea una contraseña',
                    fillColor: inputFillColor,
                    textColor: textColor,
                    isRequired: true,
                  ),
                ],

                const SizedBox(height: 16),
              ],

              _buildLabel(
                t['business_employee_sheet_role_label'] ?? 'Categoría / Rol',
                context,
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: inputFillColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedCategory,
                    isExpanded: true,
                    dropdownColor: backgroundColor,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', color: textColor),
                    items: _categories.map((String category) {
                      return DropdownMenuItem<String>(
                        value: category,
                        child: Text(category),
                      );
                    }).toList(),
                    onChanged: (String? newValue) {
                      setState(() {
                        _selectedCategory = newValue!;
                      });
                    },
                  ),
                ),
              ),
              if (_selectedCategory == 'Otro') ...[
                const SizedBox(height: 16),
                _buildLabel(
                  t['business_employee_sheet_custom_role_label'] ??
                      'Especificar Categoría',
                  context,
                ),
                _buildTextField(
                  controller: _customCategoryController,
                  hint: 'Ej: Consultor Externo',
                  fillColor: inputFillColor,
                  textColor: textColor,
                ),
              ],

              const SizedBox(height: 16),
              _buildLabel(
                t['business_employee_sheet_image_label'] ?? 'Imagen (URL)',
                context,
              ),
              _buildTextField(
                controller: _imageController,
                hint: 'https://...',
                fillColor: inputFillColor,
                textColor: textColor,
                isRequired: false,
              ),

              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    t['business_employee_sheet_active_label'] ??
                        'Estado Activo',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: textColor,
                    ),
                  ),
                  Switch(
                    value: _isActive,
                    onChanged: (val) => setState(() => _isActive = val),
                    activeThumbColor: CkColors.info500,
                  ),
                ],
              ),

              const SizedBox(height: 32),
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

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    required Color fillColor,
    required Color textColor,
    bool isRequired = true,
  }) {
    return TextFormField(
      controller: controller,
      style: TextStyle(fontFamily: 'GoogleSansFlex', color: textColor),
      validator: (val) => isRequired && (val == null || val.isEmpty)
          ? (ref.read(translationProvider).value?['required_field'] ??
                'Requerido')
          : null, // Access provider via ref passed? No, widget param?
      // Wait, _buildTextField is just a method. It can't access `ref` unless it's in State which it is.
      // But `ref` property is available in `ConsumerState`.
      // Accessing translationProvider here:
      // We can use `ref.read(translationProvider).value?['required_field']` or pass `t` to this method.
      // Passing `t` is cleaner to avoid read in build phase if possible, but validator is callback.
      // In validator `ref.read` is fine.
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

  Future<void> _saveEmployee() async {
    if (!_formKey.currentState!.validate()) return;

    final repo = ref.read(businessRepositoryProvider);
    final businessData = ref.read(businessProvider).value;

    if (businessData?.businessProfile == null) return;
    final businessId = businessData!.businessProfile!['id'];

    final role = _selectedCategory == 'Otro'
        ? _customCategoryController.text.trim()
        : _selectedCategory;

    final payload = {
      'name': _nameController.text.trim(),
      'role': role,
      'business_id': businessId,
      'status': _isActive ? 'Activo' : 'Inactivo',
      'type': 'human',
      'image': _imageController.text.isNotEmpty
          ? _imageController.text.trim()
          : null,
      'custom_category': _selectedCategory == 'Otro' ? role : null,
      'purpose': 'human', // Fix db not-null constraint
    };

    final hourlyRate = double.tryParse(_hourlyRateController.text.trim());
    final hourlyRateCents = hourlyRate != null
        ? (hourlyRate * 100).round()
        : null;

    final withUserPayload = {
      ...payload,
      'email': _emailController.text.trim(),
      'phone': _phoneController.text.trim().isNotEmpty
          ? _phoneController.text.trim()
          : null,
      'hourly_rate_cents': hourlyRateCents,
      'schedule_text': _scheduleController.text.trim().isNotEmpty
          ? _scheduleController.text.trim()
          : null,
      'auth_mode': _authMode,
      if (_authMode == 'password' && _passwordController.text.trim().isNotEmpty)
        'password': _passwordController.text.trim(),
    };

    if (widget.employeeToEdit != null) {
      // Al editar también enviamos los campos extra que el formulario expone
      // (email, phone, hourly rate, horario). Antes solo se mandaba el
      // `payload` básico y los cambios en esos campos se perdían.
      final updatePayload = {
        ...payload,
        'email': _emailController.text.trim().isNotEmpty
            ? _emailController.text.trim()
            : null,
        'phone': _phoneController.text.trim().isNotEmpty
            ? _phoneController.text.trim()
            : null,
        'hourly_rate_cents': hourlyRateCents,
        'schedule_text': _scheduleController.text.trim().isNotEmpty
            ? _scheduleController.text.trim()
            : null,
      };
      final res = await repo.updateEmployee(
        widget.employeeToEdit!['id'],
        updatePayload,
      );
      if (mounted) {
        if (res != null) {
          ref.invalidate(businessProvider);
          Navigator.pop(context);
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Empleado actualizado')));
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Error actualizando empleado')),
          );
        }
      }
    } else {
      final res = await repo.createEmployeeWithUser(withUserPayload);
      if (mounted) {
        if (res != null) {
          ref.invalidate(businessProvider);
          Navigator.pop(context);
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Empleado creado')));
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Error creando empleado')),
          );
        }
      }
    }
  }
}
