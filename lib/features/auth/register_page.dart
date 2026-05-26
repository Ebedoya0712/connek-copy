import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';
import '../../core/theme/locale_provider.dart';
import 'controllers/login_controller.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class RegisterPage extends ConsumerStatefulWidget {
  const RegisterPage({super.key});
  @override
  ConsumerState<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends ConsumerState<RegisterPage> {
  final _firstNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _yearCtrl = TextEditingController();
  final _monthCtrl = TextEditingController();
  final _dayCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  bool _showPw = false;
  bool _showConfirm = false;
  int _step = -1; // -1 = picker, 0-2 = email steps
  String? _err;

  @override
  void dispose() {
    for (final c in [_firstNameCtrl, _lastNameCtrl, _emailCtrl, _phoneCtrl, _yearCtrl, _monthCtrl, _dayCtrl, _passwordCtrl, _confirmCtrl]) {
      try { c.dispose(); } catch (_) {}
    }
    super.dispose();
  }

  bool _validate() {
    setState(() => _err = null);
    switch (_step) {
      case 0:
        if (_firstNameCtrl.text.trim().isEmpty) return _fail('Enter your first name');
        if (_lastNameCtrl.text.trim().isEmpty) return _fail('Enter your last name');
        return true;
      case 1:
        final e = _emailCtrl.text.trim();
        if (e.isEmpty || !e.contains('@') || !e.contains('.')) return _fail('Enter a valid email');
        if (_phoneCtrl.text.trim().isEmpty) return _fail('Enter your phone number');
        final y = int.tryParse(_yearCtrl.text) ?? 0;
        final m = int.tryParse(_monthCtrl.text) ?? 0;
        final d = int.tryParse(_dayCtrl.text) ?? 0;
        if (y < 1920 || y > 2015 || m < 1 || m > 12 || d < 1 || d > 31) return _fail('Invalid date of birth');
        return true;
      case 2:
        if (_passwordCtrl.text.length < 6) return _fail('Password must be at least 6 characters');
        if (_passwordCtrl.text != _confirmCtrl.text) return _fail('Passwords do not match');
        return true;
    }
    return true;
  }

  bool _fail(String msg) { setState(() => _err = msg); return false; }

  void _next() {
    if (!_validate()) return;
    if (_step < 2) { setState(() => _step++); } else { _submit(); }
  }

  void _back() {
    if (_step > -1) setState(() { _step--; _err = null; });
    else context.canPop() ? context.pop() : context.go('/');
  }

  Future<void> _submit() async {
    if (!_validate()) return;
    final dob = '${_yearCtrl.text}-${_monthCtrl.text.padLeft(2, '0')}-${_dayCtrl.text.padLeft(2, '0')}';
    final ok = await ref.read(loginControllerProvider.notifier).signUp(
      email: _emailCtrl.text.trim(),
      password: _passwordCtrl.text,
      data: {
        'first_name': _firstNameCtrl.text.trim(),
        'last_name': _lastNameCtrl.text.trim(),
        'phone': _phoneCtrl.text.trim(),
        'dob': dob,
      },
    );
    if (ok && mounted) {
      context.go('/verify-email', extra: _emailCtrl.text.trim());
    } else if (mounted) {
      final s = ref.read(loginControllerProvider);
      final msg = s.whenOrNull(error: (e, _) => e.toString()) ?? '';
      setState(() => _err = _friendly(msg));
    }
  }

  String _friendly(String m) {
    final l = m.toLowerCase();
    if (l.contains('already registered') || l.contains('user_already_exists')) return 'This email is already registered. Try logging in.';
    if (l.contains('weak') || l.contains('password should')) return 'Password too weak. Use letters, numbers, and symbols.';
    if (l.contains('rate_limit') || l.contains('over_email')) return 'Too many attempts. Wait a moment.';
    if (l.contains('invalid') && l.contains('email')) return 'Invalid email format.';
    if (l.contains('network') || l.contains('socket')) return 'Connection error. Check your internet.';
    if (m.isNotEmpty && m != 'null') return m;
    return 'Could not create account. Please try again.';
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translationProvider).value ?? {};
    final loading = ref.watch(loginControllerProvider).isLoading;

    if (_step == -1) return _MethodPicker(t: t, loading: loading, parent: this);
    return _StepForm(step: _step, t: t, loading: loading, err: _err, parent: this);
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// METHOD PICKER — Choose how to sign up
// ═══════════════════════════════════════════════════════════════════════════════

class _MethodPicker extends StatelessWidget {
  final Map t;
  final bool loading;
  final _RegisterPageState parent;
  const _MethodPicker({required this.t, required this.loading, required this.parent});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const _BgCarousel(),
          // Gradient
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter, end: Alignment.bottomCenter,
                stops: const [0, 0.25, 0.55, 1],
                colors: [
                  CkColors.neutral900.withOpacity(0.2),
                  Colors.transparent,
                  CkColors.neutral900.withOpacity(0.8),
                  CkColors.neutral900,
                ],
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 8),
                  // Back
                  _CircleBtn(icon: HugeIcons.strokeRoundedArrowLeft01, onTap: () => parent._back()),
                  const Spacer(flex: 5),
                  // Logo
                  Image.asset('assets/images/conneck_logo_white.png', height: 30,
                    errorBuilder: (_, __, ___) => Text('CONNEK', style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral0, fontSize: 20, fontWeight: FontWeight.w900))),
                  const SizedBox(height: 16),
                  Text(t['register_pick_title'] ?? 'Create your\naccount', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 36, fontWeight: FontWeight.w800, color: CkColors.neutral0, height: 1.15)),
                  const SizedBox(height: 8),
                  Text(t['register_pick_sub'] ?? 'Join thousands of professionals', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 15, color: CkColors.white60)),
                  const Spacer(),
                  // Social buttons
                  _GlassBtn(
                    icon: HugeIcons.strokeRoundedGoogle,
                    label: 'Continue with Google',
                    onTap: loading
                        ? null
                        : () => _runSso(
                              context,
                              () => parent.ref
                                  .read(loginControllerProvider.notifier)
                                  .signInWithGoogle(),
                            ),
                  ),
                  const SizedBox(height: 10),
                  _GlassBtn(
                    icon: HugeIcons.strokeRoundedApple01,
                    label: 'Continue with Apple',
                    onTap: loading
                        ? null
                        : () => _runSso(
                              context,
                              () => parent.ref
                                  .read(loginControllerProvider.notifier)
                                  .signInWithApple(),
                            ),
                  ),
                  const SizedBox(height: 18),
                  // Divider
                  Row(children: [
                    Expanded(child: Container(height: 0.5, color: CkColors.white24)),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Text('or', style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.white30, fontSize: 13))),
                    Expanded(child: Container(height: 0.5, color: CkColors.white24)),
                  ]),
                  const SizedBox(height: 18),
                  // Email CTA
                  _GradientBtn(label: t['register_with_email'] ?? 'Sign up with Email', icon: HugeIcons.strokeRoundedMail01, onTap: () => parent.setState(() => parent._step = 0)),
                  const SizedBox(height: 24),
                  // Login link
                  Center(
                    child: GestureDetector(
                      onTap: () => context.go('/login'),
                      child: RichText(text: TextSpan(style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: CkColors.white38), children: [
                        const TextSpan(text: 'Already have an account? '),
                        TextSpan(text: 'Log in', style: TextStyle(color: CkColors.neutral0.withOpacity(0.9), fontWeight: FontWeight.w600)),
                      ])),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Run an SSO flow and surface any error via SnackBar. Success drives the
  /// session, which the global auth state listener handles separately.
  Future<void> _runSso(
    BuildContext context,
    Future<String?> Function() run,
  ) async {
    final err = await run();
    if (!context.mounted) return;
    if (err != null && err.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(err),
          backgroundColor: CkColors.error700,
        ),
      );
    }
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// STEP FORM — 3 steps for email registration
// ═══════════════════════════════════════════════════════════════════════════════

