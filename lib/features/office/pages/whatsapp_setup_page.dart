import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/network/api_client.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Page root
// ─────────────────────────────────────────────────────────────────────────────

class WhatsAppSetupPage extends ConsumerStatefulWidget {
  final int businessId;
  final bool sendSummaryOnOpen;

  const WhatsAppSetupPage({
    super.key,
    required this.businessId,
    this.sendSummaryOnOpen = false,
  });

  @override
  ConsumerState<WhatsAppSetupPage> createState() => _WhatsAppSetupPageState();
}

enum _Flow { setup, connecting, connected }

class _WhatsAppSetupPageState extends ConsumerState<WhatsAppSetupPage> {
  _Flow _flow = _Flow.setup;

  final _phoneCtrl = TextEditingController();
  bool _loading = false;
  bool _sendingSummary = false;
  String _connectedPhone = '';
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _checkAlreadyConnected();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _phoneCtrl.dispose();
    super.dispose();
  }

  // ── Check if already connected ────────────────────────────────────────────

  Future<void> _checkAlreadyConnected() async {
    try {
      final resp = await ref.read(apiClientProvider).get('/whatsapp/status/${widget.businessId}');
      final connected = resp['data']?['connected'] as bool? ?? false;
      if (connected && mounted) {
        setState(() {
          _connectedPhone = resp['data']?['phone']?.toString() ?? '';
          _flow = _Flow.connected;
        });
        if (widget.sendSummaryOnOpen) _sendSummary();
      }
    } catch (_) {}
  }

  // ── Connect: get OAuth URL → open browser → poll ─────────────────────────

  Future<void> _connect() async {
    final phone = _phoneCtrl.text.trim();
    setState(() => _loading = true);
    try {
      final api = ref.read(apiClientProvider);
      final resp = await api.get(
        '/whatsapp/auth-url/${widget.businessId}',
        queryParameters: {'summary_phone': phone},
      );

      if (!mounted) return;
      if (resp['success'] != true) {
        _snack(resp['error']?.toString() ?? 'Error al obtener la URL', isError: true);
        return;
      }

      final url = resp['data']?['url'] as String?;
      if (url == null) {
        _snack('URL inválida del servidor', isError: true);
        return;
      }

      // Abrir en el navegador del dispositivo
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

      // Mostrar pantalla de espera y comenzar polling
      setState(() {
        _connectedPhone = phone;
        _flow = _Flow.connecting;
      });
      _startPolling();
    } catch (e) {
      if (mounted) _snack('Error: $e', isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      try {
        final resp = await ref.read(apiClientProvider)
            .get('/whatsapp/status/${widget.businessId}');
        final connected = resp['data']?['connected'] as bool? ?? false;
        if (connected && mounted) {
          _pollTimer?.cancel();
          final phone = resp['data']?['phone']?.toString() ?? _connectedPhone;
          setState(() {
            _connectedPhone = phone;
            _flow = _Flow.connected;
          });
        }
      } catch (_) {}
    });
  }

  // ── Disconnect ────────────────────────────────────────────────────────────

  Future<void> _disconnect() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Desconectar WhatsApp'),
        content: const Text('El bot dejará de responder mensajes en WhatsApp.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: CkColors.error500),
            child: const Text('Desconectar', style: TextStyle(color: CkColors.neutral0)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(apiClientProvider).delete('/whatsapp/disconnect/${widget.businessId}');
      if (mounted) setState(() { _flow = _Flow.setup; _connectedPhone = ''; });
    } catch (e) {
      if (mounted) _snack('Error: $e', isError: true);
    }
  }

  // ── Summary ───────────────────────────────────────────────────────────────

  Future<void> _sendSummary() async {
    setState(() => _sendingSummary = true);
    try {
      final resp = await ref.read(apiClientProvider).post('/whatsapp/send-summary', body: {
        'business_id': widget.businessId,
      });
      if (!mounted) return;
      _snack(
        resp['success'] == true ? '📊 Resumen enviado a tu WhatsApp' : (resp['error']?.toString() ?? 'No se pudo enviar'),
        isError: resp['success'] != true,
      );
    } catch (e) {
      if (mounted) _snack('Error: $e', isError: true);
    } finally {
      if (mounted) setState(() => _sendingSummary = false);
    }
  }

  void _snack(String msg, {required bool isError}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: isError ? CkColors.error700 : CkColors.success500,
      behavior: SnackBarBehavior.floating,
    ));
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Row(children: [
          _WALogo(),
          SizedBox(width: 10),
          Text('WhatsApp Business'),
        ]),
        elevation: 0,
        backgroundColor: Colors.transparent,
        leading: _flow == _Flow.connecting
            ? IconButton(
                icon: const Icon(HugeIcons.strokeRoundedArrowLeft01),
                onPressed: () {
                  _pollTimer?.cancel();
                  setState(() => _flow = _Flow.setup);
                },
              )
            : null,
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: switch (_flow) {
          _Flow.setup      => _SetupStep(
              key: const ValueKey('setup'),
              controller: _phoneCtrl,
              loading: _loading,
              onConnect: _connect,
            ),
          _Flow.connecting => _ConnectingStep(
              key: const ValueKey('connecting'),
              phone: _connectedPhone,
              onCancel: () {
                _pollTimer?.cancel();
                setState(() => _flow = _Flow.setup);
              },
            ),
          _Flow.connected  => _ConnectedScreen(
              key: const ValueKey('connected'),
              phone: _connectedPhone,
              onDisconnect: _disconnect,
              onSendSummary: _sendSummary,
              sendingSummary: _sendingSummary,
            ),
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Pantalla 1 — Setup: ingresa número y conecta
// ─────────────────────────────────────────────────────────────────────────────

class _SetupStep extends StatelessWidget {
  final TextEditingController controller;
  final bool loading;
  final VoidCallback onConnect;

  const _SetupStep({
    super.key,
    required this.controller,
    required this.loading,
    required this.onConnect,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const _WALogo(size: 80),
          const SizedBox(height: 24),
          Text(
            'Conecta tu WhatsApp Business',
            style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          Text(
            'Meta te enviará un SMS para verificar tu número.\nSolo tarda 2 minutos.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.5,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 36),

          // ── Cómo funciona ──────────────────────────────────────────────
          _StepRow(
            number: '1',
            color: CkColors.success500,
            text: 'Ingresa tu número (para recibir resúmenes)',
          ),
          const SizedBox(height: 10),
          _StepRow(
            number: '2',
            color: CkColors.success500,
            text: 'Toca "Conectar" — se abre una ventana de Meta',
          ),
          const SizedBox(height: 10),
          _StepRow(
            number: '3',
            color: CkColors.success500,
            text: 'Inicia sesión en Facebook y verifica el SMS',
          ),
          const SizedBox(height: 10),
          _StepRow(
            number: '4',
            color: CkColors.success500,
            text: '¡Listo! El bot responde automáticamente 24/7',
          ),
          const SizedBox(height: 32),

          // ── Campo de teléfono ──────────────────────────────────────────
          TextField(
            controller: controller,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              labelText: 'Tu número de WhatsApp (opcional)',
              hintText: '15141234567',
              helperText: 'Para recibir el resumen diario en WhatsApp',
              prefixIcon: const Icon(HugeIcons.strokeRoundedCall, size: 20, color: CkColors.success500),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: CkColors.success500, width: 2),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            ),
          ),
          const SizedBox(height: 28),

          SizedBox(
            width: double.infinity,
            height: 56,
            child: FilledButton.icon(
              onPressed: loading ? null : onConnect,
              style: FilledButton.styleFrom(
                backgroundColor: CkColors.success500,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              icon: loading
                  ? const SizedBox(
                      width: 20, height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: CkColors.neutral0),
                    )
                  : const Icon(HugeIcons.strokeRoundedMessage01, color: CkColors.neutral0),
              label: Text(
                loading ? 'Iniciando…' : 'Conectar WhatsApp',
                style: const TextStyle(
                  color: CkColors.neutral0, fontSize: 16, fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Pantalla 2 — Esperando que el usuario complete el OAuth en el browser
// ─────────────────────────────────────────────────────────────────────────────

class _ConnectingStep extends StatelessWidget {
  final String phone;
  final VoidCallback onCancel;
  const _ConnectingStep({super.key, required this.phone, required this.onCancel});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 40),
      child: Column(
        children: [
          const SizedBox(height: 24),
          SizedBox(
            width: 80, height: 80,
            child: CircularProgressIndicator(
              strokeWidth: 5,
              color: CkColors.success500,
              backgroundColor: theme.dividerColor,
            ),
          ),
          const SizedBox(height: 28),
          Text(
            'Esperando verificación',
            style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          Text(
            'Completa los pasos en la ventana que se abrió.\nMeta te enviará un SMS con un código.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.6,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: CkColors.success500.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: CkColors.success500.withValues(alpha: 0.25)),
            ),
            child: Row(
              children: [
                const Icon(HugeIcons.strokeRoundedInformationCircle, color: CkColors.success500, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Esta pantalla se actualizará automáticamente cuando termines.',
                    style: theme.textTheme.bodySmall?.copyWith(color: CkColors.success800),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
          OutlinedButton(
            onPressed: onCancel,
            style: OutlinedButton.styleFrom(
              side: BorderSide(color: theme.colorScheme.outline),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Pantalla 3 — Conectado
// ─────────────────────────────────────────────────────────────────────────────

class _ConnectedScreen extends StatelessWidget {
  final String phone;
  final VoidCallback onDisconnect;
  final VoidCallback onSendSummary;
  final bool sendingSummary;

  const _ConnectedScreen({
    super.key,
    required this.phone,
    required this.onDisconnect,
    required this.onSendSummary,
    required this.sendingSummary,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
      child: Column(
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: CkColors.success500.withValues(alpha: 0.1),
              border: Border.all(color: CkColors.success500, width: 2.5),
            ),
            child: const Icon(HugeIcons.strokeRoundedCheckmarkCircle01, size: 56, color: CkColors.success500),
          ),
          const SizedBox(height: 20),
          Text(
            '¡WhatsApp Conectado!',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: const Color(0xFF128C7E),
            ),
            textAlign: TextAlign.center,
          ),
          if (phone.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '+$phone',
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'El bot Luci está respondiendo automáticamente.',
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 40),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: FilledButton.icon(
              onPressed: sendingSummary ? null : onSendSummary,
              style: FilledButton.styleFrom(
                backgroundColor: CkColors.success500,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              icon: sendingSummary
                  ? const SizedBox(width: 20, height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: CkColors.neutral0))
                  : const Icon(HugeIcons.strokeRoundedFile01, color: CkColors.neutral0),
              label: Text(
                sendingSummary ? 'Enviando…' : 'Enviar resumen ahora',
                style: const TextStyle(
                  color: CkColors.neutral0, fontSize: 15, fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: OutlinedButton.icon(
              onPressed: onDisconnect,
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: theme.colorScheme.error.withValues(alpha: 0.5)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              icon: Icon(HugeIcons.strokeRoundedLink01, color: theme.colorScheme.error, size: 18),
              label: Text('Desconectar', style: TextStyle(color: theme.colorScheme.error)),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Widgets de ayuda
// ─────────────────────────────────────────────────────────────────────────────

class _StepRow extends StatelessWidget {
  final String number;
  final Color color;
  final String text;
  const _StepRow({required this.number, required this.color, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 26, height: 26,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: Center(
            child: Text(number,
                style: const TextStyle(
                    color: CkColors.neutral0, fontWeight: FontWeight.w800, fontSize: 13)),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ),
      ],
    );
  }
}

class _WALogo extends StatelessWidget {
  final double size;
  const _WALogo({this.size = 32});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [CkColors.success800, CkColors.success500],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Icon(HugeIcons.strokeRoundedMessage01, size: size * 0.55, color: CkColors.neutral0),
    );
  }
}
