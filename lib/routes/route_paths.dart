/// Declaraciones de rutas agrupadas por dominio.
///
/// `app_router.dart` compone los grupos en un solo `GoRouter`. Cada
/// grupo es una lista de `RouteBase` con builders y, donde aplica,
/// `parentNavigatorKey: rootNavigatorKey` para escapar del
/// `ShellRoute`.
///
/// Convenciones:
///   - Rutas full-screen (login, call, booking detail, deep links) →
///     `_standaloneRoutes` con `parentNavigatorKey: rootNavigatorKey`.
///   - Rutas con AppLayout (shell) → bajo el `ShellRoute` que arma
///     `RoutePaths.all`.
///   - Animaciones custom (slide, fade, slide-up) van inline en el
///     `pageBuilder` de cada ruta. Para custom transitions
///     reusables ver `routes/route_transitions.dart`.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/core/ui/componentes/widgets/layout.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/premium_loader.dart';
import 'package:connek_frontend/core/models/greg_model.dart';
import 'package:connek_frontend/routes/route_observers.dart';

// ── Auth ─────────────────────────────────────────────────────────────
import 'package:connek_frontend/features/auth/login_page.dart';
import 'package:connek_frontend/features/auth/register_page.dart';
import 'package:connek_frontend/features/auth/forgot_password_page.dart';
import 'package:connek_frontend/features/auth/reset_password_page.dart';
import 'package:connek_frontend/features/auth/confirm_phone_page.dart';
import 'package:connek_frontend/features/auth/verify_email_page.dart';

// ── Splash + onboarding + test ───────────────────────────────────────
import 'package:connek_frontend/features/splash/splash_page.dart';
import 'package:connek_frontend/features/test/test_page.dart';
import 'package:connek_frontend/features/_dev/sentry_test_page.dart';

// ── Home / discover / search / settings / profile ────────────────────
import 'package:connek_frontend/features/home/presentation/pages/home_page.dart';
import 'package:connek_frontend/features/discover/discover_page.dart';
import 'package:connek_frontend/features/posts/pages/my_posts_page.dart';
import 'package:connek_frontend/features/posts/pages/social_page.dart';
import 'package:connek_frontend/features/security/pages/security_settings_page.dart';
import 'package:connek_frontend/features/search/search_page.dart';
import 'package:connek_frontend/features/settings/settings_page.dart';
import 'package:connek_frontend/features/settings/profile_page.dart';

// ── Chat / notifications ─────────────────────────────────────────────
import 'package:connek_frontend/features/chat/presentation/pages/chat_chats_page.dart';
import 'package:connek_frontend/features/chat/presentation/pages/chat_and_calls_page.dart';
import 'package:connek_frontend/features/chat/presentation/pages/chat_page.dart';
import 'package:connek_frontend/features/notifications/presentation/pages/notification_page.dart';
import 'package:connek_frontend/features/chat/presentation/pages/new_chat_page.dart';
import 'package:connek_frontend/features/chat/presentation/pages/join_group_page.dart';
import 'package:connek_frontend/features/chat/presentation/pages/greg_chat_page.dart';
import 'package:connek_frontend/features/chat/presentation/pages/marketing_chat_page.dart';
import 'package:connek_frontend/features/chat/presentation/pages/ai_assistants_page.dart';

// ── Calls + whiteboard ───────────────────────────────────────────────
import 'package:connek_frontend/features/call/presentation/pages/call_page.dart';
import 'package:connek_frontend/features/call/presentation/pages/call_history_page.dart';
import 'package:connek_frontend/features/call/presentation/pages/luci_call_page.dart';
import 'package:connek_frontend/features/whiteboard/presentation/pages/whiteboard_page.dart';
import 'package:connek_frontend/features/marketing/presentation/pages/marketing_page.dart';

// ── Client ───────────────────────────────────────────────────────────
import 'package:connek_frontend/features/buy/views/overview/client_overview_page.dart';
import 'package:connek_frontend/features/buy/views/requests/client_requests_page.dart';
import 'package:connek_frontend/features/buy/views/booking/client_booking_page.dart';
import 'package:connek_frontend/features/buy/views/invoices/client_invoices_page.dart';
import 'package:connek_frontend/features/buy/views/wallet/client_wallet_page.dart';
import 'package:connek_frontend/features/buy/views/bookmarks/client_bookmarks_page.dart';
import 'package:connek_frontend/features/buy/views/create_request/create_request_page.dart';
import 'package:connek_frontend/features/buy/views/support/client_support_page.dart';
import 'package:connek_frontend/features/buy/pages/client_profile_page.dart';
import 'package:connek_frontend/features/buy/views/checkout/checkout_resume_page.dart';
import 'package:connek_frontend/features/buy/views/post/client_post_page.dart';
import 'package:connek_frontend/features/buy/pages/client_invoice_pdf_page.dart';
import 'package:connek_frontend/features/buy/models/service_request_model.dart';
import 'package:connek_frontend/features/buy/pages/business_public_profile_page.dart';
import 'package:connek_frontend/features/buy/pages/booking_tracking_page.dart';