class _StepForm extends StatelessWidget {
  final int step;
  final Map t;
  final bool loading;
  final String? err;
  final _RegisterPageState parent;
  const _StepForm({required this.step, required this.t, required this.loading, this.err, required this.parent});

  static const _titles = ["What's your name?", 'Contact details', 'Create a password'];
  static const _subs = ["Let's get to know you", 'How can we reach you?', 'Make it strong and memorable'];
  static const _icons = [HugeIcons.strokeRoundedUser, HugeIcons.strokeRoundedMail01, HugeIcons.strokeRoundedLockPassword];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral50;
    final text = isDark ? CkColors.neutral0 : CkColors.neutral900;
    final muted = isDark ? CkColors.white38 : CkColors.black38;

    return Scaffold(
      backgroundColor: bg,
      // resizeToAvoidBottomInset es true por default; lo dejamos explícito
      // para que cuando aparezca el teclado el SafeArea reduzca su área y
      // el Column tenga menos espacio sin desbordar.
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        // LayoutBuilder + ConstrainedBox + IntrinsicHeight es la receta
        // estándar para Columns con un Expanded dentro que también deben
        // poder hacer scroll cuando la altura disponible es menor a la
        // requerida (teclado abierto, mensaje de error visible, pantalla
        // pequeña). Antes el Column tenía altura fija y desbordaba 0.5–96 px
        // según qué elementos opcionales estuvieran activos.
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 8),
                        // Back + progress
                        Row(children: [
                          _CircleBtn(icon: HugeIcons.strokeRoundedArrowLeft01, onTap: () => parent._back(), dark: isDark),
                          const SizedBox(width: 16),
                          ...List.generate(3, (i) => Expanded(child: AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            height: 3, margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              color: i <= step ? CkColors.primary500 : (isDark ? CkColors.white10 : CkColors.neutral1000.withOpacity(0.08)),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ))),
                        ]),
                        const SizedBox(height: 36),
                        // Step icon
                        Container(
                          width: 52, height: 52,
                          decoration: BoxDecoration(
                            color: CkColors.primary500.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Icon(_icons[step], color: CkColors.primary500, size: 24),
                        ),
                        const SizedBox(height: 20),
                        Text(t['register_step${step}_title'] ?? _titles[step], style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 28, fontWeight: FontWeight.w700, color: text)),
                        const SizedBox(height: 4),
                        Text(t['register_step${step}_sub'] ?? _subs[step], style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: muted)),
                        const SizedBox(height: 32),
                        // Fields — ya no necesita Expanded porque el outer
                        // SingleChildScrollView absorbe el sobrante.
                        _buildFields(isDark, text),
                        // Spacer empuja el botón al final cuando hay espacio
                        // libre, pero se colapsa cuando no lo hay.
                        const Spacer(),
                        // Error
                        if (err != null)
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(top: 16, bottom: 12),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: CkColors.error500.withOpacity(0.08),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: CkColors.error500.withOpacity(0.2)),
                            ),
                            child: Row(children: [
                              const Icon(HugeIcons.strokeRoundedAlert02, color: CkColors.error500, size: 18),
                              const SizedBox(width: 10),
                              Expanded(child: Text(err!, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: CkColors.error500))),
                            ]),
                          ),
                        // Button
                        _GradientBtn(
                          label: step < 2 ? 'Continue' : 'Create account',
                          icon: step < 2 ? HugeIcons.strokeRoundedArrowRight01 : HugeIcons.strokeRoundedCheckmarkCircle01,
                          onTap: loading ? null : () => parent._next(),
                          loading: loading,
                        ),
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildFields(bool isDark, Color text) {
    switch (step) {
      case 0:
        return Column(key: const ValueKey(0), children: [
          _Input(ctrl: parent._firstNameCtrl, label: 'First Name', hint: 'Juan', isDark: isDark, autofocus: true, icon: HugeIcons.strokeRoundedUser),
          const SizedBox(height: 16),
          _Input(ctrl: parent._lastNameCtrl, label: 'Last Name', hint: 'Pérez', isDark: isDark, icon: HugeIcons.strokeRoundedUser),
        ]);
      case 1:
        return Column(key: const ValueKey(1), children: [
          _Input(ctrl: parent._emailCtrl, label: 'Email', hint: 'you@email.com', isDark: isDark, autofocus: true, icon: HugeIcons.strokeRoundedMail01, keyboard: TextInputType.emailAddress),
          const SizedBox(height: 16),
          _Input(ctrl: parent._phoneCtrl, label: 'Phone', hint: '+1 809 555 0000', isDark: isDark, icon: HugeIcons.strokeRoundedSmartPhone01, keyboard: TextInputType.phone),
          const SizedBox(height: 16),
          _DatePickerField(
            yearCtrl: parent._yearCtrl,
            monthCtrl: parent._monthCtrl,
            dayCtrl: parent._dayCtrl,
            isDark: isDark,
          ),
        ]);
      case 2:
        return Column(key: const ValueKey(2), children: [
          _Input(
            ctrl: parent._passwordCtrl, label: 'Password', hint: '••••••••', isDark: isDark, autofocus: true,
            icon: HugeIcons.strokeRoundedLockPassword, obscure: !parent._showPw,
            onChanged: (_) => parent.setState(() {}),
            suffix: GestureDetector(
              onTap: () => parent.setState(() => parent._showPw = !parent._showPw),
              child: Icon(parent._showPw ? HugeIcons.strokeRoundedEye : HugeIcons.strokeRoundedViewOff, size: 18, color: CkColors.neutral500),
            ),
          ),
          const SizedBox(height: 16),
          _Input(
            ctrl: parent._confirmCtrl, label: 'Confirm Password', hint: '••••••••', isDark: isDark,
            icon: HugeIcons.strokeRoundedLockPassword, obscure: !parent._showConfirm,
            action: TextInputAction.done, onSubmit: (_) => parent._next(),
            onChanged: (_) => parent.setState(() {}),
            suffix: GestureDetector(
              onTap: () => parent.setState(() => parent._showConfirm = !parent._showConfirm),
              child: Icon(parent._showConfirm ? HugeIcons.strokeRoundedEye : HugeIcons.strokeRoundedViewOff, size: 18, color: CkColors.neutral500),
            ),
          ),
          const SizedBox(height: 20),
          // Password tips
          _PwTip(label: '6+ characters', ok: parent._passwordCtrl.text.length >= 6),
          _PwTip(label: 'Special character (!@#\$%...)', ok: RegExp(r'[!@#\$%^&*(),.?":{}|<>_\-+=/\\[\]]').hasMatch(parent._passwordCtrl.text)),
          _PwTip(label: 'Passwords match', ok: parent._passwordCtrl.text == parent._confirmCtrl.text && parent._confirmCtrl.text.isNotEmpty),
        ]);
      default: return const SizedBox.shrink();
    }
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// SHARED WIDGETS
// ═══════════════════════════════════════════════════════════════════════════════

class _BgCarousel extends StatefulWidget {
  const _BgCarousel();
  @override
  State<_BgCarousel> createState() => _BgCarouselState();
}

class _BgCarouselState extends State<_BgCarousel> {
  static const _videos = [
    'assets/auth-videos/204214-923594173_medium.mp4',
    'assets/auth-videos/253183_medium.mp4',
    'assets/auth-videos/299162_medium.mp4',
    'assets/auth-videos/177412-857376808_medium.mp4',
  ];
  static const _words = ['CONNECT', 'DISCOVER', 'RELAX', 'GROW'];

  @override
  Widget build(BuildContext context) {
    return _AuthVideoCarousel(videos: _videos, words: _words);
  }
}

/// Carrusel de fondo con videos en loop. Cambia automáticamente cuando
/// termina cada video, con preload del siguiente.
class _AuthVideoCarousel extends StatefulWidget {
  final List<String> videos;
  final List<String> words;
  const _AuthVideoCarousel({required this.videos, required this.words});

  @override
  State<_AuthVideoCarousel> createState() => _AuthVideoCarouselState();
}

const Duration _kVideoHold = Duration(seconds: 8);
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
    final c = VideoPlayerController.asset(widget.videos[idx]);
    try {
      await c.initialize();
      await c.setVolume(0);
      await c.setLooping(true);
      if (!mounted) {
        c.dispose();
        return;
      }
      final old = _ctrl;
      setState(() {
        _ctrl = c;
        _slot += 1;
      });
      try {
        await c.play();
      } catch (_) {}
      if (old != null) {
        Future<void>.delayed(_kFadeDuration + const Duration(milliseconds: 200),
            () async {
          try {
            await old.dispose();
          } catch (_) {}
        });
      }
      _rotateTimer?.cancel();
      _rotateTimer = Timer(_kVideoHold, _rotate);
    } catch (_) {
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
      content = const SizedBox.expand(
        key: ValueKey('fallback'),
        child: ColoredBox(color: CkColors.neutral900),
      );
    }

    return AnimatedSwitcher(
      duration: _kFadeDuration,
      switchInCurve: Curves.easeIn,
      switchOutCurve: Curves.easeOut,
      transitionBuilder: (child, anim) =>
          FadeTransition(opacity: anim, child: child),
      child: content,
    );
  }
}

