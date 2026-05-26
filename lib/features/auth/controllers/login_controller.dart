import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Callback URL scheme para Chrome Custom Tabs.
/// Cuando el browser detecta un redirect a este scheme, cierra el tab
/// automáticamente y devuelve la URL al código Dart.
///
/// IMPORTANT: el `redirectTo` que mandamos a Supabase tiene que ser una URL
/// con este scheme custom — no una https. Si fuera https, el browser tab
/// nunca redirige al app y FlutterWebAuth2 se queda esperando hasta que el
/// usuario lo cierra manualmente. Esto se mapea con el `<intent-filter>` de
/// `io.supabase.connek` en AndroidManifest.xml y `CFBundleURLSchemes` en
/// Info.plist.
const _oauthScheme = 'io.supabase.connek';
const _oauthCallback = '$_oauthScheme://login-callback/';

final loginControllerProvider =
    StateNotifierProvider<LoginController, AsyncValue<void>>((ref) {
      return LoginController();
    });

class LoginController extends StateNotifier<AsyncValue<void>> {
  LoginController() : super(const AsyncValue.data(null));

  bool get isEmailVerified =>
      Supabase.instance.client.auth.currentUser?.emailConfirmedAt != null;

  Future<bool> signIn(String email, String password) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      await Supabase.instance.client.auth.signInWithPassword(
        email: email,
        password: password,
      );
      await Future.delayed(const Duration(milliseconds: 800));
    });

    return !state.hasError;
  }

  /// OAuth flow con Chrome Custom Tabs — 100% automático, sin botones ni deeplinks manuales.
  /// Flujo:
  ///   1. Pedimos a Supabase la URL de OAuth (con nuestro redirectTo)
  ///   2. FlutterWebAuth2 abre un Chrome Custom Tab con esa URL
  ///   3. Usuario autoriza en Google/Apple/Facebook
  ///   4. Supabase redirige al redirectTo → FlutterWebAuth2 detecta el scheme
  ///      y cierra el tab automáticamente, devolviendo la URL final
  ///   5. Extraemos el code y lo intercambiamos por sesión via exchangeCodeForSession
  /// Returns `null` on success or user-cancellation, otherwise a
  /// human-readable error message that the UI should surface.
  Future<String?> _signInWithProvider(OAuthProvider provider) async {
    state = const AsyncValue.loading();
    try {
      if (kIsWeb) {
        // Web flow: ask Supabase to send the user back to the current
        // origin. If the origin is on Supabase's Redirect URLs allow-list,
        // the user lands here directly with `?code=` and the SDK swaps it
        // for a session. If it isn't, Supabase falls back to the Site URL
        // (the FastAPI host on Heroku), which then 302-redirects to
        // WEB_APP_URL with the same query — same end result.
        await Supabase.instance.client.auth.signInWithOAuth(
          provider,
          redirectTo: Uri.base.origin,
        );
        state = const AsyncValue.data(null);
        return null;
      }

      // Mobile: ask Supabase for the OAuth URL with our custom-scheme
      // redirectTo. Using https here keeps FlutterWebAuth2 hanging because
      // the tab never closes, which presented as "Google login does nothing".
      final oauthResp = await Supabase.instance.client.auth.getOAuthSignInUrl(
        provider: provider,
        redirectTo: _oauthCallback,
      );
      final authUrl = oauthResp.url;
      debugPrint('🔐 OAuth URL ready, opening Custom Tab...');

      // preferEphemeral on iOS prevents ASWebAuthenticationSession from
      // reusing Safari cookies; with them Apple/Google occasionally short
      // circuit the consent screen and return an already-consumed code,
      // which then 400s on exchangeCodeForSession.
      final resultUrl = await FlutterWebAuth2.authenticate(
        url: authUrl,
        callbackUrlScheme: _oauthScheme,
        options: const FlutterWebAuth2Options(
          preferEphemeral: true,
        ),
      );
      debugPrint(
        '🔐 Callback received: '
        '${resultUrl.substring(0, resultUrl.length > 120 ? 120 : resultUrl.length)}...',
      );

      // The provider may return the code in either query (?code=) or
      // fragment (#code=) depending on the flow. Try both.
      final callbackUri = Uri.parse(resultUrl);
      String? code = callbackUri.queryParameters['code'];
      if ((code == null || code.isEmpty) && callbackUri.fragment.isNotEmpty) {
        final fragParams = Uri.splitQueryString(callbackUri.fragment);
        code = fragParams['code'];

        // Implicit flow legacy: tokens come directly in the fragment.
        final refreshToken = fragParams['refresh_token'];
        if ((code == null || code.isEmpty) && refreshToken != null) {
          await Supabase.instance.client.auth.setSession(refreshToken);
          debugPrint('🔐 Session established via implicit flow');
          state = const AsyncValue.data(null);
          return null;
        }
      }

      if (code == null || code.isEmpty) {
        final err = callbackUri.queryParameters['error_description'] ??
            callbackUri.queryParameters['error'];
        state = const AsyncValue.data(null);
        return err ?? 'No se recibió código de autorización.';
      }

      // PKCE: swap the code for a real session.
      await Supabase.instance.client.auth.exchangeCodeForSession(code);
      debugPrint('🔐 Session established successfully');
      state = const AsyncValue.data(null);
      return null;
    } on PlatformException catch (e) {
      // FlutterWebAuth2 throws PlatformException(code='CANCELED') when the
      // user dismisses the in-app browser. That's not an error, so swallow.
      state = const AsyncValue.data(null);
      if (e.code == 'CANCELED') return null;
      return e.message ?? 'No se pudo abrir el navegador para iniciar sesión.';
    } on AuthException catch (e) {
      state = const AsyncValue.data(null);
      return e.message;
    } catch (e) {
      state = const AsyncValue.data(null);
      return e.toString();
    }
  }

  Future<String?> signInWithGoogle() =>
      _signInWithProvider(OAuthProvider.google);
  Future<String?> signInWithApple() =>
      _signInWithProvider(OAuthProvider.apple);
  Future<String?> signInWithFacebook() =>
      _signInWithProvider(OAuthProvider.facebook);

  Future<bool> signUp({
    required String email,
    required String password,
    required Map<String, dynamic> data,
  }) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      // emailRedirectTo: null forces Supabase to send a 6-digit OTP code
      // instead of a magic link (provided Supabase Auth template is set to
      // use `{{ .Token }}` rather than `{{ .ConfirmationURL }}`).
      final res = await Supabase.instance.client.auth.signUp(
        email: email,
        password: password,
        data: data,
        emailRedirectTo: null,
      );

      // Supabase returns user with empty identities when email already exists
      final user = res.user;
      if (user != null && (user.identities == null || user.identities!.isEmpty)) {
        throw Exception('user_already_exists');
      }

      // Verify we got a valid user back (email was sent)
      if (user == null) {
        throw Exception('signup_failed');
      }
    });
    return !state.hasError;
  }

  /// Verify the 6-digit code sent to the user's email during signup.
  ///
  /// Returns `null` on success, human-friendly error otherwise. Supports
  /// both `signup` and `email` OtpType so Supabase projects where the
  /// template was never switched over still work.
  Future<String?> verifySignupOtp({
    required String email,
    required String token,
  }) async {
    state = const AsyncValue.loading();
    try {
      // Primary: signup OTP
      AuthResponse? res;
      try {
        res = await Supabase.instance.client.auth.verifyOTP(
          type: OtpType.signup,
          email: email,
          token: token,
        );
      } on AuthApiException catch (e) {
        // If signup was already consumed by a magic link or the token was
        // sent as `email_change`/`email`, retry with email type.
        final m = e.message.toLowerCase();
        if (m.contains('expired') || m.contains('invalid')) rethrow;
        res = await Supabase.instance.client.auth.verifyOTP(
          type: OtpType.email,
          email: email,
          token: token,
        );
      }
      if (res.session == null || res.user == null) {
        state = const AsyncValue.data(null);
        return 'Código incorrecto.';
      }
      state = const AsyncValue.data(null);
      return null;
    } on AuthApiException catch (e) {
      state = AsyncValue.error(e, StackTrace.current);
      final m = e.message.toLowerCase();
      if (m.contains('expired')) return 'El código expiró. Pide uno nuevo.';
      if (m.contains('invalid') || m.contains('token')) {
        return 'Código incorrecto.';
      }
      if (m.contains('rate')) return 'Demasiados intentos. Espera.';
      return e.message;
    } catch (e) {
      state = AsyncValue.error(e, StackTrace.current);
      return 'Error: $e';
    }
  }

  /// Resend the signup OTP code.
  ///
  /// Returns `null` on success, or a human-friendly error message on failure
  /// (rate limit, unknown email, session issue, etc). Supabase throws
  /// `AuthApiException` with specific codes we can surface to the user.
  Future<String?> resendSignupOtp(String email) async {
    try {
      await Supabase.instance.client.auth.resend(
        type: OtpType.signup,
        email: email,
      );
      return null;
    } on AuthApiException catch (e) {
      final msg = e.message.toLowerCase();
      if (msg.contains('rate') || msg.contains('too many')) {
        return 'Demasiados intentos. Espera unos minutos.';
      }
      if (msg.contains('already') && msg.contains('confirm')) {
        return 'Tu email ya está verificado. Inicia sesión.';
      }
      if (msg.contains('not found') || msg.contains('no user')) {
        return 'No encontramos una cuenta con ese email. Regístrate primero.';
      }
      if (msg.contains('expired')) {
        return 'La sesión expiró. Vuelve a registrarte.';
      }
      return 'No se pudo reenviar: ${e.message}';
    } on AuthException catch (e) {
      return 'Error de autenticación: ${e.message}';
    } catch (e) {
      return 'Error inesperado: $e';
    }
  }
}