// ── Business ─────────────────────────────────────────────────────────
import 'package:connek_frontend/features/sell/presentation/pages/business_page.dart';
import 'package:connek_frontend/features/sell/presentation/views/contacts/business_contacts_page.dart';
import 'package:connek_frontend/features/sell/presentation/views/storage/business_storage_page.dart';
import 'package:connek_frontend/features/sell/presentation/views/finances/business_accounting_page.dart';
import 'package:connek_frontend/features/sell/presentation/views/sales/business_bookings_page.dart';
import 'package:connek_frontend/features/sell/presentation/views/agenda/business_agenda_page.dart';
import 'package:connek_frontend/features/sell/presentation/views/sales/business_sales_page.dart';
import 'package:connek_frontend/features/sell/presentation/views/finances/invoice_templates_store_page.dart';
import 'package:connek_frontend/features/sell/presentation/views/finances/invoice_creator_page.dart';
import 'package:connek_frontend/features/sell/presentation/views/services/business_services_page.dart';
import 'package:connek_frontend/features/sell/presentation/views/admin/business_profile_page.dart';
import 'package:connek_frontend/features/sell/presentation/pages/business_verification_page.dart';
import 'package:connek_frontend/features/sell/presentation/views/admin/business_settings_page.dart';
import 'package:connek_frontend/features/sell/presentation/views/admin/business_employees_page.dart';
import 'package:connek_frontend/features/sell/presentation/sheets/business_sheet_create_service_page.dart';
import 'package:connek_frontend/features/sell/presentation/sheets/business_sheet_create_portfolio_page.dart';
import 'package:connek_frontend/features/sell/presentation/views/shared/create_business_d_cover_page.dart';
import 'package:connek_frontend/features/sell/wizard/create_business_step_1_page.dart';
import 'package:connek_frontend/features/sell/wizard/create_business_step_2_page.dart';
import 'package:connek_frontend/features/sell/wizard/create_business_step_3_page.dart';
import 'package:connek_frontend/features/sell/wizard/create_business_step_4_page.dart';
import 'package:connek_frontend/features/sell/wizard/create_business_step_5_page.dart';
import 'package:connek_frontend/features/sell/wizard/create_business_step_7_page.dart';
import 'package:connek_frontend/features/sell/wizard/create_business_step_8_page.dart';
import 'package:connek_frontend/features/sell/presentation/pages/lead_details_page.dart';
import 'package:connek_frontend/features/sell/presentation/pages/invoice_accept_page.dart';
import 'package:connek_frontend/features/leads/models/lead_model.dart';

// ── Office ───────────────────────────────────────────────────────────
import 'package:connek_frontend/features/office/office_page.dart';
import 'package:connek_frontend/features/office/storage/safe_storage_page.dart';
import 'package:connek_frontend/features/office/widgets/ai/greg_page.dart';
import 'package:connek_frontend/features/office/widgets/greg_test_chat_page.dart';
import 'package:connek_frontend/features/office/widgets/stripe_success_page.dart';
import 'package:connek_frontend/features/office/widgets/office_settings_luci_page.dart';
import 'package:connek_frontend/features/office/widgets/luci_test_call_page.dart';
import 'package:connek_frontend/features/office/widgets/luci_sessions_page.dart';
import 'package:connek_frontend/features/office/widgets/office_ocr_hub_page.dart';
import 'package:connek_frontend/features/office/pages/whatsapp_setup_page.dart';
import 'package:connek_frontend/features/office/pages/staff_accept_page.dart';
import 'package:connek_frontend/features/office/staff/pages/pending_invites_page.dart';

// ── Sell / Employee / Payments / Booking shared / Legal / Social ─────
import 'package:connek_frontend/features/sell/sell_page.dart';
import 'package:connek_frontend/features/employee/employee_page.dart';
import 'package:connek_frontend/features/booking/views/booking_details_page.dart';
import 'package:connek_frontend/features/sell/presentation/views/shared/payment_method_list.dart';
import 'package:connek_frontend/features/legal/views/legal_privacy_page.dart';
import 'package:connek_frontend/features/legal/views/legal_terms_page.dart';
import 'package:connek_frontend/features/social/user_profile_page.dart';
import 'package:connek_frontend/features/social/models/contact_model.dart';


/// Compila TODAS las rutas de la app en una sola lista lista para
/// `GoRouter`. Recibe el `shellNavigatorKey` y el `Ref` para wirear
/// `ShellModalObserver`.
class RoutePaths {
  RoutePaths._();

