import 'dart:convert';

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

/// Multi-step wizard for creating a new business client.
///
/// 3 steps:
///   1. Basics — name, last name, company (required: name)
///   2. Contact — phone, email, city, country
///   3. Extra   — notes, tags (all optional)
class CreateClientWizard extends ConsumerStatefulWidget {
  const CreateClientWizard({super.key});

  @override
  ConsumerState<CreateClientWizard> createState() => _CreateClientWizardState();
}

class _CreateClientWizardState extends ConsumerState<CreateClientWizard> {
  final _pageCtrl = PageController();
  int _step = 0;
  bool _saving = false;

  // Step 1
  final _firstNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _companyCtrl = TextEditingController();

  // Step 2
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _countryCtrl = TextEditingController();
  final _instagramCtrl = TextEditingController();
  final _linkedinCtrl = TextEditingController();
  final _websiteCtrl = TextEditingController();

  // Step 3
  final _notesCtrl = TextEditingController();
  final Set<String> _tags = {};
  final _tagCtrl = TextEditingController();

  static const int _totalSteps = 3;

  @override
  void dispose() {
    _pageCtrl.dispose();
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _companyCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _cityCtrl.dispose();
    _countryCtrl.dispose();
    _instagramCtrl.dispose();
    _linkedinCtrl.dispose();
    _websiteCtrl.dispose();
    _notesCtrl.dispose();
    _tagCtrl.dispose();
    super.dispose();
  }

  bool _canAdvance() {
    if (_step == 0) return _firstNameCtrl.text.trim().isNotEmpty;
    return true;
  }

  void _goTo(int i) {
    setState(() => _step = i);
    _pageCtrl.animateToPage(
      i,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
    );
  }

