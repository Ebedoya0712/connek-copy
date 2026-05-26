import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';

import '../services/security_service.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Dialog reutilizable para verificación 2FA.
/// Sigue el mismo patrón visual que el dialog de aceptar invitación staff.
///
/// Returns:
/// - `true`  → código verificado correctamente
/// - `false` → cancelado
/// - `null`  → cerrado sin acción (equivalente a cancelar)
class TwoFactorDialog extends ConsumerStatefulWidget {
  final String? title;
  final String? description;
  final bool autoSendCode;

  const TwoFactorDialog({
    super.key,
    this.title,
    this.description,
    this.autoSendCode = true,
  });

  /// Helper para mostrar el dialog. Devuelve true si el código se verificó.
  static Future<bool> show(
    BuildContext context, {
    String? title,
    String? description,
    bool autoSendCode = true,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => TwoFactorDialog(
        title: title,
        description: description,
        autoSendCode: autoSendCode,
      ),
    );
    return ok == true;
  }

  @override
  ConsumerState<TwoFactorDialog> createState() => _TwoFactorDialogState();
}

class _TwoFactorDialogState extends ConsumerState<TwoFactorDialog> {
  final _codeCtrl = TextEditingController();
  bool _sending = false;
  bool _codeSent = false;
  bool _verifying = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.autoSendCode) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _sendCode());
    }
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (_sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    final svc = ref.read(securityServiceProvider);
    final ok = await svc.sendTwoFactorCode();
    if (!mounted) return;
    setState(() {
      _sending = false;
      if (ok) {
        _codeSent = true;
      } else {
        _error = 'No se pudo enviar el código. Intenta de nuevo.';
      }
    });
  }

  Future<void> _verify() async {
    final code = _codeCtrl.text.trim();
    if (code.length != 6) {
      setState(() => _error = 'El código debe tener 6 dígitos');
      return;
    }
    setState(() {
      _verifying = true;
      _error = null;
    });

    final svc = ref.read(securityServiceProvider);
    final res = await svc.verifyTwoFactorCode(code);

    if (!mounted) return;
    if (res.success) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _verifying = false;
        _error = res.error ?? 'Código incorrecto';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AlertDialog(
      backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: CkColors.primary500.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              HugeIcons.strokeRoundedShield01,
              size: 20,
              color: CkColors.primary500,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              widget.title ?? 'Verificación de 2 pasos',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
              ),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.description ??
                'Te enviamos un código de 6 dígitos a tu correo. Ingrésalo para continuar.',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 13,
              color: isDark ? CkColors.white60 : CkColors.black54,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 18),
          if (_sending && !_codeSent)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: CkColors.primary500,
                  ),
                ),
              ),
            )
          else
            TextField(
              controller: _codeCtrl,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              autofocus: true,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 28,
                fontWeight: FontWeight.w800,
                letterSpacing: 8,
                color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
              ),
              decoration: InputDecoration(
                counterText: '',
                hintText: '------',
                hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 28,
                  fontWeight: FontWeight.w300,
                  letterSpacing: 8,
                  color: isDark ? CkColors.white12 : CkColors.black12,
                ),
                filled: true,
                fillColor: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.05)
                    : CkColors.neutral1000.withValues(alpha: 0.03),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(
                    color: isDark ? CkColors.white12 : CkColors.black12,
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(
                    color: isDark ? CkColors.white12 : CkColors.black12,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide:
                      const BorderSide(color: CkColors.primary500, width: 2),
                ),
                errorText: _error,
              ),
            ),
          const SizedBox(height: 6),
          if (_codeSent && !_sending)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _sending || _verifying ? null : _sendCode,
                child: Text(
                  'Reenviar código',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: CkColors.primary500,
                  ),
                ),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _verifying ? null : () => Navigator.pop(context, false),
          child: Text(
            'Cancelar',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              color: isDark ? CkColors.white54 : CkColors.black45,
            ),
          ),
        ),
        TextButton(
          onPressed: _verifying || (_sending && !_codeSent) ? null : _verify,
          style: TextButton.styleFrom(
            backgroundColor: CkColors.primary500,
            foregroundColor: CkColors.neutral0,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: _verifying
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: CkColors.neutral0,
                  ),
                )
              : Text(
                  'Verificar',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700),
                ),
        ),
      ],
    );
  }
}