  static List<RouteBase> all({
    required GlobalKey<NavigatorState> rootNavigatorKey,
    required GlobalKey<NavigatorState> shellNavigatorKey,
    required Ref ref,
    required StateProvider<bool> innerModalOpenProvider,
  }) {
    return [
      // ── Standalone (fuera del ShellRoute, sin AppLayout) ──────────
      ..._publicRoutes(),
      ..._callRoutes(rootNavigatorKey),
      ..._chatStandaloneRoutes(rootNavigatorKey),
      ..._securityStandaloneRoutes(rootNavigatorKey),
      ..._bookingDetailRoutes(rootNavigatorKey),
      ..._clientProfileRoutes(rootNavigatorKey),
      ..._stripeSuccessRoute(rootNavigatorKey),
      ..._whatsappSetupRoute(rootNavigatorKey),
      ..._luciFullScreenRoutes(rootNavigatorKey),
      ..._deepLinkRoutes(rootNavigatorKey),
      ..._invoiceFullScreenRoutes(),

      // ── Shell con AppLayout ───────────────────────────────────────
      ShellRoute(
        navigatorKey: shellNavigatorKey,
        observers: [ShellModalObserver(ref, innerModalOpenProvider)],
        builder: (context, state, child) {
          return AppLayout(currentPath: state.uri.toString(), child: child);
        },
        routes: [
          ..._homeAndPostsRoutes(),
          ..._authShellRoutes(),
          _officeShellRoute(),
          _scannerRoute(),
          _employeeRoute(),
          _searchRoute(),
          _settingsRoute(),
          _profileShellRoute(),
          _userProfileRoute(),
          _chatsShellRoute(),
          _notificationsRoute(),
          ..._legalRoutes(),
          _clientShellRoute(),
          _publicBusinessProfileRoute(),
          _businessShellRoute(rootNavigatorKey),
          _paymentsRoute(),
          _sellRoute(),
        ],
      ),
    ];
  }

  // ════════════════════════════════════════════════════════════════════
  // STANDALONE ROUTES
  // ════════════════════════════════════════════════════════════════════

  /// Splash + onboarding + reset-password + test. Sin shell ni navbar.
  static List<RouteBase> _publicRoutes() => [
        GoRoute(
          path: '/splash',
          builder: (context, state) => const SplashRouter(),
        ),
        GoRoute(
          path: '/onboarding',
          builder: (context, state) => const SplashPage(),
        ),
        GoRoute(
          path: '/reset-password',
          builder: (context, state) => const ResetPasswordPage(),
        ),
        GoRoute(
          path: '/test',
          builder: (context, state) => const TestPage(),
        ),
        // Diagnostico de Sentry. NO esta en ningun menu — accesible
        // solo via URL directa para que un dev pueda verificar la
        // integracion sin contaminar la UI normal de la app. Borrar
        // cuando se confirme que Sentry funciona en prod.
        GoRoute(
          path: '/dev/sentry-test',
          builder: (context, state) => const SentryTestPage(),
        ),
      ];

  /// Llamadas. Force root navigator para escapar del shell — la
  /// pantalla full-screen se renderiza fuera del AppLayout incluso
  /// cuando se push desde dentro del shell.
  static List<RouteBase> _callRoutes(GlobalKey<NavigatorState> rootKey) => [
        GoRoute(
          path: '/call/:id',
          parentNavigatorKey: rootKey,
          builder: (context, state) {
            final callId = state.pathParameters['id'] ?? '';
            final isCaller = state.uri.queryParameters['isCaller'] == 'true';
            final isVideo = state.uri.queryParameters['isVideo'] != 'false';
            final receiverId = int.tryParse(
              state.uri.queryParameters['receiverId'] ?? '',
            );
            final extra = state.extra as Map<String, dynamic>? ?? {};
            return CallPage(
              callId: callId,
              isCaller: isCaller,
              receiverId: receiverId,
              isVideo: isVideo,
              remotePartyName: extra['name'] as String? ?? '',
              remotePartyImage: extra['image'] as String?,
              conversationId: (extra['conversationId'] as num?)?.toInt(),
            );
          },
        ),
        GoRoute(
          path: '/call-history',
          builder: (context, state) => const CallHistoryPage(),
        ),
        // Llamada respondida por Luci como asistente del negocio.
        GoRoute(
          path: '/luci-call/:callId',
          parentNavigatorKey: rootKey,
          builder: (context, state) {
            final extra = (state.extra as Map?) ?? const {};
            return LuciCallPage(
              callId: state.pathParameters['callId'] ?? '',
              signedUrl: (extra['signed_url'] as String?) ?? '',
              businessName:
                  (extra['business_name'] as String?) ?? 'Negocio',
              businessAvatar: extra['business_avatar'] as String?,
              agentName: extra['agent_name'] as String?,
              sessionId: (extra['session_id'] as num?)?.toInt(),
              conversationId: (extra['conversation_id'] as num?)?.toInt(),
              isVideo: extra['is_video'] == true,
            );
          },
        ),
        // Standalone whiteboard. Two flavours via query-string:
        //   /whiteboard                        → solo
        //   /whiteboard?conv=194&title=Petter  → shared con peer de la
        //                                         conversación 194
        // Usa rootNavigatorKey porque la página se lanza desde
        // CallPage (que también escapa del shell).
        GoRoute(
          path: '/whiteboard',
          parentNavigatorKey: rootKey,
          builder: (context, state) {
            final convStr = state.uri.queryParameters['conv'];
            final convId = convStr == null ? null : int.tryParse(convStr);
            final title = state.uri.queryParameters['title'];
            return WhiteboardPage(conversationId: convId, title: title);
          },
        ),
      ];