class _CircleBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool dark;
  const _CircleBtn({required this.icon, required this.onTap, this.dark = true});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40, height: 40,
        decoration: BoxDecoration(shape: BoxShape.circle, color: dark ? CkColors.neutral0.withOpacity(0.1) : CkColors.neutral1000.withOpacity(0.05)),
        child: Icon(icon, size: 18, color: dark ? CkColors.neutral0 : CkColors.black87),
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
            height: 56, width: double.infinity,
            decoration: BoxDecoration(
              color: CkColors.neutral0.withOpacity(0.08),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: CkColors.neutral0.withOpacity(0.12)),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 20, color: CkColors.neutral0),
              const SizedBox(width: 12),
              Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 15, fontWeight: FontWeight.w500, color: CkColors.neutral0)),
            ]),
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
  const _GradientBtn({required this.label, required this.icon, this.onTap, this.loading = false});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 56, width: double.infinity,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(colors: [CkColors.primary500, CkColors.primary600]),
          boxShadow: [BoxShadow(color: CkColors.primary500.withOpacity(0.4), blurRadius: 20, offset: const Offset(0, 8))],
        ),
        child: loading
            ? const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: CkColors.neutral0)))
            : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icon, size: 18, color: CkColors.neutral0),
                const SizedBox(width: 10),
                Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 16, fontWeight: FontWeight.w600, color: CkColors.neutral0)),
              ]),
      ),
    );
  }
}

