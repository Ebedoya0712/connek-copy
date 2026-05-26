import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';

import '../../providers/api_keys_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Single, immutable API key view for the business owner.
///
/// The product is "una key por negocio, gratis, no cambia nunca". That
/// rules out create / rotate / revoke flows: there's only one card
/// here, with the `key_id` and the `secret` always visible (gated by
/// the same JWT the rest of the app uses), each next to a copy button.
class BusinessApiKeysWidget extends ConsumerStatefulWidget {
  const BusinessApiKeysWidget({super.key, required this.businessId});

  final int businessId;

  @override
  ConsumerState<BusinessApiKeysWidget> createState() =>
      _BusinessApiKeysWidgetState();
}

class _BusinessApiKeysWidgetState
    extends ConsumerState<BusinessApiKeysWidget> {
  bool _secretVisible = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral100;
    final card = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final bdr = isDark
        ? CkColors.neutral0.withValues(alpha: 0.07)
        : CkColors.neutral1000.withValues(alpha: 0.06);

    final keyAsync = ref.watch(businessApiKeyProvider(widget.businessId));

    return Material(
      color: bg,
      child: SafeArea(
        child: Column(
          children: [
            _Header(isDark: isDark),
            Expanded(
              child: keyAsync.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (e, _) => _ErrorView(
                  error: e,
                  isDark: isDark,
                  onRetry: () => ref.invalidate(
                    businessApiKeyProvider(widget.businessId),
                  ),
                ),
                data: (k) => RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(businessApiKeyProvider(widget.businessId));
                  },
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
                    children: [
                      _IntroBanner(isDark: isDark, card: card, bdr: bdr),
                      const SizedBox(height: 18),
                      _ApiKeyCard(
                        keyId: k['key_id']?.toString() ?? '',
                        secret: k['secret']?.toString() ?? '',
                        secretVisible: _secretVisible,
                        onToggleVisibility: () => setState(
                          () => _secretVisible = !_secretVisible,
                        ),
                        isDark: isDark,
                        card: card,
                        bdr: bdr,
                      ),
                      const SizedBox(height: 18),
                      _DocsBanner(isDark: isDark, card: card, bdr: bdr),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Sub-widgets ──────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header({required this.isDark});
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 14, 4),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.of(context).maybePop(),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(
                HugeIcons.strokeRoundedArrowLeft01,
                size: 22,
                color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
              ),
            ),
          ),
          const SizedBox(width: 2),
          Text(
            'API Key',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
            ),
          ),
        ],
      ),
    );
  }
}

class _IntroBanner extends StatelessWidget {
  const _IntroBanner({
    required this.isDark,
    required this.card,
    required this.bdr,
  });

  final bool isDark;
  final Color card;
  final Color bdr;

  @override
  Widget build(BuildContext context) {
    final muted = (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(alpha: 0.65);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: bdr),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                HugeIcons.strokeRoundedCode,
                size: 18,
                color: CkColors.secondary500,
              ),
              const SizedBox(width: 8),
              Text(
                'Tu API key de Connek',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Servicio gratuito. Una sola key por negocio — no cambia nunca. '
            'Úsala desde tu sitio web o tu CRM para registrar clientes, leer '
            'servicios, crear bookings con pago, y conversar con tu Greg.',
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12.5, height: 1.4, color: muted),
          ),
        ],
      ),
    );
  }
}

class _ApiKeyCard extends StatelessWidget {
  const _ApiKeyCard({
    required this.keyId,
    required this.secret,
    required this.secretVisible,
    required this.onToggleVisibility,
    required this.isDark,
    required this.card,
    required this.bdr,
  });

  final String keyId;
  final String secret;
  final bool secretVisible;
  final VoidCallback onToggleVisibility;
  final bool isDark;
  final Color card;
  final Color bdr;

