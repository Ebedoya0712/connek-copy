import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:video_player/video_player.dart';

import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/locale_provider.dart';
import '../../core/network/api_client.dart';
import '../../features/settings/providers/profile_provider.dart';
import '../../features/security/widgets/two_factor_dialog.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import '../../features/auth/providers/accounts_provider.dart';
import 'controllers/login_controller.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});
  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _emailFocus = FocusNode();
  final _passFocus = FocusNode();
  bool _obscure = true;
  String? _err;
  // Etapa: 0 = email, 1 = password
  int _stage = 0;
  bool _showWelcome = false;

  @override
  void dispose() {
    try {
      _emailCtrl.dispose();
      _passCtrl.dispose();
      _emailFocus.dispose();
      _passFocus.dispose();
    } catch (_) {}
    super.dispose();
  }

  /// Avanza de etapa email → password con validación básica.
  void _continueWithEmail() {
    final email = _emailCtrl.text.trim().toLowerCase();
    if (email.isEmpty || !email.contains('@') || !email.contains('.')) {
      setState(() => _err = 'Ingresa un correo válido');
      return;
    }
    setState(() {
      _err = null;
      _stage = 1;
    });
    Future.delayed(const Duration(milliseconds: 250), () {
      if (mounted) _passFocus.requestFocus();
    });
  }

  void _backToEmail() {
    setState(() {
      _err = null;
      _stage = 0;
      _passCtrl.clear();
    });
    Future.delayed(const Duration(milliseconds: 250), () {
      if (mounted) _emailFocus.requestFocus();
    });
  }

  Future<void> _handleGoogleLogin() => _handleSso(
        () => ref
            .read(loginControllerProvider.notifier)
            .signInWithGoogle(),
      );

  Future<void> _handleAppleLogin() => _handleSso(
        () => ref
            .read(loginControllerProvider.notifier)
            .signInWithApple(),
      );

  /// Run an SSO flow and surface any error to the user. Success drives the
  /// session, which the auth state listener handles separately (welcome
  /// overlay + navigation), so we don't push routes here.
  Future<void> _handleSso(Future<String?> Function() run) async {
    setState(() => _err = null);
    final err = await run();
    if (!mounted) return;
    if (err != null && err.isNotEmpty) {
      setState(() => _err = err);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(err),
          backgroundColor: CkColors.error700,
        ),
      );
    }
  }

  /// Muestra overlay "Bienvenido a Connek" + animación, luego navega a /.
  Future<void> _showWelcomeAndGo() async {
    if (!mounted) return;
    setState(() => _showWelcome = true);
    await Future.delayed(const Duration(milliseconds: 1800));
    if (mounted) context.go('/');
  }

  Future<void> _signIn() async {
    final email = _emailCtrl.text.trim().toLowerCase();
    final pass = _passCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _err = 'Enter a valid email');
      return;
    }
    if (pass.isEmpty) {
      setState(() => _err = 'Enter your password');
      return;
    }
    setState(() => _err = null);

    final api = ref.read(apiClientProvider);

    // 1) Ban check BEFORE attempting Supabase (so a banned user never even
    //    hits Supabase auth and we show them the countdown right away).
    try {
      final banRes = await api.get('/auth/check-ban?email=${Uri.encodeQueryComponent(email)}');
      if (banRes is Map && banRes['banned'] == true) {
        _showBannedDialog(banRes['banned_until']?.toString());
        return;
      }
    } catch (_) {
      // Fail-open: if backend is unreachable we don't want to lock out
      // legitimate users. Logging only.
    }

    final ctrl = ref.read(loginControllerProvider.notifier);
    final ok = await ctrl.signIn(email, pass);

    if (!ok) {
      // Invalid credentials — record the violation so brute-force gets banned.
      await _recordViolation(email, reason: 'invalid_password');
      if (mounted) {
        final s = ref.read(loginControllerProvider);
        final msg = s.whenOrNull(error: (e, _) => e.toString()) ?? '';
        setState(() => _err = _friendly(msg));
      }
      return;
    }
    if (!mounted) return;

    if (!ctrl.isEmailVerified) {
      // Unverified email — count as a violation too. After N attempts the
      // user gets banned, so this is also protection from bots probing for
      // real email addresses on the platform.
      final state = await _recordViolation(email, reason: 'unverified_login');
      if (!mounted) return;

      if (state != null && state['banned'] == true) {
        _showBannedDialog(state['banned_until']?.toString());
        // Kill the session so they can't sneak past the guard.
        await Supabase.instance.client.auth.signOut();
        return;
      }

      final left = state?['attempts_left'];
      final warn = left != null && left is num && left <= 2
          ? 'Cuenta no verificada. Te quedan $left intentos antes del bloqueo de 4 días.'
          : 'Tu cuenta aún no está verificada. Ingresa el código que enviamos a tu correo.';

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(warn),
          duration: const Duration(seconds: 5),
          backgroundColor: (left is num && left <= 2)
              ? CkColors.error500
              : null,
        ),
      );
      context.go('/verify-email', extra: email);
      return;
    }

    // Clear any previous violations on successful login + verified email.
    try {
      await api.post('/auth/clear-violations', body: {'email': email});
    } catch (_) {}

    // ── 2FA gate ────────────────────────────────────────────────────────────
    // Esperamos a que el profile se cargue para saber si 2FA está activo.
    // Si lo está, mostramos el dialog. Si el usuario falla / cancela, signOut.
    try {
      final profile = await ref.read(profileProvider.future);
      if (profile?.twoFactorEnabled == true) {
        if (!mounted) return;
        final verified = await TwoFactorDialog.show(
          context,
          title: 'Verifica tu identidad',
          description:
              'Tu cuenta tiene activada la verificación en 2 pasos. Te enviamos un código a tu correo.',
        );
        if (!verified) {
          // Cerrar sesión: el usuario no completó 2FA
          await Supabase.instance.client.auth.signOut();
          if (mounted) {
            setState(() => _err = 'Verificación 2FA cancelada');
          }
          return;
        }
      }
    } catch (e) {
      // Si falla el fetch del profile, mejor pasar (no romper login)
    }

    if (mounted) _showWelcomeAndGo();
  }

  String _friendly(String m) {
    final l = m.toLowerCase();
    if (l.contains('invalid login')) return 'Incorrect email or password';
    if (l.contains('email not confirmed'))
      return 'Please verify your email first';
    if (l.contains('rate_limit') || l.contains('over_email'))
      return 'Too many attempts. Wait a moment.';
    if (l.contains('network') || l.contains('socket'))
      return 'Connection error. Check your internet.';
    if (m.isNotEmpty && m != 'null') return m;
    return 'Could not sign in. Please try again.';
  }

  // ── Anti-bruteforce helpers ───────────────────────────────────────────────

  Future<Map<String, dynamic>?> _recordViolation(
    String email, {
    required String reason,
  }) async {
    try {
      final api = ref.read(apiClientProvider);
      final res = await api.post(
        '/auth/violation',
        body: {'email': email, 'reason': reason},
      );
      if (res is Map<String, dynamic>) return res;
      if (res is Map) return Map<String, dynamic>.from(res);
      return null;
    } catch (_) {
      return null;
    }
  }

  void _showBannedDialog(String? bannedUntilIso) {
    DateTime? until;
    if (bannedUntilIso != null) {
      try {
        until = DateTime.parse(bannedUntilIso).toLocal();
      } catch (_) {}
    }
    final hoursLeft = until != null
        ? until.difference(DateTime.now()).inHours
        : 96;
    final daysLeft = (hoursLeft / 24).ceil();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        icon: const Icon(
          HugeIcons.strokeRoundedAlert02,
          color: CkColors.error500,
          size: 48,
        ),
        title: Text(
          'Acceso bloqueado',
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Detectamos múltiples intentos fallidos de inicio de sesión con '
              'tu correo. Por seguridad tu cuenta está temporalmente '
              'bloqueada.',
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: CkColors.error500.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    HugeIcons.strokeRoundedClock01,
                    color: CkColors.error500,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    daysLeft > 0
                        ? 'Espera ${daysLeft}d (~${hoursLeft}h)'
                        : 'Espera ~${hoursLeft}h',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: CkColors.error500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Si crees que esto es un error, escríbenos a soporte.',
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 11,
                color: CkColors.neutral600,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translationProvider).value ?? {};
    final loading = ref.watch(loginControllerProvider).isLoading;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: CkColors.neutral1000,
      extendBodyBehindAppBar: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // ── Background a pantalla completa ────────────────────────────
          const Positioned.fill(child: _LoginBgCarousel()),

          // ── Gradient overlay: leve arriba, fuerte abajo ──────────────
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0, 0.35, 0.6, 1],
                  colors: [
                    CkColors.neutral1000.withValues(alpha: 0.25),
                    Colors.transparent,
                    CkColors.neutral1000.withValues(alpha: 0.7),
                    CkColors.neutral900,
                  ],
                ),
              ),
            ),
          ),

          // ── Botón Back + logo Connek arriba ─────────────────────────
          Positioned(
            top: MediaQuery.paddingOf(context).top + 12,
            left: 16,
            right: 16,
            child: Row(
              children: [
                _CircleBtn(
                  icon: HugeIcons.strokeRoundedArrowLeft01,
                  onTap: () =>
                      context.canPop() ? context.pop() : context.go('/'),
                ),
                const SizedBox(width: 12),
                Image.asset(
                  'assets/images/conneck_logo_white.png',
                  height: 24,
                  errorBuilder: (_, __, ___) => Text(
                    'CONNEK',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.neutral0,
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Form abajo ───────────────────────────────────────────────
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  28, 24, 28,
                  16 + MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                  // Título cambia según etapa. Apple-style: paso a paso.
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 350),
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 0.08),
                          end: Offset.zero,
                        ).animate(anim),
                        child: child,
                      ),
                    ),
                    child: _stage == 0
                        ? Column(
                            key: const ValueKey('title-email'),
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t['login_title'] ?? 'Bienvenido',
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 28,
                                  fontWeight: FontWeight.w800,
                                  color: CkColors.neutral0,
                                  height: 1.15,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Ingresa tu correo para continuar',
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 15,
                                  color: CkColors.white60,
                                ),
                              ),
                            ],
                          )
                        : Column(
                            key: const ValueKey('title-pass'),
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Hola de nuevo 👋',
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 30,
                                  fontWeight: FontWeight.w800,
                                  color: CkColors.neutral0,
                                  height: 1.15,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _emailCtrl.text.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 14,
                                  color: CkColors.white70,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                  ),
                  const SizedBox(height: 28),

                  // Form: AnimatedSwitcher entre email y password
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 320),
                    transitionBuilder: (child, anim) {
                      final slide = Tween<Offset>(
                        begin: Offset(_stage == 0 ? -0.15 : 0.15, 0),
                        end: Offset.zero,
                      ).animate(CurvedAnimation(
                          parent: anim, curve: Curves.easeOutCubic));
                      return FadeTransition(
                        opacity: anim,
                        child: SlideTransition(
                            position: slide, child: child),
                      );
                    },
                    child: _stage == 0
                        ? _buildEmailStage(t, loading)
                        : _buildPasswordStage(t, loading),
                  ),

                  const SizedBox(height: 18),

                  // Error
                  if (_err != null)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: CkColors.error500.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color:
                              CkColors.error500.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(HugeIcons.strokeRoundedAlert02,
                              color: CkColors.error500, size: 18),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _err!,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 13,
                                color: CkColors.error500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // Botón principal
                  _GradientBtn(
                    label: _stage == 0
                        ? (t['continue'] ?? 'Continuar')
                        : (t['sign_in_button'] ?? 'Iniciar sesión'),
                    icon: _stage == 0
                        ? HugeIcons.strokeRoundedArrowRight01
                        : HugeIcons.strokeRoundedLogin01,
                    onTap: loading
                        ? null
                        : (_stage == 0 ? _continueWithEmail : _signIn),
                    loading: loading,
                  ),

                  const SizedBox(height: 18),

                  // SSO buttons (only on email stage)
                  if (_stage == 0) ...[
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                              height: 0.5, color: CkColors.white24),
                        ),
                        Padding(
                          padding:
                              const EdgeInsets.symmetric(horizontal: 14),
                          child: Text(
                            t['or_continue_with'] ?? 'o continúa con SSO',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              color: CkColors.white30,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Container(
                              height: 0.5, color: CkColors.white24),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _SsoBtn(
                            icon: HugeIcons.strokeRoundedGoogle,
                            label: 'Google',
                            onTap: loading ? null : _handleGoogleLogin,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _SsoBtn(
                            icon: HugeIcons.strokeRoundedApple01,
                            label: 'Apple',
                            onTap: loading ? null : _handleAppleLogin,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // Register link
                    Center(
                      child: GestureDetector(
                        onTap: () => context.push('/register'),
                        child: RichText(
                          text: TextSpan(
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 13,
                              color: CkColors.white38,
                            ),
                            children: [
                              TextSpan(
                                text: t['no_account'] ??
                                    "¿No tienes cuenta? ",
                              ),
                              TextSpan(
                                text: t['sign_up_link'] ?? 'Regístrate',
                                style: TextStyle(
                                  color: CkColors.neutral0.withValues(alpha: 0.9),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ] else ...[
                    // Botón "Cambiar correo" en etapa password
                    Center(
                      child: TextButton.icon(
                        onPressed: _backToEmail,
                        icon: const Icon(HugeIcons.strokeRoundedArrowLeft01,
                            size: 14, color: CkColors.white60),
                        label: Text(
                          'Cambiar correo',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 13,
                            color: CkColors.white60,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                ],
              ),
            ),
            ),
          ),
          // Welcome overlay (post-login animación)
          if (_showWelcome) const _WelcomeOverlay(),
        ],
      ),
    );
  }

  // ── Stages ────────────────────────────────────────────────────────────────

  Widget _buildEmailStage(Map<String, String> t, bool loading) {
    return Column(
      key: const ValueKey('stage-email'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _LoginField(
          ctrl: _emailCtrl,
          focusNode: _emailFocus,
          label: 'Email',
          hint: 'tu@correo.com',
          icon: HugeIcons.strokeRoundedMail01,
          keyboard: TextInputType.emailAddress,
          action: TextInputAction.go,
          onSubmit: (_) => _continueWithEmail(),
        ),
      ],
    );
  }

  Widget _buildPasswordStage(Map<String, String> t, bool loading) {
    return Column(
      key: const ValueKey('stage-pass'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _LoginField(
          ctrl: _passCtrl,
          focusNode: _passFocus,
          label: 'Contraseña',
          hint: '••••••••',
          icon: HugeIcons.strokeRoundedLockPassword,
          obscure: _obscure,
          action: TextInputAction.done,
          onSubmit: (_) => _signIn(),
          suffix: GestureDetector(
            onTap: () => setState(() => _obscure = !_obscure),
            child: Icon(
              _obscure
                  ? HugeIcons.strokeRoundedEye
                  : HugeIcons.strokeRoundedViewOff,
              size: 18,
              color: CkColors.white30,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerRight,
          child: GestureDetector(
            onTap: () => context.push('/forgot-password'),
            child: Text(
              t['forgot_password'] ?? '¿Olvidaste tu contraseña?',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                color: CkColors.primary400,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// SHARED WIDGETS
// ═══════════════════════════════════════════════════════════════════════════════

class _LoginBgCarousel extends StatefulWidget {
  const _LoginBgCarousel();
  @override
  State<_LoginBgCarousel> createState() => _LoginBgCarouselState();
}

class _LoginBgCarouselState extends State<_LoginBgCarousel> {
  static const _videos = [
    'assets/auth-videos/204214-923594173_medium.mp4',
    'assets/auth-videos/253183_medium.mp4',
    'assets/auth-videos/299162_medium.mp4',
    'assets/auth-videos/177412-857376808_medium.mp4',
  ];
  static const _words = ['WELCOME', 'MANAGE', 'CONNECT', 'GROW'];

  @override
  Widget build(BuildContext context) {
    return _AuthVideoCarousel(videos: _videos, words: _words);
  }
}

/// Carrusel de fondo con videos en loop.
/// Cada video muestra una palabra superpuesta. Cambia automáticamente.
class _AuthVideoCarousel extends StatefulWidget {
  final List<String> videos;
  final List<String> words;
  const _AuthVideoCarousel({required this.videos, required this.words});

  @override
  State<_AuthVideoCarousel> createState() => _AuthVideoCarouselState();
}

/// Cuánto tiempo se queda visible cada video.
const Duration _kVideoHold = Duration(seconds: 8);

/// Duración del fade entre videos.
const Duration _kFadeDuration = Duration(milliseconds: 800);

class _AuthVideoCarouselState extends State<_AuthVideoCarousel> {
  int _idx = 0;
  VideoPlayerController? _ctrl;
  Timer? _rotateTimer;
  int _slot = 0;

  @override
  void initState() {
    super.initState();
    _loadVideo(_idx);
  }

  Future<void> _loadVideo(int idx) async {
    final asset = widget.videos[idx];
    debugPrint('🎬 loading slot=${_slot + 1} idx=$idx');
    final c = VideoPlayerController.asset(asset);
    try {
      await c.initialize();
      await c.setVolume(0);
      await c.setLooping(true);
      if (!mounted) {
        c.dispose();
        return;
      }
      // Capturar el viejo ANTES del setState.
      final old = _ctrl;
      setState(() {
        _ctrl = c;
        _slot += 1;
      });
      try {
        await c.play();
      } catch (e) {
        debugPrint('🎬 play() rechazado: $e');
      }
      // Dispose del viejo después de que el nuevo se renderice y el fade termine.
      if (old != null) {
        Future<void>.delayed(_kFadeDuration + const Duration(milliseconds: 200),
            () async {
          try {
            await old.dispose();
          } catch (_) {}
        });
      }
      debugPrint('🎬 ready slot=$_slot playing=${c.value.isPlaying}');
      // Programar siguiente rotación.
      _rotateTimer?.cancel();
      _rotateTimer = Timer(_kVideoHold, _rotate);
    } catch (e) {
      debugPrint('❌ failed to load $asset: $e');
      c.dispose();
      if (mounted) {
        _rotateTimer?.cancel();
        _rotateTimer = Timer(const Duration(seconds: 1), _rotate);
      }
    }
  }

  void _rotate() {
    if (!mounted) return;
    final newIdx = (_idx + 1) % widget.videos.length;
    _idx = newIdx;
    _loadVideo(newIdx);
  }

  @override
  void dispose() {
    _rotateTimer?.cancel();
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _ctrl;
    final ready = ctrl != null && ctrl.value.isInitialized;

    Widget content;
    if (ready) {
      content = SizedBox.expand(
        key: ValueKey('vid_$_slot'),
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: ctrl.value.size.width,
            height: ctrl.value.size.height,
            child: VideoPlayer(ctrl, key: ValueKey('player_$_slot')),
          ),
        ),
      );
    } else {
      content = SizedBox.expand(
        key: const ValueKey('fallback'),
        child: Image.asset(
          'assets/images/loginWeb.png',
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) =>
              Container(color: CkColors.neutral900),
        ),
      );
    }

    return AnimatedSwitcher(
      duration: _kFadeDuration,
      switchInCurve: Curves.easeIn,
      switchOutCurve: Curves.easeOut,
      transitionBuilder: (child, anim) =>
          FadeTransition(opacity: anim, child: child),
      // layoutBuilder default apila los hijos para que ambos se vean
      // simultáneamente durante el fade — eso da el efecto crossfade.
      child: content,
    );
  }
}

class _CircleBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _CircleBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: CkColors.neutral0.withOpacity(0.1),
        ),
        child: Icon(icon, size: 18, color: CkColors.neutral0),
      ),
    );
  }
}

class _GlassBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  const _GlassBtn({required this.icon, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            height: 54,
            width: double.infinity,
            decoration: BoxDecoration(
              color: CkColors.neutral0.withOpacity(0.08),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: CkColors.neutral0.withOpacity(0.12)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 20, color: CkColors.neutral0),
                const SizedBox(width: 12),
                Text(
                  label,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: CkColors.neutral0,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GradientBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool loading;
  const _GradientBtn({
    required this.label,
    required this.icon,
    this.onTap,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 56,
        width: double.infinity,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(
            colors: [CkColors.primary500, CkColors.primary600],
          ),
          boxShadow: [
            BoxShadow(
              color: CkColors.primary500.withOpacity(0.4),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: loading
            ? const Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: CkColors.neutral0,
                  ),
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 18, color: CkColors.neutral0),
                  const SizedBox(width: 10),
                  Text(
                    label,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: CkColors.neutral0,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _LoginField extends StatelessWidget {
  final TextEditingController ctrl;
  final String label;
  final String hint;
  final IconData icon;
  final bool obscure;
  final TextInputType? keyboard;
  final TextInputAction action;
  final ValueChanged<String>? onSubmit;
  final Widget? suffix;
  final FocusNode? focusNode;

  const _LoginField({
    required this.ctrl,
    required this.label,
    required this.hint,
    required this.icon,
    this.obscure = false,
    this.keyboard,
    this.action = TextInputAction.next,
    this.onSubmit,
    this.suffix,
    this.focusNode,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontWeight: FontWeight.w500,
            fontSize: 13,
            color: CkColors.white60,
          ),
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: TextField(
              controller: ctrl,
              focusNode: focusNode,
              obscureText: obscure,
              keyboardType: keyboard,
              textInputAction: action,
              onSubmitted: onSubmit,
              style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral0, fontSize: 15),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: TextStyle(color: CkColors.neutral0.withOpacity(0.2)),
                filled: true,
                fillColor: CkColors.neutral0.withOpacity(0.06),
                prefixIcon: Icon(icon, size: 18, color: CkColors.white24),
                suffixIcon: suffix != null
                    ? Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: suffix,
                      )
                    : null,
                suffixIconConstraints: const BoxConstraints(
                  minWidth: 20,
                  minHeight: 20,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: CkColors.neutral0.withOpacity(0.1)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: CkColors.neutral0.withOpacity(0.1)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(
                    color: CkColors.primary500,
                    width: 1.5,
                  ),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ─── SSO Button compacto (Google / Apple) ──────────────────────────────────

class _SsoBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  const _SsoBtn({required this.icon, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            height: 52,
            decoration: BoxDecoration(
              color: CkColors.neutral0.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.14)),
            ),
            alignment: Alignment.center,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: CkColors.neutral0, size: 18),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: CkColors.neutral0,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Welcome overlay tras login exitoso ────────────────────────────────────

class _WelcomeOverlay extends StatefulWidget {
  const _WelcomeOverlay();

  @override
  State<_WelcomeOverlay> createState() => _WelcomeOverlayState();
}

class _WelcomeOverlayState extends State<_WelcomeOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _fade;
  late final Animation<double> _scale;
  late final Animation<double> _logoOpacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..forward();
    _fade = CurvedAnimation(
      parent: _ctrl,
      curve: const Interval(0.0, 0.4, curve: Curves.easeOut),
    );
    _scale = Tween<double>(begin: 0.8, end: 1.0).animate(CurvedAnimation(
      parent: _ctrl,
      curve: const Interval(0.0, 0.6, curve: Curves.easeOutBack),
    ));
    _logoOpacity = CurvedAnimation(
      parent: _ctrl,
      curve: const Interval(0.2, 0.7, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: FadeTransition(
        opacity: _fade,
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                CkColors.neutral900,
                CkColors.primary500,
                CkColors.secondary500,
              ],
            ),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ScaleTransition(
                  scale: _scale,
                  child: FadeTransition(
                    opacity: _logoOpacity,
                    child: Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        color: CkColors.white12,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: CkColors.neutral0.withValues(alpha: 0.4),
                          width: 1.5,
                        ),
                      ),
                      child: const Icon(
                        HugeIcons.strokeRoundedCheckmarkCircle02,
                        color: CkColors.neutral0,
                        size: 56,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                FadeTransition(
                  opacity: _logoOpacity,
                  child: Text(
                    'Bienvenido a',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: CkColors.neutral0.withValues(alpha: 0.85),
                      letterSpacing: 1,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                ScaleTransition(
                  scale: _scale,
                  child: FadeTransition(
                    opacity: _logoOpacity,
                    child: Text(
                      'CONNEK',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 48,
                        fontWeight: FontWeight.w900,
                        color: CkColors.neutral0,
                        letterSpacing: 8,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
