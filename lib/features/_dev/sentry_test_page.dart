import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import 'package:connek_frontend/bootstrap/sentry_bootstrap.dart';
import 'package:connek_frontend/core/logger/app_logger.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Pantalla de diagnostico para verificar la integracion con Sentry.
///
/// Acceso: navegar a `/dev/sentry-test` (no esta en ningun menu — solo
/// invocable via URL desde el browser o un deep link). Cada boton
/// dispara un evento de un nivel distinto y confirma con un SnackBar
/// que el evento fue enviado.
///
/// Despues de tap-ear: los eventos aparecen en
/// `https://connekca.sentry.io/issues/?project=flutter` en 1-3 minutos.
///
/// Cuando ya no se necesite, esta pantalla se puede eliminar — tambien
/// la ruta en `routes/route_paths.dart`.
class SentryTestPage extends StatefulWidget {
  const SentryTestPage({super.key});

  @override
  State<SentryTestPage> createState() => _SentryTestPageState();
}

class _SentryTestPageState extends State<SentryTestPage> {
  String? _lastAction;

  void _toast(String msg) {
    setState(() => _lastAction = msg);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        duration: const Duration(seconds: 4),
        backgroundColor: CkColors.primary500,
      ));
  }

  void _testInfo() {
    AppLogger.info(
      'Sentry test: info from /dev/sentry-test',
      context: {'where': 'sentry_test_page', 'level': 'info'},
    );
    _toast('✓ info enviado a Sentry');
  }

  void _testWarn() {
    AppLogger.warn(
      'Sentry test: warning from /dev/sentry-test',
      context: {'where': 'sentry_test_page', 'level': 'warn'},
    );
    _toast('⚠️  warning enviado a Sentry');
  }

  void _testError() {
    AppLogger.error(
      'Sentry test: error from /dev/sentry-test',
      error: StateError('Error de prueba — verificar Sentry setup'),
      stackTrace: StackTrace.current,
      context: {'where': 'sentry_test_page', 'level': 'error'},
    );
    _toast('🔴 error enviado a Sentry');
  }

  Future<void> _testCaptureMessage() async {
    // Llamada directa al SDK por si AppLogger fallara silenciosamente.
    // Si esto SI llega y AppLogger no, sabemos que el bug esta en
    // AppLogger. Si ninguno llega, el bug esta en Sentry.init.
    await Sentry.captureMessage(
      'Sentry test: direct captureMessage from /dev/sentry-test',
      level: SentryLevel.info,
    );
    _toast('📤 captureMessage directo enviado');
  }

  void _testUncaught() {
    // Excepcion sin try/catch — la captura `FlutterError.onError`
    // global que ya esta cableado a Sentry. Util para verificar que
    // crashes reales tambien se reportan.
    throw StateError('Excepcion no capturada — debe llegar a Sentry via FlutterError.onError');
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final enabled = SentryBootstrap.enabled;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sentry Test'),
        backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
      ),
      backgroundColor:
          isDark ? CkBnk.bnk1 : CkColors.neutral50,
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // ── Status ──────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: enabled
                  ? CkColors.success500.withValues(alpha: 0.15)
                  : CkColors.error500.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: enabled
                    ? CkColors.success500
                    : CkColors.error500,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  enabled
                      ? HugeIcons.strokeRoundedTick01
                      : HugeIcons.strokeRoundedAlert01,
                  color: enabled
                      ? CkColors.success500
                      : CkColors.error500,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    enabled
                        ? 'Sentry inicializado (DSN cargado, listo para enviar)'
                        : 'Sentry NO inicializado (revisar SENTRY_DSN en .env)',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontWeight: FontWeight.w600,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // ── Test buttons ────────────────────────────────────────
          Text(
            'Disparar eventos de prueba',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Cada botón envía 1 evento a Sentry. Aparecen en el '
            'dashboard 1-3 minutos después.',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 13,
              color: isDark ? CkColors.white60 : CkColors.black54,
            ),
          ),
          const SizedBox(height: 16),

          _TestButton(
            icon: HugeIcons.strokeRoundedInformationCircle,
            color: CkColors.info500,
            label: 'Test info',
            description: 'AppLogger.info → event con level=info',
            onTap: enabled ? _testInfo : null,
          ),
          const SizedBox(height: 10),
          _TestButton(
            icon: HugeIcons.strokeRoundedAlert02,
            color: CkColors.warning500,
            label: 'Test warn',
            description: 'AppLogger.warn → event con level=warning',
            onTap: enabled ? _testWarn : null,
          ),
          const SizedBox(height: 10),
          _TestButton(
            icon: HugeIcons.strokeRoundedAlert01,
            color: CkColors.error500,
            label: 'Test error',
            description: 'AppLogger.error → issue con stack trace',
            onTap: enabled ? _testError : null,
          ),
          const SizedBox(height: 10),
          _TestButton(
            icon: HugeIcons.strokeRoundedSent,
            color: CkColors.secondary500,
            label: 'Test captureMessage directo',
            description: 'Bypassea AppLogger — pega directo al SDK',
            onTap: enabled ? _testCaptureMessage : null,
          ),
          const SizedBox(height: 10),
          _TestButton(
            icon: HugeIcons.strokeRoundedRotate01,
            color: CkColors.error600,
            label: 'Throw uncaught (peligroso)',
            description: 'Lanza StateError sin try/catch. Lo agarra '
                'FlutterError.onError. Pinta pantalla roja un instante.',
            onTap: enabled ? _testUncaught : null,
          ),

          if (_lastAction != null) ...[
            const SizedBox(height: 24),
            Text(
              'Última acción: $_lastAction',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 12,
                color: isDark ? CkColors.white70 : CkColors.black54,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TestButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String description;
  final VoidCallback? onTap;

  const _TestButton({
    required this.icon,
    required this.color,
    required this.label,
    required this.description,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? CkColors.neutral0.withValues(alpha: 0.04) : CkColors.neutral0,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.1)
                : CkColors.neutral1000.withValues(alpha: 0.08),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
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
                      color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    ),
                  ),
                  Text(
                    description,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12,
                      color: isDark ? CkColors.white60 : CkColors.black54,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              HugeIcons.strokeRoundedArrowRight01,
              size: 18,
              color: isDark ? CkColors.white38 : CkColors.black38,
            ),
          ],
        ),
      ),
    );
  }
}