class _Input extends StatelessWidget {
  final TextEditingController ctrl;
  final String? label;
  final String hint;
  final bool isDark;
  final bool obscure;
  final bool autofocus;
  final IconData? icon;
  final TextInputType? keyboard;
  final TextInputAction action;
  final ValueChanged<String>? onSubmit;
  final ValueChanged<String>? onChanged;
  final Widget? suffix;

  const _Input({required this.ctrl, this.label, required this.hint, required this.isDark, this.obscure = false, this.autofocus = false, this.icon, this.keyboard, this.action = TextInputAction.next, this.onSubmit, this.onChanged, this.suffix});

  @override
  Widget build(BuildContext context) {
    final fill = isDark ? CkBnk.bnk1 : CkColors.neutral100;
    final text = isDark ? CkColors.neutral0 : CkColors.black87;
    final hintC = isDark ? CkColors.neutral0.withOpacity(0.2) : CkColors.neutral1000.withOpacity(0.2);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (label != null) ...[
        Text(label!, style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w500, fontSize: 13, color: text.withOpacity(0.7))),
        const SizedBox(height: 6),
      ],
      TextField(
        controller: ctrl, obscureText: obscure, autofocus: autofocus, keyboardType: keyboard,
        textInputAction: action, onSubmitted: onSubmit, onChanged: onChanged,
        style: TextStyle(fontFamily: 'GoogleSansFlex', color: text, fontSize: 15),
        decoration: InputDecoration(
          hintText: hint, hintStyle: TextStyle(color: hintC),
          filled: true, fillColor: fill,
          prefixIcon: icon != null ? Icon(icon, size: 18, color: isDark ? CkColors.white24 : CkColors.black26) : null,
          suffixIcon: suffix != null ? Padding(padding: const EdgeInsets.only(right: 12), child: suffix) : null,
          suffixIconConstraints: const BoxConstraints(minWidth: 20, minHeight: 20),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: CkColors.primary500, width: 1.5)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        ),
      ),
    ]);
  }
}

