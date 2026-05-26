import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/network/api_client.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// 5-step employee creation wizard.
///
/// Steps:
///   1. Identidad — Foto, Nombre, Cargo
///   2. Detalles — Descripción, Habilidades
///   3. Compensación — Moneda, Salario, Frecuencia, Meta
///   4. Acceso — Tipo de acceso (Email+Password / Invitación / Sin acceso)
///   5. Resumen + Confirmación
class CreateEmployeeWizard extends ConsumerStatefulWidget {
  final int businessId;
  final VoidCallback? onCreated;

  const CreateEmployeeWizard({
    super.key,
    required this.businessId,
    this.onCreated,
  });

  @override
  ConsumerState<CreateEmployeeWizard> createState() =>
      _CreateEmployeeWizardState();
}

class _CreateEmployeeWizardState extends ConsumerState<CreateEmployeeWizard> {
  final _pageCtrl = PageController();
  int _step = 0;
  bool _saving = false;
  static const _totalSteps = 5;

  // Step 1 — Identity
  final _nameCtrl = TextEditingController();
  final _roleCtrl = TextEditingController();
  String? _imageUrl;

  // Step 2 — Details
  final _descCtrl = TextEditingController();
  final _skillsCtrl = TextEditingController();

  // Step 3 — Compensation
  final _priceCtrl = TextEditingController(text: '0');
  String _currency = 'USD';
  String _frequency = 'monthly';
  final _goalCtrl = TextEditingController(text: '0');

  // Step 4 — Access
  final String _authMode = 'invite';
  final _emailCtrl = TextEditingController();

  // Result
  Map<String, dynamic>? _result;
  String? _statusMessage;
  bool _statusIsError = false;

  static const _roles = [
    'Administrador',
    'Supervisor',
    'Vendedor',
    'Técnico',
    'Conductor',
    'Almacén',
    'Colaborador',
  ];