  /// Chats full-screen: nuevo chat, Greg, marketing-chat, AI hub, test.
  static List<RouteBase> _chatStandaloneRoutes(
    GlobalKey<NavigatorState> rootKey,
  ) =>
      [
        GoRoute(
          path: '/chats/new',
          parentNavigatorKey: rootKey,
          builder: (context, state) => NewChatPage(extra: state.extra),
        ),
        GoRoute(
          path: '/test-greg/:businessId',
          parentNavigatorKey: rootKey,
          builder: (context, state) {
            final businessId =
                int.tryParse(state.pathParameters['businessId'] ?? '') ?? 0;
            return GregTestChatPage(businessId: businessId);
          },
        ),
        GoRoute(
          path: '/greg-chat',
          parentNavigatorKey: rootKey,
          builder: (context, state) => const GregChatPage(),
        ),
        GoRoute(
          path: '/marketing-chat',
          parentNavigatorKey: rootKey,
          builder: (context, state) => const MarketingChatPage(),
        ),
        GoRoute(
          path: '/ai-assistants',
          parentNavigatorKey: rootKey,
          builder: (context, state) => const AIAssistantsPage(),
        ),
      ];

  static List<RouteBase> _securityStandaloneRoutes(
    GlobalKey<NavigatorState> rootKey,
  ) =>
      [
        GoRoute(
          path: '/settings/security',
          parentNavigatorKey: rootKey,
          builder: (context, state) => const SecuritySettingsPage(),
        ),
      ];

  /// Booking details + tracking. Full-screen, no shell nav bar.
  /// Tracking es root-navigator para que el bottom nav y el header
  /// global no bleeden a través.
  static List<RouteBase> _bookingDetailRoutes(
    GlobalKey<NavigatorState> rootKey,
  ) =>
      [
        GoRoute(
          path: '/business/bookings/:id',
          parentNavigatorKey: rootKey,
          builder: (context, state) => BookingDetailsPage(
            bookingId: state.pathParameters['id'] ?? '',
            isClientView: false,
          ),
        ),
        GoRoute(
          path: '/client/booking/:id',
          parentNavigatorKey: rootKey,
          builder: (context, state) => BookingDetailsPage(
            bookingId: state.pathParameters['id'] ?? '',
            isClientView: true,
          ),
        ),
        GoRoute(
          path: '/client/booking/tracking/:id',
          parentNavigatorKey: rootKey,
          builder: (context, state) => BookingTrackingPage(
            bookingId: state.pathParameters['id'] ?? '',
            viewerRole: 'client',
          ),
        ),
        GoRoute(
          path: '/business/tracking/:id',
          parentNavigatorKey: rootKey,
          builder: (context, state) => BookingTrackingPage(
            bookingId: state.pathParameters['id'] ?? '',
            viewerRole: 'business',
          ),
        ),
      ];

  /// Client profile — full-screen (banner + card propios, back propio).
  static List<RouteBase> _clientProfileRoutes(
    GlobalKey<NavigatorState> rootKey,
  ) =>
      [
        GoRoute(
          path: '/client/profile/me',
          parentNavigatorKey: rootKey,
          builder: (context, state) => const ClientProfilePage(mine: true),
        ),
        GoRoute(
          path: '/client/profile/:id',
          parentNavigatorKey: rootKey,
          builder: (context, state) {
            final id = int.tryParse(state.pathParameters['id'] ?? '');
            return ClientProfilePage(clientId: id, mine: false);
          },
        ),
      ];

  static List<RouteBase> _stripeSuccessRoute(
    GlobalKey<NavigatorState> rootKey,
  ) =>
      [
        GoRoute(
          path: '/stripe-success',
          parentNavigatorKey: rootKey,
          builder: (context, state) => const StripeSuccessPage(),
        ),
      ];

  static List<RouteBase> _whatsappSetupRoute(
    GlobalKey<NavigatorState> rootKey,
  ) =>
      [
        GoRoute(
          path: '/whatsapp/setup/:businessId',
          parentNavigatorKey: rootKey,
          builder: (context, state) {
            final businessId =
                int.tryParse(state.pathParameters['businessId'] ?? '') ?? 0;
            final sendSummary =
                state.uri.queryParameters['sendSummary'] == 'true';
            return WhatsAppSetupPage(
              businessId: businessId,
              sendSummaryOnOpen: sendSummary,
            );
          },
        ),
      ];