class _DatePickerField extends StatelessWidget {
  final TextEditingController yearCtrl;
  final TextEditingController monthCtrl;
  final TextEditingController dayCtrl;
  final bool isDark;

  const _DatePickerField({required this.yearCtrl, required this.monthCtrl, required this.dayCtrl, required this.isDark});

  String get _displayText {
    if (yearCtrl.text.isEmpty) return '';
    return '${dayCtrl.text.padLeft(2, '0')}/${monthCtrl.text.padLeft(2, '0')}/${yearCtrl.text}';
  }

  /// Opens the native Material date picker — lightweight, zero third-party
  /// dependency, instant on web. Replaces the old CupertinoDatePicker in a
  /// bottom sheet which was laggy and imported a heavy theme stack.
  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final initial = DateTime.tryParse(
          '${yearCtrl.text}-${monthCtrl.text.padLeft(2, '0')}-${dayCtrl.text.padLeft(2, '0')}',
        ) ??
        DateTime(2000, 1, 1);
    final base = initial.isBefore(DateTime(1920)) || initial.isAfter(now)
        ? DateTime(2000, 1, 1)
        : initial;

    final picked = await showDatePicker(
      context: context,
      initialDate: base,
      firstDate: DateTime(1920),
      lastDate: now,
      helpText: 'Fecha de nacimiento',
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
      builder: (ctx, child) {
        final theme = Theme.of(ctx);
        return Theme(
          data: theme.copyWith(
            colorScheme: theme.colorScheme.copyWith(
              primary: CkColors.primary500,
            ),
          ),
          child: child ?? const SizedBox(),
        );
      },
    );

