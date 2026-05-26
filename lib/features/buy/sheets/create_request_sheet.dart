
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../../../features/auth/providers/accounts_provider.dart';
import '../../settings/providers/profile_provider.dart';
import '../providers/client_requests_provider.dart';
import '../services/client_requests_service.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';
import 'package:connek_frontend/core/ui/animations/animations.dart';

const _kBlue = CkColors.info500;
const _kMutedBg = CkColors.neutral100;

/// Modal wizard para crear un Request en steps.
/// Pasos:
///   1. ¿Qué servicio necesitas? (título)
///   2. Detalles (descripción)
///   3. Presupuesto y urgencia
///   4. Imágenes (opcional)
///   5. Resumen + crear
class CreateRequestSheet extends ConsumerStatefulWidget {
  const CreateRequestSheet({super.key});

  /// Abre el wizard a pantalla completa. Antes era un bottom sheet del 92%,
  /// pero el usuario podía descartarlo arrastrando hacia abajo y perder todo
  /// el progreso, además de que entraba "elevado" desde abajo. Una página
  /// fullscreen elimina ambas molestias y se descarta solo desde la X o el
  /// botón atrás (que pide confirmación si hay datos).
  static Future<bool?> show(BuildContext context) {
    return Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute<bool>(
        fullscreenDialog: true,
        builder: (_) => const CreateRequestSheet(),
      ),
    );
  }

  @override
  ConsumerState<CreateRequestSheet> createState() =>
      _CreateRequestSheetState();
}