  void _next() {
    if (!_canAdvance()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El nombre es requerido')),
      );
      return;
    }
    if (_step < _totalSteps - 1) {
      _goTo(_step + 1);
    } else {
      _save();
    }
  }

  void _back() {
    if (_step == 0) {
      Navigator.of(context).pop();
    } else {
      _goTo(_step - 1);
    }
  }

  Future<void> _save() async {
    if (_firstNameCtrl.text.trim().isEmpty) {
      _goTo(0);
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

    final socialLinks = <Map<String, String>>[
      if (_instagramCtrl.text.trim().isNotEmpty)
        {'platform': 'Instagram', 'handle': _instagramCtrl.text.trim()},
      if (_linkedinCtrl.text.trim().isNotEmpty)
        {'platform': 'LinkedIn', 'handle': _linkedinCtrl.text.trim()},
      if (_websiteCtrl.text.trim().isNotEmpty)
        {'platform': 'Sitio Web', 'handle': _websiteCtrl.text.trim()},
    ];

    final payload = <String, dynamic>{
      'business_id': businessId,
      'first_name': _firstNameCtrl.text.trim(),
      if (_lastNameCtrl.text.trim().isNotEmpty) 'last_name': _lastNameCtrl.text.trim(),
      if (_companyCtrl.text.trim().isNotEmpty) 'company': _companyCtrl.text.trim(),
      if (_phoneCtrl.text.trim().isNotEmpty) 'phone': _phoneCtrl.text.trim(),
      if (_emailCtrl.text.trim().isNotEmpty) 'email': _emailCtrl.text.trim(),
      if (_cityCtrl.text.trim().isNotEmpty) 'city': _cityCtrl.text.trim(),
      if (_countryCtrl.text.trim().isNotEmpty) 'country': _countryCtrl.text.trim(),
      if (_notesCtrl.text.trim().isNotEmpty) 'notes': _notesCtrl.text.trim(),
      if (_tags.isNotEmpty) 'tags': _tags.join(','),
      if (socialLinks.isNotEmpty) 'social_links': jsonEncode(socialLinks),
    };

    final repo = ref.read(businessRepositoryProvider);
    final result = await repo.createBusinessClient(payload);

    if (!mounted) return;
    setState(() => _saving = false);

    if (result != null) {
      ref.invalidate(businessProvider);
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('✓ Cliente creado'),
          backgroundColor: _kGreen,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Error creando cliente')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? _kBgDark : _kBgLight,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(isDark),
            _buildProgressBar(isDark),
            Expanded(
              child: PageView(
                controller: _pageCtrl,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (i) => setState(() => _step = i),
                children: [
                  _buildStep1(isDark),
                  _buildStep2(isDark),
                  _buildStep3(isDark),
                ],
              ),
            ),
            _buildFooter(isDark),
          ],
        ),
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────────────────

  Widget _buildHeader(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
      child: Row(
        children: [
          IconButton(
            onPressed: _back,
            icon: Icon(
              _step == 0 ? HugeIcons.strokeRoundedCancel01 : HugeIcons.strokeRoundedArrowLeft01,
              color: isDark ? CkColors.neutral0 : CkColors.black87,
              size: 22,
            ),
          ),
          Expanded(
            child: Text(
              'Nuevo cliente',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: isDark ? CkColors.neutral0 : CkColors.black87,
              ),
            ),
          ),
          Text(
            'Paso ${_step + 1} de $_totalSteps',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: CkColors.neutral500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressBar(bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: List.generate(_totalSteps, (i) {
          final active = i <= _step;
          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: i < _totalSteps - 1 ? 6 : 0),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                height: 4,
                decoration: BoxDecoration(
                  color: active
                      ? _kIndigo
                      : (isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral300),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  // ── Step 1: Basics ────────────────────────────────────────────────────────

  Widget _buildStep1(bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepIcon(icon: HugeIcons.strokeRoundedUser, color: _kIndigo),
          const SizedBox(height: 16),
          _StepTitle('¿Cómo se llama?'),
          _StepSub('Empieza con los datos básicos.'),
          const SizedBox(height: 24),
          _WizardField(
            label: 'Nombre *',
            controller: _firstNameCtrl,
            hint: 'Ej. María',
            autofocus: true,
            isDark: isDark,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          _WizardField(
            label: 'Apellido',
            controller: _lastNameCtrl,
            hint: 'Ej. González',
            isDark: isDark,
          ),
          const SizedBox(height: 14),
          _WizardField(
            label: 'Empresa',
            controller: _companyCtrl,
            hint: 'Opcional — dónde trabaja',
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  // ── Step 2: Contact ───────────────────────────────────────────────────────

  Widget _buildStep2(bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepIcon(icon: HugeIcons.strokeRoundedCall02, color: CkColors.secondary500),
          const SizedBox(height: 16),
          _StepTitle('¿Cómo lo contactas?'),
          _StepSub('Solo lo necesario para alcanzarlo.'),
          const SizedBox(height: 24),
          _WizardField(
            label: 'Teléfono',
            controller: _phoneCtrl,
            hint: '+1 514 555 0199',
            keyboardType: TextInputType.phone,
            isDark: isDark,
          ),
          const SizedBox(height: 14),
          _WizardField(
            label: 'Email',
            controller: _emailCtrl,
            hint: 'cliente@ejemplo.com',
            keyboardType: TextInputType.emailAddress,
            isDark: isDark,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _WizardField(
                  label: 'Ciudad',
                  controller: _cityCtrl,
                  hint: 'Montreal',
                  isDark: isDark,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _WizardField(
                  label: 'País',
                  controller: _countryCtrl,
                  hint: 'Canadá',
                  isDark: isDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Text(
            'Redes sociales (opcional)',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: CkColors.neutral500,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 10),
          _WizardField(
            label: 'Instagram',
            controller: _instagramCtrl,
            hint: '@usuario',
            prefixIcon: HugeIcons.strokeRoundedInstagram,
            isDark: isDark,
          ),
          const SizedBox(height: 14),
          _WizardField(
            label: 'LinkedIn',
            controller: _linkedinCtrl,
            hint: 'perfil o URL completa',
            prefixIcon: HugeIcons.strokeRoundedLinkedin01,
            isDark: isDark,
          ),
          const SizedBox(height: 14),
          _WizardField(
            label: 'Sitio web',
            controller: _websiteCtrl,
            hint: 'https://...',
            keyboardType: TextInputType.url,
            prefixIcon: HugeIcons.strokeRoundedGlobe02,
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  // ── Step 3: Extras ────────────────────────────────────────────────────────

  Widget _buildStep3(bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepIcon(icon: HugeIcons.strokeRoundedSparkles, color: CkColors.warning500),
          const SizedBox(height: 16),
          _StepTitle('Detalles opcionales'),
          _StepSub('Agrega notas y etiquetas para organizarlo mejor.'),
          const SizedBox(height: 24),
          _WizardField(
            label: 'Notas internas',
            controller: _notesCtrl,
            hint: 'Cómo llegó, preferencias, contexto…',
            maxLines: 4,
            isDark: isDark,
          ),
          const SizedBox(height: 18),
          Text(
            'Etiquetas',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: CkColors.neutral500,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _tagCtrl,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _addTag(),
                  decoration: InputDecoration(
                    hintText: 'Ej. VIP, recurrente, b2b…',
                    filled: true,
                    fillColor: isDark ? CkColors.neutral0.withValues(alpha: 0.04) : CkColors.neutral0,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral300,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral300,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: _kIndigo, width: 2),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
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
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _tags.map((t) => Chip(
                label: Text(t, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w600)),
                backgroundColor: _kIndigo.withValues(alpha: 0.12),
                labelStyle: const TextStyle(color: _kIndigo),
                side: BorderSide(color: _kIndigo.withValues(alpha: 0.2)),
                deleteIcon: const Icon(Icons.close, size: 14, color: _kIndigo),
                onDeleted: () => setState(() => _tags.remove(t)),
              )).toList(),
            ),
          ],

          const SizedBox(height: 24),
          // Summary card
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark ? CkColors.neutral0.withValues(alpha: 0.04) : CkColors.neutral0,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark ? CkColors.neutral0.withValues(alpha: 0.06) : CkColors.neutral200,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(HugeIcons.strokeRoundedCheckmarkCircle02, size: 18, color: _kGreen),
                    const SizedBox(width: 8),
                    Text(
                      'Listo para crear',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isDark ? CkColors.neutral0 : CkColors.black87,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _summaryRow('Nombre', [_firstNameCtrl.text, _lastNameCtrl.text].where((s) => s.isNotEmpty).join(' ')),
                if (_companyCtrl.text.isNotEmpty) _summaryRow('Empresa', _companyCtrl.text),
                if (_phoneCtrl.text.isNotEmpty) _summaryRow('Teléfono', _phoneCtrl.text),
                if (_emailCtrl.text.isNotEmpty) _summaryRow('Email', _emailCtrl.text),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: CkColors.neutral500),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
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

  // ── Footer ────────────────────────────────────────────────────────────────

  Widget _buildFooter(bool isDark) {
    final isLast = _step == _totalSteps - 1;
    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + MediaQuery.paddingOf(context).bottom),
      decoration: BoxDecoration(
        color: isDark ? _kBgDark : _kBgLight,
        border: Border(
          top: BorderSide(
            color: isDark ? CkColors.neutral0.withValues(alpha: 0.05) : CkColors.neutral200,
          ),
        ),
      ),
      child: Row(
        children: [
          if (_step > 0)
            Expanded(
              child: OutlinedButton(
                onPressed: _saving ? null : _back,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  side: BorderSide(
                    color: isDark ? CkColors.neutral0.withValues(alpha: 0.1) : CkColors.neutral300,
                  ),
                ),
                child: Text(
                  'Atrás',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontWeight: FontWeight.w600,
                    color: isDark ? CkColors.neutral0 : CkColors.black87,
                  ),
                ),
              ),
            ),
          if (_step > 0) const SizedBox(width: 10),
          Expanded(
            flex: _step > 0 ? 2 : 1,
            child: ElevatedButton(
              onPressed: _saving ? null : _next,
              style: ElevatedButton.styleFrom(
                backgroundColor: _kIndigoDark,
                foregroundColor: CkColors.neutral0,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
                        Text(
                          isLast ? 'Crear cliente' : 'Siguiente',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          isLast
                              ? HugeIcons.strokeRoundedCheckmarkCircle02
                              : HugeIcons.strokeRoundedArrowRight01,
                          size: 18,
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Reusable bits ──────────────────────────────────────────────────────────

class _StepIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  const _StepIcon({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(icon, color: color, size: 26),
    );
  }
}

class _StepTitle extends StatelessWidget {
  final String text;
  const _StepTitle(this.text);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Text(
      text,
      style: TextStyle(fontFamily: 'GoogleSansFlex', 
        fontSize: 24,
        fontWeight: FontWeight.w800,
        color: isDark ? CkColors.neutral0 : CkColors.black87,
        height: 1.1,
      ),
    );
  }
}

class _StepSub extends StatelessWidget {
  final String text;
  const _StepSub(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        text,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 14,
          color: CkColors.neutral500,
          height: 1.4,
        ),
      ),
    );
  }
}

class _WizardField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboardType;
  final int maxLines;
  final bool autofocus;
  final bool isDark;
  final ValueChanged<String>? onChanged;
  final IconData? prefixIcon;

  const _WizardField({
    required this.label,
    required this.controller,
    required this.isDark,
    this.hint,
    this.keyboardType,
    this.maxLines = 1,
    this.autofocus = false,
    this.onChanged,
    this.prefixIcon,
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
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 15, fontWeight: FontWeight.w500),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral400, fontSize: 14),
            prefixIcon: prefixIcon != null
                ? Icon(prefixIcon, size: 18, color: CkColors.neutral500)
                : null,
            filled: true,
            fillColor: isDark ? CkColors.neutral0.withValues(alpha: 0.04) : CkColors.neutral0,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral300,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral300,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: _kIndigo, width: 2),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          ),
        ),
      ],
    );
  }
}
