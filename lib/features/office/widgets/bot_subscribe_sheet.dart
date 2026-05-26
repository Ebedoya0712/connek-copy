// ─── Bot Subscribe Sheet ─────────────────────────────────────────────────────
//
// Bottom sheet para suscribirse a un bot del marketplace.
// Flujo:
//   1. Muestra planes disponibles (monthly/yearly) con precios reales de Stripe
//   2. Lista métodos de pago del negocio (tarjetas guardadas)
//   3. Botón "Suscribirse" → POST /payments/subscribe/{bot} con multipart form
//
// Uso:
//   showModalBottomSheet(
//     context: context,
//     isScrollControlled: true,
//     backgroundColor: Colors.transparent,
//     builder: (_) => BotSubscribeSheet(bot: 'luci', botName: 'Luci'),
//   );
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:http/http.dart' as http;
import 'package:hugeicons/hugeicons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/api_config.dart';
import '../../../features/auth/providers/accounts_provider.dart';
import '../../../core/services/wallet_service.dart';
import '../providers/marketplace_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BotSubscribeSheet extends ConsumerStatefulWidget {
  final String bot;        // 'greg' | 'luci' | ...
  final String botName;    // 'Greg' | 'Luci' | ...
  const BotSubscribeSheet({super.key, required this.bot, required this.botName});

  @override
  ConsumerState<BotSubscribeSheet> createState() => _BotSubscribeSheetState();
}