class _CreateRequestSheetState extends ConsumerState<CreateRequestSheet> {
  static const int _totalSteps = 5;
  int _step = 0;
  bool _saving = false;

  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _budgetCtrl = TextEditingController();
  String _urgency = 'normal';
  final List<XFile> _files = [];
  // Parallel list of bytes para preview. Image.network(_files[i].path) no
  // funciona porque XFile.path es ruta local (nativo) o blob temporal (web)
  // — leemos los bytes una vez al seleccionar y los pintamos con Image.memory.
  final List<Uint8List> _fileBytes = [];

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _budgetCtrl.dispose();
    super.dispose();
  }

  // ── Validation ─────────────────────────────────────────────────────────────

  bool _canAdvance() {
    switch (_step) {
      case 0:
        return _titleCtrl.text.trim().length >= 5;
      case 1:
        return _descCtrl.text.trim().length >= 10;
      case 2:
        return !_budgetIsInvalid();
      default:
        return true;
    }
  }

  Future<void> _next() async {
    if (!_canAdvance()) {
      _snack(_validationMessage());
      return;
    }
    if (_step < _totalSteps - 1) {
      setState(() => _step++);
    } else {
      await _submit();
    }
  }

  void _back() {
    if (_step == 0) {
      _confirmAndClose();
    } else {
      setState(() => _step--);
    }
  }

  bool _hasUnsavedProgress() {
    return _titleCtrl.text.trim().isNotEmpty ||
        _descCtrl.text.trim().isNotEmpty ||
        _budgetCtrl.text.trim().isNotEmpty ||
        _files.isNotEmpty;
  }

  Future<void> _confirmAndClose() async {
    if (!_hasUnsavedProgress()) {
      Navigator.of(context).pop(false);
      return;
    }
    final shouldExit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Descartar solicitud?'),
        content: const Text(
          'Si sales ahora vas a perder todo lo que has escrito. '
          '¿Seguro que quieres salir?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Seguir editando'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: CkColors.error500),
            child: const Text('Descartar'),
          ),
        ],
      ),
    );
    if (shouldExit == true && mounted) {
      Navigator.of(context).pop(false);
    }
  }

  String _validationMessage() {
    switch (_step) {
      case 0:
        return 'El título debe tener al menos 5 caracteres.';
      case 1:
        return 'Describe lo que necesitas (mín. 10 caracteres).';
      case 2:
        if (_budgetCtrl.text.trim().isNotEmpty && _budgetCents() == null) {
          return 'Presupuesto inválido. Usa un número entre 0 y 10,000,000.';
        }
        return '';
      default:
        return '';
    }
  }

  void _snack(String msg, {Color? bg}) {
    if (msg.isEmpty) return;
    // El navbar inferior de la app vive en un Stack por encima del
    // contenido, así que un SnackBar default queda detrás de él. Lo
    // levantamos con un margin extra para que siempre se vea.
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        backgroundColor: bg,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 90),
      ),
    );
  }

  // ── Submit ─────────────────────────────────────────────────────────────────

  // Tope alto pero seguro: 10M en la moneda del negocio. Más que eso casi
  // siempre es typo del usuario, y por encima de ~9e15 los números pierden
  // precisión en Flutter Web (JS doubles), lo que rompe el backend.
  static const double _maxBudget = 10000000;

  int? _budgetCents() {
    final v = _budgetCtrl.text.trim();
    if (v.isEmpty) return null;
    final parsed = double.tryParse(v.replaceAll(',', '.'));
    if (parsed == null || parsed < 0 || parsed > _maxBudget) return null;
    return (parsed * 100).round();
  }

  bool _budgetIsInvalid() =>
      _budgetCtrl.text.trim().isNotEmpty && _budgetCents() == null;

  Future<void> _submit() async {
    final profile = ref.read(profileProvider).value;
    if (profile == null) {
      _snack('Debes iniciar sesión.');
      return;
    }

    setState(() => _saving = true);
    try {
      final service = ref.read(clientRequestsServiceProvider);
      final activeBiz = ref.read(activeBusinessProvider);
      final budget = _budgetCents();

      final body = <String, dynamic>{
        'client_id': profile.id,
        'title': _titleCtrl.text.trim(),
        'description': _descCtrl.text.trim(),
        'is_direct': false,
        if (activeBiz != null) 'obo_business_id': activeBiz.id,
        'urgency': switch (_urgency) {
          'flexible' => 'low',
          'normal' => 'medium',
          'urgent' => 'high',
          _ => 'medium',
        },
        if (budget != null) 'budget_max_cents': budget,
      };

      final files = <http.MultipartFile>[];
      for (int i = 0; i < _files.length; i++) {
        files.add(
          http.MultipartFile.fromBytes(
            'files',
            _fileBytes[i],
            filename: _files[i].name,
          ),
        );
      }

      final (ok, errorMsg) = await service.createRequest(body, files: files);
      if (!mounted) return;

      if (ok) {
        ref.invalidate(clientRequestsProvider);
        // Cerramos primero y mostramos la confirmación con la pantalla
        // destino ya en foco — así el SnackBar aparece sobre el navbar
        // del dashboard con el margin correcto.
        Navigator.of(context).pop(true);
      } else {
        setState(() => _saving = false);
        _snack(errorMsg ?? 'No se pudo crear la solicitud. Intenta de nuevo.');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _snack('Error: $e');
    }
  }

  // ── UI ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = Theme.of(context).scaffoldBackgroundColor;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_step > 0) {
          setState(() => _step--);
        } else {
          _confirmAndClose();
        }
      },
      child: Scaffold(
        backgroundColor: bg,
        body: SafeArea(
          child: CkPageEntry(
          child: Column(
            children: [
              _buildHeader(isDark),
              _buildProgress(isDark),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0.05, 0),
                        end: Offset.zero,
                      ).animate(anim),
                      child: child,
                    ),
                  ),
                  child: _buildStep(_step, isDark),
                ),
              ),
              _buildFooter(isDark),
            ],
          ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 14, 16, 8),
      child: Row(
        children: [
          IconButton(
            onPressed: _saving ? null : _back,
            icon: Icon(
              _step == 0
                  ? HugeIcons.strokeRoundedCancel01
                  : HugeIcons.strokeRoundedArrowLeft01,
              color: isDark ? CkColors.neutral0 : CkColors.black87,
            ),
          ),
          Expanded(
            child: Text(
              'Nueva solicitud',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: isDark ? CkColors.neutral0 : CkColors.neutral800,
              ),
            ),
          ),
          Text(
            'Paso ${_step + 1} de $_totalSteps',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isDark ? CkColors.white60 : CkColors.neutral500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgress(bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Row(
        children: List.generate(_totalSteps, (i) {
          final active = i <= _step;
          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: i < _totalSteps - 1 ? 4 : 0),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 280),
                height: 4,
                decoration: BoxDecoration(
                  color: active
                      ? _kBlue
                      : (isDark
                          ? CkColors.neutral0.withValues(alpha: 0.08)
                          : CkColors.neutral200),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildStep(int step, bool isDark) {
    // En nativo, Scaffold ya redimensiona el body para no taparse con el
    // teclado, entonces viewInsets.bottom dentro del body es 0 — sumarlo
    // al padding del scroll genera espacio doble y empuja el contenido
    // fuera de pantalla. Solo lo agregamos en web, donde el Scaffold no
    // siempre resize correctamente con el teclado del navegador.
    final keyboardInset =
        kIsWeb ? MediaQuery.viewInsetsOf(context).bottom : 0.0;
    return Padding(
      key: ValueKey(step),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      child: SingleChildScrollView(
        padding: EdgeInsets.only(bottom: 12 + keyboardInset),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            switch (step) {
              0 => _stepTitle(isDark),
              1 => _stepDescription(isDark),
              2 => _stepBudget(isDark),
              3 => _stepImages(isDark),
              _ => _stepReview(isDark),
            },
          ],
        ),
      ),
    );
  }

  // ── Step 1: Título ─────────────────────────────────────────────────────────

  Widget _stepTitle(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _StepIcon(icon: HugeIcons.strokeRoundedSparkles, color: _kBlue),
        const SizedBox(height: 18),
        _StepTitle('¿Qué servicio necesitas?', isDark: isDark),
        _StepSub(
            'Un título corto y claro. Ej: "Diseño de logo para mi negocio".',
            isDark: isDark),
        const SizedBox(height: 24),
        _Input(
          controller: _titleCtrl,
          hint: 'Ej. Diseño de página web',
          isDark: isDark,
          autofocus: true,
          onChanged: (_) => setState(() {}),
        ),
      ],
    );
  }

  // ── Step 2: Descripción ────────────────────────────────────────────────────

  Widget _stepDescription(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _StepIcon(
            icon: HugeIcons.strokeRoundedNote01, color: CkColors.secondary500),
        const SizedBox(height: 18),
        _StepTitle('Cuéntanos los detalles', isDark: isDark),
        _StepSub(
            'Mientras más contexto, mejor. Plazos, requisitos, estilo, etc.',
            isDark: isDark),
        const SizedBox(height: 24),
        _Input(
          controller: _descCtrl,
          hint: 'Describe el trabajo, plazos, requisitos…',
          maxLines: 8,
          isDark: isDark,
          onChanged: (_) => setState(() {}),
        ),
      ],
    );
  }

  // ── Step 3: Presupuesto + urgencia ─────────────────────────────────────────

  Widget _stepBudget(bool isDark) {
    final urgencies = [
      ('flexible', 'Flexible', '🌱', 'Sin prisa, busco buen precio.'),
      ('normal', 'Normal', '⚡', 'En las próximas 1-2 semanas.'),
      ('urgent', 'Urgente', '🔥', 'Necesito esto ya.'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _StepIcon(
            icon: HugeIcons.strokeRoundedDollarCircle,
            color: CkColors.success500),
        const SizedBox(height: 18),
        _StepTitle('Presupuesto y urgencia', isDark: isDark),
        _StepSub('Opcional, pero ayuda a recibir mejores propuestas.',
            isDark: isDark),
        const SizedBox(height: 24),

        Text(
          'Presupuesto máximo (opcional)',
          style: _labelStyle(isDark),
        ),
        const SizedBox(height: 6),
        _Input(
          controller: _budgetCtrl,
          hint: '500',
          keyboardType: TextInputType.number,
          isDark: isDark,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(8),
          ],
          onChanged: (_) => setState(() {}),
          prefix: Text('\$  ',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 16,
                  color: isDark ? CkColors.white60 : CkColors.neutral500)),
        ),
        if (_budgetIsInvalid()) ...[
          const SizedBox(height: 6),
          Text(
            'Presupuesto inválido. Máximo \$10,000,000.',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 12,
              color: CkColors.error500,
            ),
          ),
        ],
        const SizedBox(height: 22),

        Text('Urgencia', style: _labelStyle(isDark)),
        const SizedBox(height: 8),
        for (final u in urgencies) ...[
          _UrgencyTile(
            value: u.$1,
            label: u.$2,
            emoji: u.$3,
            sub: u.$4,
            selected: _urgency == u.$1,
            isDark: isDark,
            onTap: () => setState(() => _urgency = u.$1),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  // ── Step 4: Imágenes ───────────────────────────────────────────────────────

  Widget _stepImages(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _StepIcon(
            icon: HugeIcons.strokeRoundedImage02,
            color: CkColors.warning500),
        const SizedBox(height: 18),
        _StepTitle('Adjunta imágenes (opcional)', isDark: isDark),
        _StepSub('Referencias visuales, ejemplos, capturas, etc.',
            isDark: isDark),
        const SizedBox(height: 20),

        GestureDetector(
          onTap: () async {
            final picked = await ImagePicker().pickMultiImage(imageQuality: 85);
            if (picked.isEmpty || !mounted) return;
            final bytes = <Uint8List>[];
            for (final f in picked) {
              bytes.add(await f.readAsBytes());
            }
            if (!mounted) return;
            setState(() {
              _files.addAll(picked);
              _fileBytes.addAll(bytes);
            });
          },
          child: Container(
            height: 130,
            decoration: BoxDecoration(
              color: isDark ? CkBnk.bnk2 : _kMutedBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.08)
                    : CkColors.neutral200,
                style: BorderStyle.solid,
                width: 1.5,
              ),
            ),
            alignment: Alignment.center,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(HugeIcons.strokeRoundedAdd01,
                    size: 28,
                    color: isDark
                        ? CkColors.white60
                        : CkColors.neutral500),
                const SizedBox(height: 6),
                Text(
                  'Tap para agregar imágenes',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? CkColors.white60
                        : CkColors.neutral500,
                  ),
                ),
              ],
            ),
          ),
        ),

        if (_files.isNotEmpty) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (int i = 0; i < _files.length; i++)
                Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.memory(
                        _fileBytes[i],
                        width: 80,
                        height: 80,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => Container(
                          width: 80,
                          height: 80,
                          color: _kMutedBg,
                          child: const Icon(HugeIcons.strokeRoundedImage02),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 2,
                      right: 2,
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _files.removeAt(i);
                          _fileBytes.removeAt(i);
                        }),
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: const BoxDecoration(
                            color: CkColors.black87,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.close,
                              size: 14, color: CkColors.neutral0),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ],
    );
  }

  // ── Step 5: Resumen ────────────────────────────────────────────────────────

  Widget _stepReview(bool isDark) {
    final urgencyLabel = switch (_urgency) {
      'flexible' => 'Flexible',
      'urgent' => 'Urgente',
      _ => 'Normal',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _StepIcon(
            icon: HugeIcons.strokeRoundedCheckmarkCircle02,
            color: CkColors.success500),
        const SizedBox(height: 18),
        _StepTitle('Revisa y publica', isDark: isDark),
        _StepSub('Confirma que todo está correcto antes de enviar.',
            isDark: isDark),
        const SizedBox(height: 22),

        _ReviewCard(
          isDark: isDark,
          children: [
            _reviewRow('Título', _titleCtrl.text.trim(), isDark),
            _reviewRow('Descripción', _descCtrl.text.trim(), isDark,
                maxLines: 4),
            if (_budgetCtrl.text.trim().isNotEmpty)
              _reviewRow('Presupuesto', '\$${_budgetCtrl.text.trim()}', isDark),
            _reviewRow('Urgencia', urgencyLabel, isDark),
            if (_files.isNotEmpty)
              _reviewRow('Imágenes', '${_files.length} adjuntas', isDark),
          ],
        ),
      ],
    );
  }

  Widget _reviewRow(String label, String value, bool isDark,
      {int maxLines = 2}) {
    if (value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 12,
                color: isDark ? CkColors.white54 : CkColors.neutral500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isDark ? CkColors.neutral0 : CkColors.neutral800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  TextStyle _labelStyle(bool isDark) => TextStyle(fontFamily: 'GoogleSansFlex', 
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: isDark ? CkColors.white60 : CkColors.neutral500,
        letterSpacing: 0.3,
      );

  // ── Footer ─────────────────────────────────────────────────────────────────

  Widget _buildFooter(bool isDark) {
    final isLast = _step == _totalSteps - 1;
    final canGo = _canAdvance() && !_saving;

    // En nativo confiamos en Scaffold (resizeToAvoidBottomInset) para que
    // el teclado no tape el footer; solo respetamos el safe area. En web
    // forzamos a subirlo manualmente con viewInsets porque el navegador
    // móvil no siempre dispara el resize.
    final bottomInset =
        kIsWeb ? MediaQuery.viewInsetsOf(context).bottom : 0.0;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(
          20, 12, 20, 12 + (bottomInset > 0 ? bottomInset : safeBottom)),
      decoration: BoxDecoration(
        color: isDark ? CkColors.neutral1000 : CkColors.neutral0,
        border: Border(
          top: BorderSide(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.06)
                : CkColors.neutral100,
          ),
        ),
      ),
      child: Row(
        children: [
          if (_step > 0) ...[
            Expanded(
              child: OutlinedButton(
                onPressed: _saving ? null : _back,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  side: BorderSide(
                    color: isDark
                        ? CkColors.white10
                        : CkColors.neutral200,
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
            const SizedBox(width: 10),
          ],
          Expanded(
            flex: _step > 0 ? 2 : 1,
            child: ElevatedButton(
              onPressed: canGo ? _next : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: _kBlue,
                foregroundColor: CkColors.neutral0,
                disabledBackgroundColor: _kBlue.withValues(alpha: 0.4),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
                elevation: 0,
              ),
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation(CkColors.neutral0)),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          isLast ? 'Crear solicitud' : 'Siguiente',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 15, fontWeight: FontWeight.w700),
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
  final bool isDark;
  const _StepTitle(this.text, {required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(fontFamily: 'GoogleSansFlex', 
        fontSize: 22,
        fontWeight: FontWeight.w800,
        color: isDark ? CkColors.neutral0 : CkColors.neutral800,
        height: 1.15,
      ),
    );
  }
}

class _StepSub extends StatelessWidget {
  final String text;
  final bool isDark;
  const _StepSub(this.text, {required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        text,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 13,
          color: isDark ? CkColors.white60 : CkColors.neutral500,
          height: 1.4,
        ),
      ),
    );
  }
}

class _Input extends StatelessWidget {
  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboardType;
  final int maxLines;
  final bool autofocus;
  final bool isDark;
  final ValueChanged<String>? onChanged;
  final Widget? prefix;
  final List<TextInputFormatter>? inputFormatters;

  const _Input({
    required this.controller,
    required this.isDark,
    this.hint,
    this.keyboardType,
    this.maxLines = 1,
    this.autofocus = false,
    this.onChanged,
    this.prefix,
    this.inputFormatters,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      autofocus: autofocus,
      onChanged: onChanged,
      inputFormatters: inputFormatters,
      // 24 es el default-ish: lo justo para que el cursor no quede pegado
      // al borde inferior. Antes era 120 + viewInsets, lo que en nativo
      // (donde Scaffold ya maneja el teclado) empujaba el contenido tan
      // arriba que el ícono y el título se salían de pantalla.
      scrollPadding: EdgeInsets.only(
        bottom: 24 + (kIsWeb ? MediaQuery.viewInsetsOf(context).bottom : 0),
      ),
      style: TextStyle(fontFamily: 'GoogleSansFlex', 
        fontSize: 15,
        fontWeight: FontWeight.w500,
        color: isDark ? CkColors.neutral0 : CkColors.neutral800,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
          color: isDark ? CkColors.white38 : CkColors.neutral400,
          fontSize: 15,
        ),
        prefix: prefix,
        filled: true,
        fillColor: isDark ? CkBnk.bnk2 : _kMutedBg,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _kBlue, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
            horizontal: 16, vertical: 16),
      ),
    );
  }
}

class _UrgencyTile extends StatelessWidget {
  final String value;
  final String label;
  final String emoji;
  final String sub;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  const _UrgencyTile({
    required this.value,
    required this.label,
    required this.emoji,
    required this.sub,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? _kBlue.withValues(alpha: 0.10)
              : (isDark ? CkBnk.bnk2 : _kMutedBg),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? _kBlue.withValues(alpha: 0.45)
                : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Row(
          children: [
            Text(emoji, style: const TextStyle(fontSize: 22)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? _kBlue
                          : (isDark
                              ? CkColors.neutral0
                              : CkColors.neutral800),
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    sub,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12,
                      color: isDark
                          ? CkColors.white60
                          : CkColors.neutral500,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              const Icon(HugeIcons.strokeRoundedCheckmarkCircle02,
                  color: _kBlue, size: 20),
          ],
        ),
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  final List<Widget> children;
  final bool isDark;

  const _ReviewCard({required this.children, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk2 : _kMutedBg,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }
}
