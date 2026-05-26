import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';

import '../../providers/business_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

const _kIndigo = CkColors.primary500;
const _kIndigoDark = CkColors.primary600;
const _kGreen = CkColors.success500;
const _kBgDark = CkColors.neutral1000;
const _kBgLight = CkColors.neutral50;

/// Crear lead — un solo paso, todo en pantalla scrollable.
class CreateLeadWizard extends ConsumerStatefulWidget {
  const CreateLeadWizard({super.key});

  @override
  ConsumerState<CreateLeadWizard> createState() => _CreateLeadWizardState();
}

class _CreateLeadWizardState extends ConsumerState<CreateLeadWizard> {
  bool _saving = false;

  // Cliente
  final _firstNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();

  // Servicio + detalles
  int? _serviceId;
  final _budgetMinCtrl = TextEditingController();
  final _budgetMaxCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  DateTime? _estDate;

  // Origen + prioridad + tags
  String? _source;
  String _priority = 'media';
  final Set<String> _tags = {};
  final _tagCtrl = TextEditingController();

  static const _sources = [
    ('instagram', 'Instagram', HugeIcons.strokeRoundedInstagram),
    ('web', 'Web', HugeIcons.strokeRoundedGlobe),
    ('referral', 'Referido', HugeIcons.strokeRoundedUserGroup),
    ('call', 'Llamada', HugeIcons.strokeRoundedCall02),
    ('visit', 'Visita', HugeIcons.strokeRoundedStore01),
    ('other', 'Otro', HugeIcons.strokeRoundedMoreHorizontalCircle01),
  ];

