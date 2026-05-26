import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/features/auth/providers/accounts_provider.dart';
import 'package:connek_frontend/features/auth/providers/user_mode_provider.dart';

/// Guard de primera carga. Disponible solo dentro de este archivo —
/// se flippea a `false` la primera vez que el redirect corre.
bool _isFirstLoad = true;

/// Redirect callback central. Stack ordenado de guards:
///   0. Deep link handling — schemes `io.supabase.connek://*` se mapean
///      a rutas internas (`/verify-email`, `/reset-password`,
///      `/staff/accept`, `/invoice/accept`, `/join/{token}`).
///   0.5. First-load guard — fuerza `/` salvo deep links de
///      notificaciones (chat/booking/call/invoice/lead/etc.) que el
///      router resuelve post-frame; sin la whitelist, el push tap
///      evapora el target y manda al user a home (bug histórico).
///   1. Auth guard — rutas protegidas requieren login.
///   1.2. Email verified — usuarios no-OAuth con email sin verificar
///      van a `/verify-email`.
///   1.5. Employee mode — empleados quedan dentro de `/employee/*`
///      pero pueden usar chat/notifications/calls/search/settings.
///   2. Business mode — `/business/*` requiere business mode + tener
///      al menos un negocio (sino redirige al wizard).
///   3. (Reservado) Office mode — placeholder.
///
/// Devuelve `null` para no redirigir, o el path target string.
String? routeGuard(BuildContext context, GoRouterState state, Ref ref) {
  // 0. Deep Link Handling — custom scheme `io.supabase.connek://<host>`
  if (state.uri.scheme == 'io.supabase.connek') {
    if (state.uri.host == 'verify-email') {
      return '/verify-email';
    }
    if (state.uri.host == 'stripe-success') {
      return '/stripe-success';
    }
    if (state.uri.host == 'reset-password' ||
        state.uri.host == 'callback' ||
        state.uri.path.contains('ResetPasswordPage')) {
      return '/reset-password';
    }
    if (state.uri.host == 'verify-email' ||
        state.uri.path.contains('VerifyEmailPage')) {
      return '/verify-email';
    }
    // OAuth (Google / Apple / Facebook) redirige acá después de sign-in.
    // Supabase SDK ya procesó los tokens cuando go_router corre, así
    // que falla through al auth guard normal que manda a home.
    if (state.uri.host == 'login') {
      return '/';
    }

    // Staff invite accept: io.supabase.connek//staff/accept?staff_id=...&token=...
    if (state.uri.path == '/staff/accept') {
      final staffId = state.uri.queryParameters['staff_id'] ?? '';
      final token = state.uri.queryParameters['token'] ?? '';
      return '/staff/accept?staff_id=$staffId&token=$token';
    }

    // Invoice accept: io.supabase.connek://invoice/accept?invoice_id=...&token=...
    if (state.uri.host == 'invoice' ||
        state.uri.path == '/invoice/accept') {
      final invoiceId = state.uri.queryParameters['invoice_id'] ?? '';
      final token = state.uri.queryParameters['token'] ?? '';
      return '/invoice/accept?invoice_id=$invoiceId&token=$token';
    }

    // Group join: io.supabase.connek://join/{token}
    if (state.uri.host == 'join') {
      final segments = state.uri.pathSegments;
      final token = segments.isNotEmpty ? segments.first : '';
      if (token.isNotEmpty) return '/join/$token';
    }
  }

  // 0.5 First-load guard — DEBE permitir notification deep-links.
  //
  // Cuando el user toca un push (booking/chat/call/invoice/lead/etc) y
  // GoRouter recién se inicializa, los callbacks post-frame
  // `consumePending*` llaman `context.go('/business/bookings/:id')` (o
  // similar). Si redirigimos eso a '/' acá, el deep-link se evapora y
  // el user aterriza en home — exactamente el bug que tenía José
  // tocando una notificación de booking.
  if (_isFirstLoad) {
    _isFirstLoad = false;
    final path = state.uri.path;
    final allowlistOnFirstLoad = <String>{
      '/',
      '/splash',
      '/onboarding',
      '/reset-password',
      '/stripe-success',
      '/verify-email',
      '/staff/accept',
      '/invoice/accept',
    };

    final isJoinRoute = path.startsWith('/join/');
    // Notification-driven deep-links — los que DeepLinkResolver
    // resuelve. Permitirlos en first load es lo que hace que un
    // tapped push aterrice en el recurso, no en home.
    final isDeepLinkRoute = path.startsWith('/business/bookings/') ||
        path.startsWith('/client/booking/') ||
        path.startsWith('/chats/') ||
        path.startsWith('/business/leads') ||
        path.startsWith('/client/requests') ||
        path.startsWith('/client/invoices/') ||
        path.startsWith('/call/') ||
        path.startsWith('/notifications');
    if (state.uri.scheme.isEmpty &&
        !allowlistOnFirstLoad.contains(path) &&
        !isJoinRoute &&
        !isDeepLinkRoute) {
      return '/';
    }
  }

  final isLoggedIn = Supabase.instance.client.auth.currentSession != null;
  final isBusinessRoute = state.uri.toString().startsWith('/business');
  final isOfficeRoute = state.uri.toString().startsWith('/office');
  final isEmployeeRoute = state.uri.toString().startsWith('/employee');

  final user = Supabase.instance.client.auth.currentUser;

  final userMode = ref.read(userModeProvider);
  final isEmployeeMode = ref.read(isStaffModeProvider);

  // 1. Basic Auth Guard
  if (!isLoggedIn) {
    if (isBusinessRoute ||
        isOfficeRoute ||
        isEmployeeRoute ||
        state.uri.toString().startsWith('/client')) {
      return '/login';
    }
  }

  // 1.2 Email Verification Guard
  // Skip para OAuth users (Google/Apple/Facebook) — su email ya está
  // verificado por el provider.
  final isOAuthUser = user?.appMetadata['provider'] != null &&
      user!.appMetadata['provider'] != 'email';
  if (isLoggedIn && !isOAuthUser && user?.emailConfirmedAt == null) {
    final path = state.uri.path;
    const allowedUnverified = {
      '/verify-email',
      '/login',
      '/register',
      '/forgot-password',
      '/reset-password',
      '/onboarding',
    };
    if (!allowedUnverified.contains(path)) {
      return '/verify-email';
    }
  }

  // 1.5 Employee routing — solo aplica cuando el user explícitamente
  // seleccionó employee mode.
  if (isLoggedIn && isEmployeeMode) {
    final path = state.uri.toString();
    // Mantener al empleado dentro del portal pero permitir switch back
    // y acceso a chat, notificaciones, llamadas y rutas neutrales.
    if (!isEmployeeRoute &&
        !path.startsWith('/login') &&
        !path.startsWith('/register') &&
        !path.startsWith('/forgot-password') &&
        !path.startsWith('/reset-password') &&
        !path.startsWith('/confirm-phone') &&
        !path.startsWith('/profile') &&
        !path.startsWith('/client') &&
        !path.startsWith('/business') &&
        !path.startsWith('/chats') &&
        !path.startsWith('/notifications') &&
        !path.startsWith('/call') &&
        !path.startsWith('/search') &&
        !path.startsWith('/settings') &&
        !path.startsWith('/legal') &&
        path != '/') {
      return '/employee';
    }
  }

  // 2. Business Route Protection
  if (isBusinessRoute && isLoggedIn) {
    // Permitir el creation wizard incluso si no está en business mode
    if (state.uri.toString().startsWith('/business/create')) {
      return null;
    }

    // Debe estar en Business Mode para otras business routes
    if (!userMode) {
      return '/client';
    }

    // Debe tener al menos un negocio
    final accounts = ref.read(accountsProvider).valueOrNull;
    if (accounts != null && accounts.businesses.isEmpty) {
      if (!state.uri.toString().startsWith('/business/create')) {
        return '/business/create/step1';
      }
    }
  }

  // 3. Office Route Protection (Admin only) — reservado.

  return null;
}