  static List<RouteBase> _luciFullScreenRoutes(
    GlobalKey<NavigatorState> rootKey,
  ) =>
      [
        GoRoute(
          path: '/luci/test/:agentId/:businessId',
          parentNavigatorKey: rootKey,
          builder: (context, state) {
            final agentId =
                int.tryParse(state.pathParameters['agentId'] ?? '') ?? 0;
            final businessId =
                int.tryParse(state.pathParameters['businessId'] ?? '') ?? 0;
            final clientId = state.extra is int ? state.extra as int : null;
            // autoStart=true llega cuando se abre via incoming-call Luci
            // takeover — el user ya tapped Luci en el lado empresario.
            final autoStart =
                state.uri.queryParameters['autoStart'] == 'true';
            // conversationId llega del takeover para volver al chat
            // exacto cuando el user cuelga Luci.
            final returnConversationId = int.tryParse(
              state.uri.queryParameters['conversationId'] ?? '',
            );
            return LuciTestCallPage(
              agentId: agentId,
              businessId: businessId,
              clientId: clientId,
              autoStart: autoStart,
              returnConversationId: returnConversationId,
            );
          },
        ),
        GoRoute(
          path: '/luci/sessions/:businessId',
          parentNavigatorKey: rootKey,
          builder: (context, state) {
            final businessId =
                int.tryParse(state.pathParameters['businessId'] ?? '') ?? 0;
            return LuciSessionsPage(businessId: businessId);
          },
        ),
      ];

  /// Deep link landing pages — staff invite, invoice accept, group join,
  /// pending staff invites.
  static List<RouteBase> _deepLinkRoutes(
    GlobalKey<NavigatorState> rootKey,
  ) =>
      [
        GoRoute(
          path: '/staff/accept',
          parentNavigatorKey: rootKey,
          builder: (context, state) {
            final staffId =
                int.tryParse(state.uri.queryParameters['staff_id'] ?? '') ??
                    0;
            final token = state.uri.queryParameters['token'] ?? '';
            return StaffAcceptPage(staffId: staffId, token: token);
          },
        ),
        GoRoute(
          path: '/office/staff/pending',
          parentNavigatorKey: rootKey,
          builder: (context, state) => const PendingInvitesPage(),
        ),
        GoRoute(
          path: '/invoice/accept',
          parentNavigatorKey: rootKey,
          builder: (context, state) {
            final invoiceId = int.tryParse(
                  state.uri.queryParameters['invoice_id'] ?? '',
                ) ??
                0;
            final token = state.uri.queryParameters['token'] ?? '';
            return InvoiceAcceptPage(invoiceId: invoiceId, token: token);
          },
        ),
        GoRoute(
          path: '/join/:token',
          parentNavigatorKey: rootKey,
          builder: (context, state) {
            final token = state.pathParameters['token'] ?? '';
            return JoinGroupPage(token: token);
          },
        ),
      ];

  static List<RouteBase> _invoiceFullScreenRoutes() => [
        GoRoute(
          path: '/invoice-templates',
          builder: (context, state) {
            final bizId = state.uri.queryParameters['businessId'];
            return InvoiceTemplatesStore(
              businessId: bizId != null ? int.tryParse(bizId) : null,
            );
          },
        ),
        GoRoute(
          path: '/invoice-creator',
          builder: (context, state) {
            final styleId = state.uri.queryParameters['styleId'];
            return InvoiceCreatorPage(styleId: styleId);
          },
        ),
      ];

  // ════════════════════════════════════════════════════════════════════
  // SHELL ROUTES (con AppLayout)
  // ════════════════════════════════════════════════════════════════════

  static List<RouteBase> _homeAndPostsRoutes() => [
        GoRoute(path: '/', builder: (context, state) => const HomePage()),
        GoRoute(
          path: '/discover',
          builder: (context, state) => const DiscoverPage(),
        ),
        GoRoute(
          path: '/business/posts',
          builder: (context, state) => const MyPostsPage(),
        ),
        GoRoute(
          path: '/business/social',
          builder: (context, state) => const SocialPage(),
        ),
        GoRoute(
          path: '/business/files',
          builder: (context, state) => const BusinessStoragePage(),
        ),
      ];

  static List<RouteBase> _authShellRoutes() => [
        GoRoute(
          path: '/login',
          builder: (context, state) => const LoginPage(),
        ),
        GoRoute(
          path: '/register',
          builder: (context, state) => const RegisterPage(),
        ),
        GoRoute(
          path: '/forgot-password',
          builder: (context, state) => const ForgotPasswordPage(),
        ),
        GoRoute(
          path: '/confirm-phone',
          builder: (context, state) => const ConfirmPhonePage(),
        ),
        GoRoute(
          path: '/verify-email',
          builder: (context, state) =>
              VerifyEmailPage(email: state.extra as String?),
        ),
      ];