    if (picked != null) {
      yearCtrl.text = picked.year.toString();
      monthCtrl.text = picked.month.toString();
      dayCtrl.text = picked.day.toString();
      (context as Element).markNeedsBuild();
    }
  }

  @override
  Widget build(BuildContext context) {
    final fill = isDark ? CkBnk.bnk1 : CkColors.neutral100;
    final textColor = isDark ? CkColors.neutral0 : CkColors.black87;
    final hintColor = isDark ? CkColors.neutral0.withOpacity(0.2) : CkColors.neutral1000.withOpacity(0.2);
    final display = _displayText;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Date of Birth', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w500, fontSize: 13, color: textColor.withOpacity(0.7))),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: () => _pick(context),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(HugeIcons.strokeRoundedCalendar01, size: 18, color: isDark ? CkColors.white24 : CkColors.black26),
                const SizedBox(width: 12),
                Text(
                  display.isEmpty ? 'Select your birthday' : display,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 15,
                    color: display.isEmpty ? hintColor : textColor,
                  ),
                ),
                const Spacer(),
                Icon(HugeIcons.strokeRoundedArrowDown01, size: 16, color: isDark ? CkColors.white24 : CkColors.black26),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _PwTip extends StatelessWidget {
  final String label;
  final bool ok;
  const _PwTip({required this.label, required this.ok});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 20, height: 20,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: ok ? CkColors.success500 : (isDark ? CkColors.white10 : CkColors.neutral1000.withOpacity(0.06)),
          ),
          child: ok ? const Icon(Icons.check, size: 12, color: CkColors.neutral0) : null,
        ),
        const SizedBox(width: 10),
        Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: ok ? CkColors.success500 : (isDark ? CkColors.white30 : CkColors.neutral1000.withOpacity(0.3)))),
      ]),
    );
  }
}