  static const _priorities = [
    ('alta', 'Alta', CkColors.error500),
    ('media', 'Media', CkColors.warning500),
    ('baja', 'Baja', CkColors.success500),
  ];

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _budgetMinCtrl.dispose();
    _budgetMaxCtrl.dispose();
    _descCtrl.dispose();
    _tagCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_firstNameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El nombre es requerido')),
      );
      return;
    }

    final businessData = ref.read(businessProvider).value;
    final businessId = businessData?.businessProfile?['id'];
    if (businessId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se encontró el negocio activo')),
      );
      return;
    }

    setState(() => _saving = true);

    final extras = <String>[
      if (_descCtrl.text.trim().isNotEmpty) _descCtrl.text.trim(),
      if (_budgetMinCtrl.text.trim().isNotEmpty ||
          _budgetMaxCtrl.text.trim().isNotEmpty)
        'Presupuesto: ${_budgetMinCtrl.text.trim().isEmpty ? "?" : "\$${_budgetMinCtrl.text.trim()}"}'
            ' — ${_budgetMaxCtrl.text.trim().isEmpty ? "?" : "\$${_budgetMaxCtrl.text.trim()}"}',
      if (_estDate != null) 'Fecha estimada: ${_formatDate(_estDate!)}',
      if (_source != null) 'Origen: ${_sourceLabel(_source!)}',
      if (_priority.isNotEmpty)
        'Prioridad: ${_priority[0].toUpperCase()}${_priority.substring(1)}',
      if (_tags.isNotEmpty) 'Tags: ${_tags.join(", ")}',
    ];
    final description = extras.isEmpty
        ? 'Lead creado manualmente desde business'
        : extras.join('\n');

    final payload = <String, dynamic>{
      'business_id': businessId,
      'first_name': _firstNameCtrl.text.trim(),
      if (_lastNameCtrl.text.trim().isNotEmpty)
        'last_name': _lastNameCtrl.text.trim(),
      if (_emailCtrl.text.trim().isNotEmpty) 'email': _emailCtrl.text.trim(),
      if (_phoneCtrl.text.trim().isNotEmpty) 'phone': _phoneCtrl.text.trim(),
      if (_serviceId != null) 'service_id': _serviceId,
      'description': description,
    };

    final result =
        await ref.read(businessProvider.notifier).createLead(payload);

    if (!mounted) return;
    setState(() => _saving = false);

    if (result != null) {
      Navigator.of(context).pop(result);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('✓ Lead creado'),
          backgroundColor: _kGreen,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Error creando lead. Intenta de nuevo.'),
          backgroundColor: CkColors.error500,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final businessData = ref.watch(businessProvider).value;
    final services = (businessData?.services ?? const [])
        .cast<Map<String, dynamic>>();

    return Scaffold(
      backgroundColor: isDark ? _kBgDark : _kBgLight,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(isDark),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SectionHeader(
                      icon: HugeIcons.strokeRoundedUser,
                      color: _kIndigo,
                      title: 'Cliente',
                      subtitle: 'Datos básicos de contacto.',
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _WizardField(
                            label: 'Nombre *',
                            controller: _firstNameCtrl,
                            hint: 'María',
                            isDark: isDark,
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _WizardField(
                            label: 'Apellido',
                            controller: _lastNameCtrl,
                            hint: 'González',
                            isDark: isDark,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _WizardField(
                      label: 'Email',
                      controller: _emailCtrl,
                      hint: 'cliente@ejemplo.com',
                      keyboardType: TextInputType.emailAddress,
                      isDark: isDark,
                    ),
                    const SizedBox(height: 12),
                    _WizardField(
                      label: 'Teléfono',
                      controller: _phoneCtrl,
                      hint: '+1 514 555 0199',
                      keyboardType: TextInputType.phone,
                      isDark: isDark,
                    ),

                    const SizedBox(height: 28),
                    _SectionHeader(
                      icon: HugeIcons.strokeRoundedPackage,
                      color: CkColors.secondary500,
                      title: 'Servicio',
                      subtitle:
                          'Asocia el lead a un servicio y agrega contexto.',
                    ),
                    const SizedBox(height: 14),

                    if (services.isNotEmpty) ...[
                      Text('Servicio', style: _labelStyle()),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: services.map((s) {
                          final id = (s['id'] as num?)?.toInt();
                          final active = _serviceId == id;
                          return GestureDetector(
                            onTap: () => setState(
                                () => _serviceId = active ? null : id),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 7),
                              decoration: BoxDecoration(
                                color: active
                                    ? _kIndigo.withValues(alpha: 0.18)
                                    : (isDark
                                        ? CkColors.white12
                                        : CkColors.neutral100),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: active
                                      ? _kIndigo.withValues(alpha: 0.45)
                                      : Colors.transparent,
                                ),
                              ),
                              child: Text(
                                s['name']?.toString() ?? 'Servicio',
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: active
                                      ? _kIndigo
                                      : (isDark
                                          ? CkColors.white70
                                          : CkColors.neutral700),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                    ],

                    Row(
                      children: [
                        Expanded(
                          child: _WizardField(
                            label: 'Presupuesto min',
                            controller: _budgetMinCtrl,
                            hint: '100',
                            keyboardType: TextInputType.number,
                            isDark: isDark,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _WizardField(
                            label: 'Presupuesto max',
                            controller: _budgetMaxCtrl,
                            hint: '500',
                            keyboardType: TextInputType.number,
                            isDark: isDark,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _WizardField(
                      label: 'Descripción del trabajo',
                      controller: _descCtrl,
                      hint: 'Qué necesita, cuándo, detalles relevantes…',
                      maxLines: 3,
                      isDark: isDark,
                    ),
                    const SizedBox(height: 12),
                    Text('Fecha estimada (opcional)', style: _labelStyle()),
                    const SizedBox(height: 6),
                    GestureDetector(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _estDate ??
                              DateTime.now().add(const Duration(days: 7)),
                          firstDate:
                              DateTime.now().subtract(const Duration(days: 1)),
                          lastDate: DateTime.now()
                              .add(const Duration(days: 365 * 2)),
                        );
                        if (picked != null) setState(() => _estDate = picked);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isDark
                              ? CkColors.neutral0.withValues(alpha: 0.04)
                              : CkColors.neutral0,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isDark
                                ? CkColors.white12
                                : CkColors.neutral300,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(HugeIcons.strokeRoundedCalendar03,
                                size: 16, color: CkColors.neutral600),
                            const SizedBox(width: 10),
                            Text(
                              _estDate == null
                                  ? 'Sin fecha'
                                  : _formatDate(_estDate!),
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 14,
                                color: _estDate == null
                                    ? CkColors.neutral500
                                    : (isDark
                                        ? CkColors.neutral0
                                        : CkColors.black87),
                              ),
                            ),
                            const Spacer(),
                            if (_estDate != null)
                              GestureDetector(
                                onTap: () =>
                                    setState(() => _estDate = null),
                                child: const Icon(Icons.close, size: 16),
                              ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 28),
                    _SectionHeader(
                      icon: HugeIcons.strokeRoundedSparkles,
                      color: CkColors.warning500,
                      title: 'Origen y prioridad',
                      subtitle: 'Cómo llegó el lead y qué tan urgente es.',
                    ),
                    const SizedBox(height: 14),

                    Text('¿Cómo llegó?', style: _labelStyle()),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _sources.map((s) {
                        final (val, label, icon) = s;
                        final active = _source == val;
                        return GestureDetector(
                          onTap: () =>
                              setState(() => _source = active ? null : val),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: active
                                  ? _kIndigo.withValues(alpha: 0.18)
                                  : (isDark
                                      ? CkColors.white12
                                      : CkColors.neutral100),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: active
                                    ? _kIndigo.withValues(alpha: 0.45)
                                    : Colors.transparent,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(icon,
                                    size: 14,
                                    color: active
                                        ? _kIndigo
                                        : CkColors.neutral600),
                                const SizedBox(width: 6),
                                Text(
                                  label,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: active
                                        ? _kIndigo
                                        : (isDark
                                            ? CkColors.white70
                                            : CkColors.neutral700),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    Text('Prioridad', style: _labelStyle()),
                    const SizedBox(height: 8),
                    Row(
                      children: _priorities.map((p) {
                        final (val, label, color) = p;
                        final active = _priority == val;
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: GestureDetector(
                              onTap: () => setState(() => _priority = val),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    vertical: 10),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: active
                                      ? color.withValues(alpha: 0.15)
                                      : (isDark
                                          ? CkColors.white12
                                          : CkColors.neutral100),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: active
                                        ? color.withValues(alpha: 0.45)
                                        : Colors.transparent,
                                  ),
                                ),
                                child: Text(
                                  label,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: active
                                        ? color
                                        : (isDark
                                            ? CkColors.white70
                                            : CkColors.neutral700),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    Text('Etiquetas', style: _labelStyle()),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _tagCtrl,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _addTag(),
                            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14),
                            decoration: InputDecoration(
                              hintText: 'Ej. VIP, urgente…',
                              hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  color: CkColors.neutral500, fontSize: 13),
                              filled: true,
                              fillColor: isDark
                                  ? CkColors.neutral0.withValues(alpha: 0.04)
                                  : CkColors.neutral0,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                  color: isDark
                                      ? CkColors.white12
                                      : CkColors.neutral300,
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                  color: isDark
                                      ? CkColors.white12
                                      : CkColors.neutral300,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                    color: _kIndigo, width: 2),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 12),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          onPressed: _addTag,
                          style: IconButton.styleFrom(
                            backgroundColor: _kIndigo.withValues(alpha: 0.12),
                            foregroundColor: _kIndigo,
                          ),
                          icon: const Icon(HugeIcons.strokeRoundedAdd01),
                        ),
                      ],
                    ),
                    if (_tags.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _tags
                            .map((t) => Chip(
                                  label: Text(t,
                                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600)),
                                  backgroundColor:
                                      _kIndigo.withValues(alpha: 0.12),
                                  labelStyle:
                                      const TextStyle(color: _kIndigo),
                                  side: BorderSide(
                                      color:
                                          _kIndigo.withValues(alpha: 0.2)),
                                  deleteIcon: const Icon(Icons.close,
                                      size: 14, color: _kIndigo),
                                  onDeleted: () =>
                                      setState(() => _tags.remove(t)),
                                ))
                            .toList(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            _buildFooter(isDark),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 16, 12),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: Icon(
              HugeIcons.strokeRoundedCancel01,
              color: isDark ? CkColors.neutral0 : CkColors.black87,
              size: 22,
            ),
          ),
          Expanded(
            child: Text(
              'Nuevo lead',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: isDark ? CkColors.neutral0 : CkColors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter(bool isDark) {
    return Container(
      padding: EdgeInsets.fromLTRB(
          20, 12, 20, 12 + MediaQuery.paddingOf(context).bottom),
      decoration: BoxDecoration(
        color: isDark ? _kBgDark : _kBgLight,
        border: Border(
          top: BorderSide(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.05)
                : CkColors.neutral200,
          ),
        ),
      ),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: _saving ? null : _save,
          style: ElevatedButton.styleFrom(
            backgroundColor: _kIndigoDark,
            foregroundColor: CkColors.neutral0,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12)),
            elevation: 0,
          ),
          child: _saving
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation(CkColors.neutral0),
                  ),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('Crear lead',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 15, fontWeight: FontWeight.w700)),
                    const SizedBox(width: 6),
                    const Icon(HugeIcons.strokeRoundedCheckmarkCircle02,
                        size: 18),
                  ],
                ),
        ),
      ),
    );
  }

  void _addTag() {
    final t = _tagCtrl.text.trim();
    if (t.isEmpty) return;
    setState(() {
      _tags.add(t);
      _tagCtrl.clear();
    });
  }

  String _formatDate(DateTime d) {
    const months = [
      'ene', 'feb', 'mar', 'abr', 'may', 'jun',
      'jul', 'ago', 'sep', 'oct', 'nov', 'dic',
    ];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  String _sourceLabel(String key) => _sources
      .firstWhere((e) => e.$1 == key,
          orElse: () => (key, key, HugeIcons.strokeRoundedGlobe))
      .$2;

  TextStyle _labelStyle() => TextStyle(fontFamily: 'GoogleSansFlex', 
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: CkColors.neutral500,
        letterSpacing: 0.3,
      );
}

// ─── Section header con icono colorido ──────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  const _SectionHeader({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: color, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: isDark ? CkColors.neutral0 : CkColors.black87,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 12,
                  color: CkColors.neutral500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─── Reusable input ─────────────────────────────────────────────────────────

class _WizardField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboardType;
  final int maxLines;
  final bool autofocus;
  final bool isDark;
  final ValueChanged<String>? onChanged;

  const _WizardField({
    required this.label,
    required this.controller,
    required this.isDark,
    this.hint,
    this.keyboardType,
    this.maxLines = 1,
    this.autofocus = false,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: CkColors.neutral500,
            letterSpacing: 0.3,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          maxLines: maxLines,
          autofocus: autofocus,
          onChanged: onChanged,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 15, fontWeight: FontWeight.w500),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: CkColors.neutral400, fontSize: 14),
            filled: true,
            fillColor: isDark
                ? CkColors.neutral0.withValues(alpha: 0.04)
                : CkColors.neutral0,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.08)
                    : CkColors.neutral300,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.08)
                    : CkColors.neutral300,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: _kIndigo, width: 2),
            ),
            contentPadding: const EdgeInsets.symmetric(
                horizontal: 14, vertical: 14),
          ),
        ),
      ],
    );
  }
}