  @override
  Widget build(BuildContext context) {
    final fg = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final muted = fg.withValues(alpha: 0.55);
    final masked = secret.isEmpty
        ? ''
        : '${'•' * 8}${secret.substring(secret.length - 4)}';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: bdr),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Key ID ───────────────────────────────────────────────────
          Text(
            'KEY ID',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: muted,
            ),
          ),
          const SizedBox(height: 6),
          _CopyRow(
            value: keyId,
            displayValue: keyId,
            isDark: isDark,
            successText: 'Key ID copiado',
          ),

          const SizedBox(height: 16),

          // ── Secret (toggle visibility) ───────────────────────────────
          Row(
            children: [
              Text(
                'SECRET',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: muted,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: onToggleVisibility,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4, vertical: 2,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        secretVisible
                            ? HugeIcons.strokeRoundedViewOff
                            : HugeIcons.strokeRoundedView,
                        size: 14,
                        color: muted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        secretVisible ? 'Ocultar' : 'Ver',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _CopyRow(
            value: secret,
            displayValue: secretVisible ? secret : masked,
            isDark: isDark,
            successText: 'Secret copiado',
          ),

          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: CkColors.warning500.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                const Icon(
                  HugeIcons.strokeRoundedAlert02,
                  size: 14,
                  color: CkColors.warning700,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Trata el secret como una contraseña. Nunca lo pongas en '
                    'JavaScript de browser ni lo subas a un repo público.',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 11.5,
                      height: 1.35,
                      color: CkColors.warning700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CopyRow extends StatelessWidget {
  const _CopyRow({
    required this.value,
    required this.displayValue,
    required this.isDark,
    required this.successText,
  });

  final String value;
  final String displayValue;
  final bool isDark;
  final String successText;

  @override
  Widget build(BuildContext context) {
    final tone = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tone.withValues(alpha: 0.06)),
      ),
      child: Row(
        children: [
          Expanded(
            child: SelectableText(
              displayValue,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
              ),
            ),
          ),
          GestureDetector(
            onTap: () {
              Clipboard.setData(ClipboardData(text: value));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(successText)),
              );
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Icon(
                HugeIcons.strokeRoundedCopy01,
                size: 18,
                color: tone.withValues(alpha: 0.55),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DocsBanner extends StatelessWidget {
  const _DocsBanner({
    required this.isDark,
    required this.card,
    required this.bdr,
  });

  final bool isDark;
  final Color card;
  final Color bdr;

  @override
  Widget build(BuildContext context) {
    final muted = (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(alpha: 0.62);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: bdr),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Cómo se usa',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Cada request a /api/v1/* lleva tres headers:',
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12.5, height: 1.4, color: muted),
          ),
          const SizedBox(height: 8),
          _DocLine('X-Connek-Key-Id', 'Tu key id de arriba', isDark: isDark),
          _DocLine(
            'X-Connek-Timestamp',
            'Unix seconds (±5 min)',
            isDark: isDark,
          ),
          _DocLine(
            'X-Connek-Signature',
            'HMAC-SHA256(secret, "method\\npath\\nts\\nsha256(body)")',
            isDark: isDark,
          ),
          const SizedBox(height: 10),
          Text(
            'Llama siempre desde tu backend, nunca desde el navegador.',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 12,
              fontStyle: FontStyle.italic,
              color: muted,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Error view ───────────────────────────────────────────────────────────────

class _ErrorView extends StatelessWidget {
  const _ErrorView({
    required this.error,
    required this.isDark,
    required this.onRetry,
  });

  final Object error;
  final bool isDark;
  final VoidCallback onRetry;

  /// Map known backend errors → friendly title + actionable hint. Anything
  /// that doesn't match falls through to the raw message so devs can still
  /// see what happened.
  ({String title, String hint}) _friendly(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('relation') && lower.contains('does not exist')) {
      return (
        title: 'Falta aplicar la migración SQL',
        hint:
            'La tabla api_keys aún no existe. Aplica la migración '
            '042_api_keys.sql en Supabase SQL Editor y recarga.',
      );
    }
    if (lower.contains('api_key_enc_key')) {
      return (
        title: 'Falta API_KEY_ENC_KEY en el servidor',
        hint:
            'El backend no tiene la clave maestra para cifrar el secret. '
            'Genera una con `openssl rand -base64 32` y configúrala en el '
            'host (Heroku / .env) antes de reintentar.',
      );
    }
    if (lower.contains('sesión') || lower.contains('unauthorized')) {
      return (
        title: 'Sesión expirada',
        hint: 'Cierra sesión y vuelve a entrar.',
      );
    }
    if (lower.contains('not the owner') || lower.contains('not found')) {
      return (
        title: 'No eres el dueño de este negocio',
        hint:
            'Solo el dueño puede ver la API key. Cambia al negocio correcto '
            'desde el selector de cuentas.',
      );
    }
    if (lower.contains('http exception')) {
      return (
        title: 'Error del servidor',
        hint:
            'El backend rechazó la solicitud. Verifica que la migración '
            '042_api_keys.sql esté aplicada y que API_KEY_ENC_KEY esté '
            'configurada.',
      );
    }
    return (title: 'Error inesperado', hint: '');
  }

  @override
  Widget build(BuildContext context) {
    final raw = error.toString();
    final f = _friendly(raw);
    final fg = isDark ? CkColors.neutral0 : CkColors.neutral1000;

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: CkColors.error500.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: CkColors.error500.withValues(alpha: 0.30),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    HugeIcons.strokeRoundedAlert02,
                    size: 20,
                    color: CkColors.error500,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      f.title,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: CkColors.error500,
                      ),
                    ),
                  ),
                ],
              ),
              if (f.hint.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  f.hint,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13,
                    height: 1.4,
                    color: fg.withValues(alpha: 0.75),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  ElevatedButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh, size: 16),
                    label: const Text('Reintentar'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: CkColors.error500,
                      foregroundColor: CkColors.neutral0,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Raw detail — collapsed by default, expanded for debugging.
        Theme(
          data: Theme.of(context).copyWith(
            dividerColor: Colors.transparent,
          ),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(
              'Detalle técnico',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 12,
                color: fg.withValues(alpha: 0.5),
              ),
            ),
            children: [
              SelectableText(
                raw,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DocLine extends StatelessWidget {
  const _DocLine(this.header, this.desc, {required this.isDark});
  final String header;
  final String desc;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '• ',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              color: (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(alpha: 0.5),
            ),
          ),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 12.5,
                  height: 1.4,
                  color: (isDark ? CkColors.neutral0 : CkColors.neutral1000)
                      .withValues(alpha: 0.78),
                ),
                children: [
                  TextSpan(
                    text: header,
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                  const TextSpan(text: ' — '),
                  TextSpan(text: desc),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