  static GoRoute _officeShellRoute() => GoRoute(
        path: '/office',
        builder: (context, state) => const OfficePage(),
        routes: [
          GoRoute(
            path: 'settings-greg',
            builder: (context, state) {
              final greg = state.extra as GregModel;
              return OfficeSettingsGregPage(greg: greg);
            },
          ),
          GoRoute(
            path: 'settings-luci',
            builder: (context, state) => const OfficeSettingsLuciPage(),
          ),
          GoRoute(
            path: 'safe-storage',
            builder: (context, state) => const SafeStoragePage(),
          ),
        ],
      );

  static GoRoute _scannerRoute() => GoRoute(
        path: '/scanner',
        builder: (context, state) => const OfficeOcrHubPage(),
      );

  static GoRoute _employeeRoute() => GoRoute(
        path: '/employee',
        redirect: (context, state) {
          final path = state.uri.path;
          // Cualquier ruta vieja del dashboard cae a /employee
          if (path == '/employee/' || path.startsWith('/employee/dashboard')) {
            return '/employee';
          }
          return null;
        },
        pageBuilder: (context, state) => CustomTransitionPage(
          key: state.pageKey,
          child: const EmployeePage(),
          transitionDuration: const Duration(milliseconds: 150),
          reverseTransitionDuration: const Duration(milliseconds: 150),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(opacity: animation, child: child);
          },
        ),
      );

  static GoRoute _searchRoute() => GoRoute(
        path: '/search',
        pageBuilder: (context, state) {
          final extra = state.extra;
          final bool autofocus =
              extra is Map ? (extra['autofocus'] == true) : false;
          final String? prompt =
              extra is Map ? extra['prompt']?.toString() : null;
          return CustomTransitionPage<void>(
            key: state.pageKey,
            child: SearchPage(autofocus: autofocus, prompt: prompt),
            transitionDuration: const Duration(milliseconds: 320),
            reverseTransitionDuration: const Duration(milliseconds: 260),
            transitionsBuilder:
                (context, animation, secondaryAnimation, child) {
              final slide = Tween<Offset>(
                begin: const Offset(0.0, -0.06),
                end: Offset.zero,
              ).animate(
                CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
              );
              final fade = CurvedAnimation(
                parent: animation,
                curve: Curves.easeOut,
              );
              return SlideTransition(
                position: slide,
                child: FadeTransition(opacity: fade, child: child),
              );
            },
          );
        },
      );

  static GoRoute _settingsRoute() => GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsPage(),
      );

  static GoRoute _profileShellRoute() => GoRoute(
        path: '/profile',
        builder: (context, state) =>
            ProfilePage(initialTab: state.uri.queryParameters['tab']),
        routes: [
          GoRoute(
            path: 'business-verification',
            builder: (context, state) => const BusinessVerificationPage(),
          ),
          GoRoute(
            path: 'business-settings',
            builder: (context, state) => const BusinessSettingsWidget(),
          ),
        ],
      );

  static GoRoute _userProfileRoute() => GoRoute(
        path: '/user/:id',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          final extra = state.extra;
          final ContactDetails? contact =
              extra is ContactDetails ? extra : null;
          return UserProfilePage(contact: contact, userId: id);
        },
      );

  static GoRoute _chatsShellRoute() => GoRoute(
        path: '/chats',
        builder: (context, state) => const ChatAndCallsPage(),
        routes: [
          GoRoute(
            path: ':id',
            // Slide in from the right on push para que la enter
            // animation matchee el slide-out-to-right en pop.
            pageBuilder: (context, state) {
              // `?highlightBooking={id}` desde una notificacion push de
              // booking. La ChatPage usa este id para pintar la booking
              // card correspondiente con un glow pulsante de 2s.
              final highlight =
                  state.uri.queryParameters['highlightBooking'];
              return CustomTransitionPage(
                key: state.pageKey,
                child: ChatPage(
                  chatId: state.pathParameters['id'] ?? '',
                  highlightBookingId: (highlight != null && highlight.isNotEmpty)
                      ? highlight
                      : null,
                ),
                transitionDuration: const Duration(milliseconds: 260),
                reverseTransitionDuration: const Duration(milliseconds: 220),
                transitionsBuilder:
                    (context, animation, secondaryAnimation, child) {
                  final offset = Tween<Offset>(
                    begin: const Offset(1, 0),
                    end: Offset.zero,
                  ).animate(CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                    reverseCurve: Curves.easeInCubic,
                  ));
                  return SlideTransition(position: offset, child: child);
                },
              );
            },
          ),
        ],
      );

  static GoRoute _notificationsRoute() => GoRoute(
        path: '/notifications',
        builder: (context, state) => const NotificationPage(),
      );

  static List<RouteBase> _legalRoutes() => [
        GoRoute(
          path: '/legal/terms',
          builder: (context, state) => const LegalTermsPage(),
        ),
        GoRoute(
          path: '/legal/privacy',
          builder: (context, state) => const LegalPrivacyPage(),
        ),
      ];

  /// `/client/*` — overview, requests, invoices, wallet, bookmarks,
  /// support, chat, post, booking, checkout. Bare `/client` redirige
  /// a `/client/overview`.
  static GoRoute _clientShellRoute() => GoRoute(
        path: '/client',
        redirect: (context, state) {
          final path = state.uri.path;
          if (path == '/client' || path == '/client/') {
            return '/client/overview';
          }
          return null;
        },
        routes: [
          GoRoute(
            path: 'request',
            builder: (context, state) {
              final request = state.extra as ServiceRequest?;
              return CreateRequestPage(request: request);
            },
          ),
          GoRoute(
            path: 'requests',
            pageBuilder: (context, state) => _fadeTransition(
              state.pageKey,
              const ClientDashboardRequests(),
            ),
          ),
          GoRoute(
            path: 'support',
            builder: (context, state) => const ClientDashboardSupport(),
          ),
          GoRoute(
            path: 'chat',
            builder: (context, state) => const ChatChats(),
          ),
          GoRoute(
            path: 'post',
            builder: (context, state) => const ClientDashboardPost(),
          ),
          GoRoute(
            path: 'overview',
            pageBuilder: (context, state) => _fadeTransition(
              state.pageKey,
              const ClientDashboardOverview(),
            ),
          ),
          GoRoute(
            path: 'wallet',
            pageBuilder: (context, state) => _fadeTransition(
              state.pageKey,
              const ClientDashboardWallet(),
            ),
          ),
          GoRoute(
            path: 'bookmarks',
            pageBuilder: (context, state) => _fadeTransition(
              state.pageKey,
              const ClientDashboardBookmarks(),
            ),
          ),
          GoRoute(
            path: 'invoices',
            pageBuilder: (context, state) => _fadeTransition(
              state.pageKey,
              const ClientDashboardInvoices(),
            ),
            routes: [
              GoRoute(
                path: 'pdf/:quoteId',
                pageBuilder: (context, state) {
                  final quoteId = state.pathParameters['quoteId'] ?? '';
                  return CustomTransitionPage(
                    key: state.pageKey,
                    child: ClientInvoicePdfPage(quoteId: quoteId),
                    transitionDuration: const Duration(milliseconds: 200),
                    reverseTransitionDuration:
                        const Duration(milliseconds: 200),
                    transitionsBuilder:
                        (context, animation, secondaryAnimation, child) {
                      return SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 1),
                          end: Offset.zero,
                        ).animate(CurvedAnimation(
                          parent: animation,
                          curve: Curves.easeOut,
                        )),
                        child: child,
                      );
                    },
                  );
                },
              ),
            ],
          ),
          GoRoute(
            path: 'booking',
            pageBuilder: (context, state) => _fadeTransition(
              state.pageKey,
              const ClientDashboardBooking(),
            ),
            // Tracking vive como root-navigator route en
            // '/client/booking/tracking/:id' (declarada arriba).
          ),
          GoRoute(
            path: 'checkout',
            builder: (context, state) => const CheckoutResume(),
          ),
        ],
      );

  static GoRoute _publicBusinessProfileRoute() => GoRoute(
        path: '/public/business/:id',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return BusinessPublicProfilePage(businessId: id);
        },
      );

  /// `/business/*` — profile, employees, services, sales, agenda,
  /// accounting, marketing, settings, leads, clients, bookings, etc.
  /// Wizard de creación con `parentNavigatorKey: rootKey` para escapar
  /// del shell (no AppBar / NavBar visibles).
  static GoRoute _businessShellRoute(GlobalKey<NavigatorState> rootKey) =>
      GoRoute(
        path: '/business',
        builder: (context, state) => const BusinessPage(),
        routes: [
          GoRoute(
            path: 'profile',
            builder: (context, state) => const BusinessProfileWidget(),
          ),
          GoRoute(
            path: 'verify',
            builder: (context, state) => const BusinessVerificationPage(),
          ),
          GoRoute(
            path: 'create-service',
            builder: (context, state) => const BusinessSheetCreateService(),
          ),
          GoRoute(
            path: 'create-portfolio',
            builder: (context, state) => const BusinessSheetCreatePortfolio(),
          ),
          GoRoute(
            path: 'employees',
            builder: (context, state) => const BusinessEmployeesWidget(),
          ),
          GoRoute(
            path: 'services',
            builder: (context, state) => const BusinessServicesWidget(),
          ),
          GoRoute(
            path: 'add-services',
            builder: (context, state) => const BusinessServicesWidget(),
          ),
          GoRoute(
            path: 'cover',
            builder: (context, state) => const CreateBusinessDCover(),
          ),
          GoRoute(
            path: 'leads',
            builder: (context, state) => const BusinessContactsWidget(),
            routes: [
              GoRoute(
                path: 'details',
                builder: (context, state) {
                  final extra = state.extra;
                  if (extra is Map<String, dynamic>) {
                    final lead = extra['lead'];
                    final service = extra['service'];
                    if (lead is Lead) {
                      return LeadDetailsPage(
                        lead: lead,
                        service: service is Map<String, dynamic>
                            ? service
                            : null,
                      );
                    }
                  }
                  return const Scaffold(
                    body: Center(child: Text('Lead no encontrado')),
                  );
                },
              ),
            ],
          ),
          GoRoute(
            path: 'clients',
            builder: (context, state) => const BusinessContactsWidget(),
          ),
          GoRoute(
            path: 'sales',
            builder: (context, state) => const BusinessSalesWidget(),
          ),
          GoRoute(
            path: 'quotes',
            redirect: (context, state) => '/business/sales',
          ),
          GoRoute(
            path: 'bookings',
            builder: (context, state) => const BusinessBookingsWidget(),
          ),
          GoRoute(
            path: 'agenda',
            builder: (context, state) => const BusinessAgendaWidget(),
          ),
          GoRoute(
            path: 'accounting',
            builder: (context, state) => const BusinessAccountingWidget(),
          ),
          GoRoute(
            path: 'marketing',
            builder: (context, state) => const MarketingPage(),
          ),
          GoRoute(
            path: 'settings',
            builder: (context, state) => const BusinessSettingsWidget(),
          ),
          // tracking/:id moved to top-level '/business/tracking/:id'
          // (root navigator) so the shell doesn't wrap it.
          GoRoute(
            path: '__deprecated_tracking__/:id',
            redirect: (ctx, st) =>
                '/business/tracking/${st.pathParameters['id']}',
            builder: (context, state) => BookingTrackingPage(
              bookingId: state.pathParameters['id'] ?? '',
              viewerRole: 'business',
            ),
          ),
          // Wizard — parentNavigatorKey: rootKey para que se rendericen
          // arriba del ShellRoute (sin AppBar / NavBar visibles).
          GoRoute(
            path: 'create/step1',
            parentNavigatorKey: rootKey,
            builder: (context, state) => const CreateBusinessStep1(),
          ),
          GoRoute(
            path: 'create/step2',
            parentNavigatorKey: rootKey,
            builder: (context, state) => const CreateBusinessStep2(),
          ),
          GoRoute(
            path: 'create/step3',
            parentNavigatorKey: rootKey,
            builder: (context, state) => const CreateBusinessStep3(),
          ),
          GoRoute(
            path: 'create/step4',
            parentNavigatorKey: rootKey,
            builder: (context, state) => const CreateBusinessStep4(),
          ),
          GoRoute(
            path: 'create/step5',
            parentNavigatorKey: rootKey,
            builder: (context, state) => const CreateBusinessStep5(),
          ),
          GoRoute(
            path: 'create/step6',
            parentNavigatorKey: rootKey,
            builder: (context, state) => const CreateBusinessStep7(),
          ),
          GoRoute(
            path: 'create/step7',
            parentNavigatorKey: rootKey,
            builder: (context, state) => const CreateBusinessStep8(),
          ),
        ],
      );

  static GoRoute _paymentsRoute() => GoRoute(
        path: '/payments',
        builder: (context, state) => const PaymentMethodList(),
      );

  static GoRoute _sellRoute() => GoRoute(
        path: '/sell',
        builder: (context, state) => const SellPage(),
      );

  // ════════════════════════════════════════════════════════════════════
  // Helpers
  // ════════════════════════════════════════════════════════════════════

  /// Fade transition reusable para tabs del client dashboard. 150ms
  /// para que los swap entre tabs se sientan instantáneos.
  static CustomTransitionPage<void> _fadeTransition(
    LocalKey key,
    Widget child,
  ) {
    return CustomTransitionPage<void>(
      key: key,
      child: child,
      transitionDuration: const Duration(milliseconds: 150),
      reverseTransitionDuration: const Duration(milliseconds: 150),
      transitionsBuilder: (context, animation, secondaryAnimation, c) =>
          FadeTransition(opacity: animation, child: c),
    );
  }
}

/// Splash inicial que decide a dónde mandar al usuario tras la inicialización.
/// Mostrá el logo brevemente y enrutá según `currentSession`.
class SplashRouter extends StatefulWidget {
  const SplashRouter({super.key});

  @override
  State<SplashRouter> createState() => _SplashRouterState();
}

class _SplashRouterState extends State<SplashRouter> {
  @override
  void initState() {
    super.initState();
    _redirect();
  }

  Future<void> _redirect() async {
    // Beat para que el logo respire.
    await Future.delayed(const Duration(milliseconds: 1500));
    if (!mounted) return;

    final isLoggedIn =
        Supabase.instance.client.auth.currentSession != null;
    if (isLoggedIn) {
      context.go('/');
    } else {
      context.go('/onboarding');
    }
  }

  @override
  Widget build(BuildContext context) => const PremiumLoadingScreen();
}

