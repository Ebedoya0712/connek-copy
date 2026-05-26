import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../models/assistant_intent.dart';

typedef ActionHandler = Future<ActionResult> Function(
  Map<String, dynamic> params,
  WidgetRef ref,
  GoRouter router,
);

/// Maps parsed intents to concrete app actions.
class AssistantActionRegistry {
  static final Map<String, ActionHandler> _handlers = {
    // ── Navigation ───────────────────────────────────────────
    'navigate': _handleNavigate,
    'go_home': (p, ref, r) async { r.go('/'); return ActionResult.ok('Listo'); },
    'go_invoices': (p, ref, r) async { r.go('/business/sales'); return ActionResult.ok('Abriendo facturas'); },
    'go_clients': (p, ref, r) async { r.go('/business/clients'); return ActionResult.ok('Abriendo clientes'); },
    'go_bookings': (p, ref, r) async { r.go('/business/bookings'); return ActionResult.ok('Abriendo reservas'); },
    'go_leads': (p, ref, r) async { r.go('/business/leads'); return ActionResult.ok('Abriendo leads'); },
    'go_services': (p, ref, r) async { r.go('/business/services'); return ActionResult.ok('Abriendo servicios'); },
    'go_office': (p, ref, r) async { r.go('/office'); return ActionResult.ok('Abriendo oficina'); },
    'go_search': (p, ref, r) async { r.go('/'); return ActionResult.ok('Abriendo búsqueda'); },
    'go_discover': (p, ref, r) async { r.go('/discover'); return ActionResult.ok('Abriendo discover'); },
    'go_settings': (p, ref, r) async { r.go('/settings'); return ActionResult.ok('Abriendo ajustes'); },
    'go_chats': (p, ref, r) async { r.go('/chats'); return ActionResult.ok('Abriendo chats'); },
    'go_profile': (p, ref, r) async { r.go('/profile'); return ActionResult.ok('Abriendo perfil'); },
    'go_notifications': (p, ref, r) async { r.push('/notifications'); return ActionResult.ok('Abriendo notificaciones'); },

    // ── Entity creation ──────────────────────────────────────
    'create_invoice': _handleCreateInvoice,
    'create_booking': _handleCreateBooking,

    // ── Search / general ─────────────────────────────────────
    'search': _handleSearch,
    'general_question': (p, ref, r) async => ActionResult.ok(p['answer'] as String? ?? ''),
  };

  /// Execute an intent. Returns result with message.
  static Future<ActionResult> dispatch(
    AssistantIntent intent,
    WidgetRef ref,
    GoRouter router,
  ) async {
    final handler = _handlers[intent.intent];
    if (handler == null) {
      return ActionResult.fail('No sé cómo hacer eso todavía');
    }
    try {
      return await handler(intent.params, ref, router);
    } catch (e) {
      return ActionResult.fail('Error: $e');
    }
  }

  // ── Handler implementations ────────────────────────────────

  static Future<ActionResult> _handleNavigate(
    Map<String, dynamic> params, WidgetRef ref, GoRouter router,
  ) async {
    final path = params['path'] as String?;
    if (path == null || path.isEmpty) return ActionResult.fail('No sé a dónde navegar');
    router.go(path);
    return ActionResult.ok('Navegando');
  }

  static Future<ActionResult> _handleCreateInvoice(
    Map<String, dynamic> params, WidgetRef ref, GoRouter router,
  ) async {
    // Navigate to invoice creator with pre-filled data
    router.push('/business/invoice-creator', extra: params);
    return ActionResult.ok('Abriendo creador de facturas');
  }

  static Future<ActionResult> _handleCreateBooking(
    Map<String, dynamic> params, WidgetRef ref, GoRouter router,
  ) async {
    router.go('/business/bookings');
    return ActionResult.ok('Abriendo reservas');
  }

  static Future<ActionResult> _handleSearch(
    Map<String, dynamic> params, WidgetRef ref, GoRouter router,
  ) async {
    final query = params['query'] as String? ?? '';
    router.go('/search?q=${Uri.encodeComponent(query)}');
    return ActionResult.ok('Buscando "$query"');
  }
}
