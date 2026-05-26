// ─── Marketplace Provider ────────────────────────────────────────────────────
//
// Carga la lista de bots disponibles con precios reales desde el backend.
// Endpoint: GET /payments/marketplace/bots
//
// Respuesta:
//   [{ bot: 'greg', available: true, plans: [{price_id, interval, amount_cents, currency}] }]
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../features/auth/providers/accounts_provider.dart';
import '../../../core/network/api_client.dart';

class BotPlan {
  final String priceId;
  final String interval; // 'month' | 'year'
  final int amountCents;
  final String currency;

  BotPlan({
    required this.priceId,
    required this.interval,
    required this.amountCents,
    required this.currency,
  });

  factory BotPlan.fromJson(Map<String, dynamic> j) => BotPlan(
    priceId: j['price_id'] as String? ?? '',
    interval: j['interval'] as String? ?? 'month',
    amountCents: (j['amount_cents'] as num?)?.toInt() ?? 0,
    currency: j['currency'] as String? ?? 'USD',
  );

  double get amount => amountCents / 100.0;
}

class BotMarketplaceEntry {
  final String bot;
  final bool available;
  final List<BotPlan> plans;

  BotMarketplaceEntry({
    required this.bot,
    required this.available,
    required this.plans,
  });

  factory BotMarketplaceEntry.fromJson(Map<String, dynamic> j) => BotMarketplaceEntry(
    bot: j['bot'] as String? ?? '',
    available: j['available'] as bool? ?? false,
    plans: (j['plans'] as List?)
            ?.cast<Map<String, dynamic>>()
            .map(BotPlan.fromJson)
            .toList() ??
        const [],
  );

  BotPlan? get monthly {
    for (final p in plans) {
      if (p.interval == 'month' && p.amountCents > 0) return p;
    }
    return null;
  }

  BotPlan? get yearly {
    for (final p in plans) {
      if (p.interval == 'year' && p.amountCents > 0) return p;
    }
    return null;
  }

  String monthlyPriceLabel() {
    final m = monthly;
    if (m == null) return 'Próximamente';
    return '\$${m.amount.toStringAsFixed(m.amountCents % 100 == 0 ? 0 : 2)}';
  }

  bool get hasPlans => monthly != null || yearly != null;
}

final marketplaceBotsProvider = FutureProvider<List<BotMarketplaceEntry>>((ref) async {
  final api = ref.read(apiClientProvider);
  try {
    final res = await api.get('/payments/marketplace/bots');
    if (res == null || res['data'] is! List) return const [];
    return (res['data'] as List)
        .cast<Map<String, dynamic>>()
        .map(BotMarketplaceEntry.fromJson)
        .toList();
  } catch (_) {
    return const [];
  }
});

/// Convenience: find plans for a specific bot
final botPlansProvider = Provider.family<BotMarketplaceEntry?, String>((ref, bot) {
  final list = ref.watch(marketplaceBotsProvider).valueOrNull ?? const [];
  for (final e in list) {
    if (e.bot == bot) return e;
  }
  return null;
});

// ─── Subscription status per bot ─────────────────────────────────────────────

class BotSubscriptionStatus {
  final bool active;
  final String? plan;              // 'monthly' | 'yearly'
  final bool cancelAtPeriodEnd;
  final String? cancelsOn;

  const BotSubscriptionStatus({
    this.active = false,
    this.plan,
    this.cancelAtPeriodEnd = false,
    this.cancelsOn,
  });
}

/// Lee el estado de suscripción de un bot directamente desde Supabase.
/// Consulta la tabla correcta según el bot (greg, luci_agents, bot_subscriptions).
final botSubscriptionStatusProvider = FutureProvider.family<BotSubscriptionStatus, String>((ref, bot) async {
  final accounts = ref.watch(accountsProvider).valueOrNull;
  final bizId = accounts?.businessId;
  if (bizId == null) return const BotSubscriptionStatus();

  try {
    final sb = Supabase.instance.client;
    Map<String, dynamic>? row;

    if (bot == 'greg') {
      row = await sb.from('greg')
        .select('subscription_active, subscription_plan, cancel_at_period_end, subscription_cancels_on')
        .eq('business_id', bizId).maybeSingle();
    } else if (bot == 'luci') {
      row = await sb.from('luci_agents')
        .select('subscription_active, subscription_plan, cancel_at_period_end, subscription_cancels_on')
        .eq('business_id', bizId).maybeSingle();
    } else {
      row = await sb.from('bot_subscriptions')
        .select('subscription_active, subscription_plan, cancel_at_period_end, subscription_cancels_on')
        .eq('business_id', bizId).eq('bot', bot).maybeSingle();
    }

    if (row == null) return const BotSubscriptionStatus();
    return BotSubscriptionStatus(
      active: row['subscription_active'] == true,
      plan: row['subscription_plan'] as String?,
      cancelAtPeriodEnd: row['cancel_at_period_end'] == true,
      cancelsOn: row['subscription_cancels_on'] as String?,
    );
  } catch (_) {
    return const BotSubscriptionStatus();
  }
});