class _BotSubscribeSheetState extends ConsumerState<BotSubscribeSheet> {
  String _plan = 'monthly';
  int? _paymentMethodId;
  List<Map<String, dynamic>> _methods = [];
  bool _loadingMethods = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadMethods();
  }

  Future<void> _loadMethods() async {
    final accounts = ref.read(accountsProvider).valueOrNull;
    if (accounts == null) {
      setState(() => _loadingMethods = false);
      return;
    }
    try {
      final service = ref.read(walletServiceProvider);
      final list = await service.getPaymentMethods(
        clientId: accounts.clientId,
        businessId: accounts.businessId,
      );
      if (!mounted) return;
      setState(() {
        _methods = list.cast<Map<String, dynamic>>();
        if (_methods.isNotEmpty) {
          final def = _methods.firstWhere(
            (m) => m['default_method'] == true,
            orElse: () => _methods.first,
          );
          _paymentMethodId = (def['id'] as num?)?.toInt();
        }
        _loadingMethods = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingMethods = false;
        _error = 'No se pudieron cargar métodos de pago: $e';
      });
    }
  }

  Future<void> _subscribe() async {
    final accounts = ref.read(accountsProvider).valueOrNull;
    final bizId = accounts?.businessId;
    if (bizId == null) {
      setState(() => _error = 'Debes seleccionar un negocio activo.');
      return;
    }
    if (_paymentMethodId == null) {
      setState(() => _error = 'Selecciona un método de pago.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final authToken = Supabase.instance.client.auth.currentSession?.accessToken;
      if (authToken == null) throw 'Sesión inválida';

      final uri = Uri.parse('${ApiConfig.baseUrl}/payments/subscribe/${widget.bot}');
      final req = http.MultipartRequest('POST', uri)
        ..headers['Authorization'] = 'Bearer $authToken'
        ..fields['business_id'] = bizId.toString()
        ..fields['plan_type'] = _plan
        ..fields['payment_method_id'] = _paymentMethodId.toString();

      final streamed = await req.send().timeout(const Duration(seconds: 20));
      final res = await http.Response.fromStream(streamed);

      if (res.statusCode != 200) {
        throw 'Error ${res.statusCode}: ${res.body}';
      }

      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Row(children: [
          const Icon(Icons.check_circle_rounded, color: CkColors.neutral0, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text('${widget.botName} activado correctamente',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600, color: CkColors.neutral0))),
        ]),
        backgroundColor: CkColors.success500,
        behavior: SnackBarBehavior.floating,
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final card = isDark ? CkBnk.bnk2 : CkColors.neutral100;
    final border = isDark ? CkBnk.bnk2 : CkColors.neutral200;
    final txt = isDark ? CkColors.neutral200 : CkColors.neutral800;
    final sub = isDark ? CkColors.neutral500 : CkColors.neutral500;
    const accent = CkColors.primary500;

    final entry = ref.watch(botPlansProvider(widget.bot));
    final monthly = entry?.monthly;
    final yearly = entry?.yearly;

    // Auto-seleccionar plan disponible: si solo hay yearly, usar yearly
    if (_plan == 'monthly' && monthly == null && yearly != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _plan == 'monthly') setState(() => _plan = 'yearly');
      });
    }

    final selectedPlan = _plan == 'monthly' ? monthly : yearly;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          // Drag handle
          Center(child: Container(
            width: 40, height: 4,
            decoration: BoxDecoration(color: border, borderRadius: BorderRadius.circular(2)),
          )),
          const SizedBox(height: 16),

          // Title
          Row(children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(HugeIcons.strokeRoundedRobotic, color: accent, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Contratar ${widget.botName}',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 18, fontWeight: FontWeight.w800, color: txt)),
                Text('Selecciona plan y método de pago',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: sub)),
              ],
            )),
          ]),
          const SizedBox(height: 20),

          // Plan selector — bot no disponible o sin planes configurados
          if (entry == null || !entry.available || !entry.hasPlans)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: card, borderRadius: BorderRadius.circular(12),
                border: Border.all(color: border),
              ),
              child: Text(
                'Este bot aún no está disponible para suscripción. Vuelve pronto.',
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: sub),
              ),
            )
          else ...[
            Row(children: [
              Expanded(child: _PlanCard(
                label: 'Mensual',
                price: monthly,
                selected: _plan == 'monthly',
                onTap: () => setState(() => _plan = 'monthly'),
                txt: txt, sub: sub, card: card, border: border, accent: accent,
              )),
              const SizedBox(width: 10),
              Expanded(child: _PlanCard(
                label: 'Anual',
                price: yearly,
                selected: _plan == 'yearly',
                onTap: () => setState(() => _plan = 'yearly'),
                txt: txt, sub: sub, card: card, border: border, accent: accent,
                badge: 'Ahorra',
              )),
            ]),
            const SizedBox(height: 18),

            // Payment methods
            Text('MÉTODO DE PAGO', style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 10, fontWeight: FontWeight.w700, color: sub, letterSpacing: 0.6)),
            const SizedBox(height: 8),
            if (_loadingMethods)
              Padding(padding: const EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator(color: accent, strokeWidth: 2)))
            else if (_methods.isEmpty)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: card, borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: border),
                ),
                child: Row(children: [
                  Icon(Icons.info_outline_rounded, color: sub, size: 18),
                  const SizedBox(width: 8),
                  Expanded(child: Text(
                    'No tienes métodos de pago. Agrega uno desde Wallet.',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: sub),
                  )),
                ]),
              )
            else
              ..._methods.map((m) {
                final id = (m['id'] as num?)?.toInt();
                final selected = id == _paymentMethodId;
                return GestureDetector(
                  onTap: () => setState(() => _paymentMethodId = id),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: selected ? accent.withValues(alpha: 0.08) : card,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: selected ? accent : border, width: selected ? 1.5 : 1),
                    ),
                    child: Row(children: [
                      Icon(Icons.credit_card_rounded,
                          color: selected ? accent : sub, size: 20),
                      const SizedBox(width: 10),
                      Expanded(child: Text(
                        '${m['brand'] ?? 'Tarjeta'} •••• ${m['last4'] ?? '????'}',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w600, color: txt),
                      )),
                      if (m['default_method'] == true)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text('Default',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, fontWeight: FontWeight.w700, color: accent)),
                        ),
                    ]),
                  ),
                );
              }),

            if (_error != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: CkColors.error500.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(_error!,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.error500)),
              ),
            ],
            const SizedBox(height: 18),

            // Subscribe button
            SizedBox(
              width: double.infinity, height: 50,
              child: FilledButton(
                onPressed: (_submitting || selectedPlan == null || _paymentMethodId == null)
                    ? null : _subscribe,
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: _submitting
                    ? const SizedBox(width: 20, height: 20,
                        child: CircularProgressIndicator(color: CkColors.neutral0, strokeWidth: 2))
                    : Text('Suscribirse',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 15, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  final String label;
  final BotPlan? price;
  final bool selected;
  final VoidCallback onTap;
  final Color txt, sub, card, border, accent;
  final String? badge;

  const _PlanCard({
    required this.label,
    required this.price,
    required this.selected,
    required this.onTap,
    required this.txt,
    required this.sub,
    required this.card,
    required this.border,
    required this.accent,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    final amount = price?.amount ?? 0;
    final currency = price?.currency ?? 'USD';
    final hasPrice = price != null;
    return GestureDetector(
      onTap: hasPrice ? onTap : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.08) : card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? accent : border, width: selected ? 1.5 : 1),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w700, color: sub)),
            if (badge != null) ...[
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: CkColors.success500.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(badge!, style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 8, fontWeight: FontWeight.w800, color: CkColors.success500)),
              ),
            ],
          ]),
          const SizedBox(height: 6),
          Text(!hasPrice ? '—' : '\$${amount.toStringAsFixed(amount == amount.roundToDouble() ? 0 : 2)}',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 22, fontWeight: FontWeight.w800, color: !hasPrice ? sub : txt)),
          Text(!hasPrice ? 'No disponible' : '$currency / ${label.toLowerCase()}',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, color: sub)),
        ]),
      ),
    );
  }
}