  @override
  void dispose() {
    _pageCtrl.dispose();
    _nameCtrl.dispose();
    _roleCtrl.dispose();
    _descCtrl.dispose();
    _skillsCtrl.dispose();
    _priceCtrl.dispose();
    _goalCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  // ── Navigation ──

  void _goTo(int step) {
    setState(() => _step = step);
    _pageCtrl.animateToPage(
      step,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  void _next() {
    if (_step < _totalSteps - 1) _goTo(_step + 1);
  }

  void _prev() {
    if (_step > 0) _goTo(_step - 1);
  }

  // ── Validation ──

  bool _step1Valid() =>
      _nameCtrl.text.trim().isNotEmpty && _roleCtrl.text.trim().isNotEmpty;

  // ── Image Upload ──

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery, maxWidth: 400);
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    final path = 'employees/${DateTime.now().millisecondsSinceEpoch}.jpg';
    await Supabase.instance.client.storage
        .from('employees')
        .uploadBinary(path, bytes, fileOptions: const FileOptions(upsert: true));
    final url = Supabase.instance.client.storage.from('employees').getPublicUrl(path);
    if (mounted) setState(() => _imageUrl = url);
  }

  // ── Save ──

  Future<void> _save() async {
    if (_saving) return;

    final email = _emailCtrl.text.trim();
    if (email.isEmpty) {
      setState(() {
        _statusIsError = true;
        _statusMessage = 'El email es requerido para enviar la invitación.';
      });
      return;
    }

    setState(() {
      _saving = true;
      _statusMessage = null;
      _statusIsError = false;
    });

    try {
      final api = ref.read(apiClientProvider);
      final fields = <String, dynamic>{
        'business_id': widget.businessId,
        'name': _nameCtrl.text.trim(),
        'staff_client_email': email,
        if (_roleCtrl.text.trim().isNotEmpty) 'role': _roleCtrl.text.trim(),
      };

      final res = await api.postForm('/staff/', fields: fields);
      final success = res != null && res['success'] == true;

      if (!mounted) return;

      if (success) {
        setState(() {
          _result = {'employee': res['data'], 'auth': {'success': true, 'mode': _authMode}};
          _statusIsError = false;
          _statusMessage = 'Empleado creado. Invitación enviada a $email.';
        });
        _goTo(4);
        widget.onCreated?.call();
      } else {
        setState(() {
          _statusIsError = true;
          _statusMessage = res?['error']?.toString() ?? 'Error al crear el empleado.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusIsError = true;
          _statusMessage = 'Error: $e';
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ── Build ──

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final h = MediaQuery.of(context).size.height * 0.88;

    return Container(
      height: h,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Handle
          const SizedBox(height: 8),
          Center(
            child: Container(
              width: 40, height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: Row(
              children: [
                if (_step > 0 && _step < 4)
                  IconButton(
                    onPressed: _prev,
                    icon: const Icon(HugeIcons.strokeRoundedArrowLeft01),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Nuevo empleado',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        _stepLabel(),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(HugeIcons.strokeRoundedCancel01),
                ),
              ],
            ),
          ),

          // Step indicator
          if (_step < 4)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
              child: Row(
                children: List.generate(4, (i) {
                  final isActive = i == _step;
                  final isDone = i < _step;
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: i < 3 ? 6 : 0),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        height: 4,
                        decoration: BoxDecoration(
                          color: isDone
                              ? theme.colorScheme.primary
                              : (isActive
                                  ? theme.colorScheme.primary.withValues(alpha: 0.6)
                                  : theme.colorScheme.outlineVariant.withValues(alpha: 0.4)),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),

          const Divider(height: 1),

          // Pages
          Expanded(
            child: PageView(
              controller: _pageCtrl,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _buildStep1(theme),
                _buildStep2(theme),
                _buildStep3(theme),
                _buildStep4(theme),
                _buildConfirmation(theme),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _stepLabel() {
    switch (_step) {
      case 0: return 'Paso 1 de 4 — Identidad';
      case 1: return 'Paso 2 de 4 — Detalles';
      case 2: return 'Paso 3 de 4 — Compensación';
      case 3: return 'Paso 4 de 4 — Acceso a la app';
      default: return 'Listo';
    }
  }

  // ── Step 1: Identity ──

  Widget _buildStep1(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Text(
              'Quien es tu nuevo empleado?',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Avatar
          Center(
            child: GestureDetector(
              onTap: _pickImage,
              child: Stack(
                children: [
                  CircleAvatar(
                    radius: 44,
                    backgroundImage:
                        _imageUrl != null ? NetworkImage(_imageUrl!) : null,
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: _imageUrl == null
                        ? Icon(HugeIcons.strokeRoundedUser, size: 40,
                            color: theme.colorScheme.onPrimaryContainer)
                        : null,
                  ),
                  Positioned(
                    bottom: 0, right: 0,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(HugeIcons.strokeRoundedCamera01,
                          size: 14, color: CkColors.neutral0),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Name
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(
              labelText: 'Nombre completo *',
              prefixIcon: Icon(HugeIcons.strokeRoundedUser, size: 18),
              border: OutlineInputBorder(),
            ),
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),

          // Role — chips + text
          Text('Cargo / Rol *', style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
          )),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6, runSpacing: 6,
            children: _roles.map((r) => ChoiceChip(
              label: Text(r, style: const TextStyle(fontSize: 12)),
              selected: _roleCtrl.text == r,
              onSelected: (v) {
                if (v) setState(() => _roleCtrl.text = r);
              },
            )).toList(),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _roleCtrl,
            decoration: const InputDecoration(
              hintText: 'O escribe un cargo personalizado...',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
          ),

          const SizedBox(height: 28),
          _buildContinueButton(enabled: _step1Valid()),
        ],
      ),
    );
  }

  // ── Step 2: Details ──

  Widget _buildStep2(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Text(
              'Cuéntanos más sobre ${_nameCtrl.text.split(' ').first}',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 20),

          TextField(
            controller: _descCtrl,
            decoration: const InputDecoration(
              labelText: 'Descripción (opcional)',
              hintText: 'Ej: Encargado del turno matutino...',
              prefixIcon: Icon(HugeIcons.strokeRoundedNote, size: 18),
              border: OutlineInputBorder(),
            ),
            maxLines: 3,
          ),
          const SizedBox(height: 16),

          TextField(
            controller: _skillsCtrl,
            decoration: const InputDecoration(
              labelText: 'Habilidades (opcional)',
              hintText: 'Ej: Ventas, Atención al cliente, Excel...',
              prefixIcon: Icon(HugeIcons.strokeRoundedIdea01, size: 18),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Separa las habilidades con comas',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),

          const SizedBox(height: 28),
          _buildContinueButton(enabled: true, label: 'Continuar'),

          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: _next,
              child: Text(
                'Saltar este paso',
                style: TextStyle(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Step 3: Compensation ──

  Widget _buildStep3(ThemeData theme) {
    const freqs = [
      ('hourly', 'Por hora'),
      ('daily', 'Diario'),
      ('weekly', 'Semanal'),
      ('monthly', 'Mensual'),
      ('annual', 'Anual'),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Text(
              'Compensación',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 20),

          Text('Salario', style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
          )),
          const SizedBox(height: 8),
          Row(
            children: [
              SizedBox(
                width: 100,
                child: DropdownButtonFormField<String>(
                  value: _currency,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 14),
                  ),
                  items: ['USD', 'MXN', 'CAD', 'EUR', 'COP', 'ARS', 'CLP', 'PEN']
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _currency = v);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _priceCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Monto',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          Text('Periodicidad', style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
          )),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6, runSpacing: 6,
            children: freqs.map((f) => ChoiceChip(
              label: Text(f.$2),
              selected: _frequency == f.$1,
              onSelected: (v) {
                if (v) setState(() => _frequency = f.$1);
              },
            )).toList(),
          ),
          const SizedBox(height: 16),

          TextField(
            controller: _goalCtrl,
            decoration: InputDecoration(
              labelText: 'Meta mensual en $_currency (opcional)',
              hintText: 'Para gamificación y tracking',
              border: const OutlineInputBorder(),
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),

          const SizedBox(height: 28),
          _buildContinueButton(enabled: true),

          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: _next,
              child: Text(
                'Saltar este paso',
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Step 4: Access ──

  Widget _buildStep4(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Text(
              'Invitar al empleado',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Center(
            child: Text(
              'Se enviará un link de acceso a su correo.',
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 24),

          TextField(
            controller: _emailCtrl,
            decoration: const InputDecoration(
              labelText: 'Email del empleado',
              hintText: 'ejemplo@correo.com',
              prefixIcon: Icon(HugeIcons.strokeRoundedMail01, size: 18),
              border: OutlineInputBorder(),
            ),
            keyboardType: TextInputType.emailAddress,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Text(
            'Opcional — puedes saltarlo y enviar la invitación después.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),

          if (_statusMessage != null) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _statusIsError
                    ? theme.colorScheme.errorContainer.withValues(alpha: 0.6)
                    : theme.colorScheme.primaryContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: _statusIsError
                      ? theme.colorScheme.error.withValues(alpha: 0.5)
                      : theme.colorScheme.primary.withValues(alpha: 0.35),
                ),
              ),
              child: Text(_statusMessage!, style: theme.textTheme.bodySmall),
            ),
          ],

          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: !_saving ? _save : null,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: CkColors.neutral0,
                      ),
                    )
                  : const Icon(HugeIcons.strokeRoundedUserAdd01, size: 18),
              label: Text(_saving ? 'Creando...' : 'Crear empleado'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),

          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: !_saving ? _save : null,
              child: Text(
                'Crear sin invitación',
                style: TextStyle(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Step 5: Confirmation ──

  Widget _buildConfirmation(ThemeData theme) {
    final authData = _result?['auth'] as Map?;
    final mode = authData?['mode'] as String? ?? _authMode;
    final authOk = mode == 'none' || authData?['success'] == true;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const SizedBox(height: 16),
          Container(
            width: 72, height: 72,
            decoration: BoxDecoration(
              color: (authOk ? CkColors.success500 : CkColors.warning500)
                  .withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              authOk ? HugeIcons.strokeRoundedCheckmarkCircle01 : HugeIcons.strokeRoundedAlert01,
              size: 36,
              color: authOk ? CkColors.success500 : CkColors.warning500,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            authOk ? 'Empleado creado!' : 'Empleado creado con incidencias',
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 20, fontWeight: FontWeight.w800),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(_nameCtrl.text, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
          Text(_roleCtrl.text, style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          )),
          const SizedBox(height: 20),

          // Credentials card
          if (mode == 'password' && authOk)
            _confirmCard(
              theme: theme,
              icon: HugeIcons.strokeRoundedKey01,
              color: CkColors.info500,
              title: 'Credenciales creadas',
              children: [
                _confirmRow('Email', _emailCtrl.text),
              ],
            ),

          if (mode == 'invite' && authOk)
            _confirmCard(
              theme: theme,
              icon: HugeIcons.strokeRoundedMail01,
              color: CkColors.secondary500,
              title: 'Invitación enviada',
              children: [
                _confirmRow('Email', _emailCtrl.text),
                Text('Se envió un link de acceso.', style: theme.textTheme.bodySmall),
              ],
            ),

          if (mode == 'none')
            _confirmCard(
              theme: theme,
              icon: HugeIcons.strokeRoundedUserBlock01,
              color: CkColors.neutral500,
              title: 'Sin acceso a la app',
              children: [
                Text('Registro interno únicamente.', style: theme.textTheme.bodySmall),
              ],
            ),

          if (!authOk && mode != 'none')
            _confirmCard(
              theme: theme,
              icon: HugeIcons.strokeRoundedAlert01,
              color: CkColors.warning500,
              title: 'Acceso pendiente',
              children: [
                Text(
                  authData?['error']?.toString() ?? 'Error desconocido.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),

          const SizedBox(height: 28),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            child: const Text('Listo'),
          ),
        ],
      ),
    );
  }

  Widget _confirmCard({
    required ThemeData theme,
    required IconData icon,
    required Color color,
    required String title,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 8),
              Text(title, style: TextStyle(fontWeight: FontWeight.w700, color: color, fontSize: 13)),
            ],
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }

  Widget _confirmRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Text('$label: ', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 12))),
        ],
      ),
    );
  }

  // ── Shared ──

  Widget _buildContinueButton({required bool enabled, String label = 'Continuar'}) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: enabled ? _next : null,
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        child: Text(label),
      ),
    );
  }
}
