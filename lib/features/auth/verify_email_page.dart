import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:go_router/go_router.dart';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:animate_do/animate_do.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_tokens.dart';
import '../../core/network/api_client.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import 'controllers/login_controller.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Signup email verification via 6-digit OTP code.
class VerifyEmailPage extends ConsumerStatefulWidget {
  final String? email;
  const VerifyEmailPage({super.key, this.email});

  @override
  ConsumerState<VerifyEmailPage> createState() => _VerifyEmailPageState();
}

class _VerifyEmailPageState extends ConsumerState<VerifyEmailPage>
    with SingleTickerProviderStateMixin {
  Timer? _cooldownTimer;
  int _cooldown = 0;
  bool _sending = false;
  bool _verifying = false;
  late AnimationController _orbController;
  String? _email;

  // OTP code input — 6 digits (eagerly initialized so hot reload never hits
  // a LateInitializationError).
  final List<TextEditingController> _codeCtrls = <TextEditingController>[
    TextEditingController(), TextEditingController(), TextEditingController(),
    TextEditingController(), TextEditingController(), TextEditingController(),
  ];
  final List<FocusNode> _codeNodes = <FocusNode>[
    FocusNode(), FocusNode(), FocusNode(),
    FocusNode(), FocusNode(), FocusNode(),
  ];

  @override
  void initState() {
    super.initState();
    _email = widget.email ??
        Supabase.instance.client.auth.currentUser?.email ??
        Supabase.instance.client.auth.currentSession?.user.email;
    _orbController = AnimationController(
      vsync: this,
      duration: AppDurations.longLoop,
    )..repeat();

    // Ask the backend for the current resend-cooldown state (progressive
    // backoff lives server-side — local timer is just a visual countdown).
    _syncCooldownFromBackend();
  }

  Future<void> _syncCooldownFromBackend() async {
    final email = _email;
    if (email == null || email.isEmpty) {
      _cooldown = 30;
      _startCooldownTimer();
      return;
    }
    try {
      final res = await ref
          .read(apiClientProvider)
          .get('/auth/check-ban', queryParameters: {'email': email});
      if (!mounted) return;
      if (res is Map) {
        final wait = res['resend_wait_seconds'];
        final canResend = res['can_resend_now'] == true;
        setState(() {
          _cooldown = (!canResend && wait is num) ? wait.toInt() : 0;
        });
        if (_cooldown > 0) _startCooldownTimer();
        return;
      }
    } catch (_) {}
    // Fail-open: fall back to a short local cooldown.
    setState(() => _cooldown = 30);
    _startCooldownTimer();
  }

  String _fmtCooldown(int seconds) {
    if (seconds < 60) return '${seconds}s';
    if (seconds < 3600) return '${(seconds / 60).ceil()}min';
    if (seconds < 86400) return '${(seconds / 3600).ceil()}h';
    return '${(seconds / 86400).ceil()}d';
  }

  void _startCooldownTimer() {
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _cooldown--;
        if (_cooldown <= 0) timer.cancel();
      });
    });
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _orbController.dispose();
    for (final c in _codeCtrls) c.dispose();
    for (final n in _codeNodes) n.dispose();
    super.dispose();
  }

  String get _code {
    final buf = StringBuffer();
    for (final c in _codeCtrls) {
      buf.write(c.text);
    }
    return buf.toString();
  }

  Future<void> _verifyCode() async {
    final email = _email;
    final code = _code;
    if (email == null) {
      AppToast.showError(context,
          title: 'Error', description: 'No email found. Register again.');
      return;
    }
    if (code.length != 6) {
      AppToast.showError(context,
          title: 'Código incompleto',
          description: 'Ingresa los 6 dígitos del correo.');
      return;
    }

    setState(() => _verifying = true);
    final errMsg = await ref
        .read(loginControllerProvider.notifier)
        .verifySignupOtp(email: email, token: code);
    if (!mounted) return;
    setState(() => _verifying = false);

    if (errMsg != null) {
      // Report the failed attempt — backend tracks attempts-per-code and
      // escalates the resend cooldown when all 5 attempts for this code burn.
      final state = await _recordOtpAttempt(email, success: false);
      if (!mounted) return;
      final left = state?['otp_attempts_left'];
      final escalated = state?['escalated'] == true;
      String suffix = '';
      if (left is num && left > 0 && left <= 2) {
        suffix = ' Te quedan ${left.toInt()} intento${left == 1 ? '' : 's'}.';
      } else if (left is num && left == 0) {
        suffix = ' Sin intentos en este código — pide uno nuevo.';
      }
      AppToast.showError(context,
          title: 'Código inválido', description: '$errMsg$suffix');
      if (escalated) {
        // Resync cooldown: backend just pushed next_resend_allowed_at forward.
        await _syncCooldownFromBackend();
      }
      for (final c in _codeCtrls) {
        c.clear();
      }
      _codeNodes.first.requestFocus();
      return;
    }

    // Success: tell backend so it can wipe all counters for this email.
    await _recordOtpAttempt(email, success: true);

    // Create client record in backend
    final user = Supabase.instance.client.auth.currentUser;
    if (user != null) await _createClient(user);
    if (mounted) context.go('/');
  }

  Future<Map<String, dynamic>?> _recordOtpAttempt(
    String email, {
    required bool success,
  }) async {
    try {
      final res = await ref.read(apiClientProvider).post(
        '/auth/otp-attempt',
        body: {'email': email, 'success': success},
      );
      if (res is Map) return Map<String, dynamic>.from(res);
    } catch (_) {}
    return null;
  }

  Future<void> _createClient(User user) async {
    try {
      final meta = user.userMetadata ?? {};
      await ref.read(apiClientProvider).post('/clients/create', body: {
        'user_id': user.id,
        'dob': meta['dob'] ?? '',
        'email': user.email ?? '',
        'first_name': meta['first_name'] ?? '',
        'last_name': meta['last_name'] ?? '',
        'phone': meta['phone'] ?? '',
        'has_business': false,
        'photo_id': null,
        'images': '[]',
        'profile_url': null,
        'banner_url': null,
        'verified_identity': false,
      });
      debugPrint('Client created successfully for ${user.id}');
    } catch (e) {
      debugPrint('Failed to create client: $e');
    }
  }

  Future<void> _resendEmail() async {
    if (_cooldown > 0 || _sending) return;
    final email = _email;
    if (email == null) {
      AppToast.showError(context,
          title: 'Error', description: 'No email found. Register again.');
      return;
    }
    setState(() => _sending = true);

    // 1. Ask the backend gate first — it owns the progressive cooldown.
    Map<String, dynamic>? gate;
    try {
      final res = await ref
          .read(apiClientProvider)
          .post('/auth/resend-gate', body: {'email': email});
      if (res is Map) gate = Map<String, dynamic>.from(res);
    } catch (_) {}

    if (gate != null && gate['allow'] == false) {
      if (!mounted) return;
      final wait = gate['wait_seconds'];
      setState(() {
        _sending = false;
        if (wait is num) _cooldown = wait.toInt();
      });
      if (_cooldown > 0) _startCooldownTimer();
      AppToast.showError(context,
          title: 'Espera un momento',
          description: (gate['message'] ?? 'Intenta de nuevo más tarde').toString());
      return;
    }

    // 2. Gate cleared — ask Supabase to actually send the email.
    final err =
        await ref.read(loginControllerProvider.notifier).resendSignupOtp(email);
    if (!mounted) return;
    setState(() {
      _sending = false;
      if (err == null) {
        final nextWait = gate?['next_wait_seconds'];
        _cooldown = nextWait is num ? nextWait.toInt() : 30;
        _startCooldownTimer();
        AppToast.show(context,
            title: 'Código reenviado',
            description: (gate?['message']
                    ?? 'Revisa tu bandeja: $email').toString());
      } else {
        AppToast.showError(context,
            title: 'No se pudo reenviar', description: err);
      }
    });
  }

  void _logout() async {
    await Supabase.instance.client.auth.signOut();
    if (mounted) context.go('/login');
  }

  // Handle paste / full code entry in first field.
  void _onCodeInput(int index, String value) {
    // Handle paste of full code
    if (value.length > 1) {
      final digits = value.replaceAll(RegExp(r'\D'), '');
      for (int i = 0; i < _codeCtrls.length; i++) {
        _codeCtrls[i].text = i < digits.length ? digits[i] : '';
      }
      // Focus the next empty, or last field
      final nextEmpty = _codeCtrls.indexWhere((c) => c.text.isEmpty);
      if (nextEmpty == -1) {
        _codeNodes.last.unfocus();
        _verifyCode();
      } else {
        _codeNodes[nextEmpty].requestFocus();
      }
      return;
    }
    // Single digit
    if (value.isNotEmpty && index < _codeCtrls.length - 1) {
      _codeNodes[index + 1].requestFocus();
    } else if (value.isEmpty && index > 0) {
      _codeNodes[index - 1].requestFocus();
    }
    // Auto-submit when all 6 filled
    if (_code.length == 6 && _code.runes.every((r) => r >= 48 && r <= 57)) {
      _codeNodes.last.unfocus();
      _verifyCode();
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    _email ??= Supabase.instance.client.auth.currentUser?.email ??
        Supabase.instance.client.auth.currentSession?.user.email;
    final email = _email ?? '';
    final primaryColor = Theme.of(context).colorScheme.primary;
    final canSubmit = _code.length == 6 && !_verifying;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedBuilder(
            animation: _orbController,
            builder: (context, child) {
              return CustomPaint(
                painter: _VerifyBgPainter(
                  progress: _orbController.value,
                  isDark: isDark,
                ),
                child: child,
              );
            },
            child: const SizedBox.expand(),
          ),
          SafeArea(
            child: Column(
              children: [
                // Top bar with sign out
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.px16,
                    vertical: AppSpacing.px8,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        onPressed: _logout,
                        icon: const Icon(Icons.arrow_back_rounded, size: 22),
                        style: IconButton.styleFrom(
                          foregroundColor: isDark
                              ? CkColors.neutral400
                              : CkColors.neutral600,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _logout,
                        icon: const Icon(Icons.logout_rounded, size: 18),
                        label: Text(
                          'Sign out',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: AppTypography.textSm,
                            fontWeight: AppTypography.medium,
                          ),
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: isDark
                              ? CkColors.neutral400
                              : CkColors.neutral600,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.px24),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FadeInDown(
                              duration: AppDurations.slower,
                              child: _AnimatedMailIcon(
                                controller: _orbController, isDark: isDark),
                            ),
                            const SizedBox(height: AppSpacing.px32),
                            FadeInUp(
                              duration: AppDurations.slower,
                              delay: const Duration(milliseconds: 100),
                              child: Text(
                                'Ingresa el código',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: AppTypography.text3xl,
                                  fontWeight: AppTypography.bold,
                                  color: isDark
                                      ? AppColors.primaryDark
                                      : AppColors.primaryLight,
                                  letterSpacing: AppTypography.trackingTight,
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.px12),
                            FadeInUp(
                              duration: AppDurations.slower,
                              delay: const Duration(milliseconds: 200),
                              child: Text(
                                'Enviamos un código de 6 dígitos a',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: AppTypography.textLg,
                                  color: AppColors.muted(context),
                                  height: AppTypography.leadingRelaxed,
                                ),
                              ),
                            ),
                            if (email.isNotEmpty) ...[
                              const SizedBox(height: AppSpacing.px6),
                              FadeInUp(
                                duration: AppDurations.slower,
                                delay: const Duration(milliseconds: 250),
                                child: Text(
                                  email,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: AppTypography.textLg,
                                    fontWeight: AppTypography.semibold,
                                    color: isDark
                                        ? AppColors.primaryDark
                                        : AppColors.primaryLight,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: AppSpacing.px32),

                            // ── Code input (6 boxes) ────────────────────────
                            FadeInUp(
                              duration: AppDurations.slower,
                              delay: const Duration(milliseconds: 300),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: List.generate(6, (i) {
                                  return _CodeBox(
                                    controller: _codeCtrls[i],
                                    focusNode: _codeNodes[i],
                                    autofocus: i == 0,
                                    isDark: isDark,
                                    onChanged: (v) => _onCodeInput(i, v),
                                  );
                                }),
                              ),
                            ),

                            const SizedBox(height: AppSpacing.px24),

                            // ── Verify button ───────────────────────────────
                            FadeInUp(
                              duration: AppDurations.slower,
                              delay: const Duration(milliseconds: 350),
                              child: SizedBox(
                                width: double.infinity,
                                height: 48,
                                child: FilledButton(
                                  onPressed: canSubmit ? _verifyCode : null,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: primaryColor,
                                    foregroundColor:
                                        isDark ? CkColors.neutral1000 : CkColors.neutral0,
                                    disabledBackgroundColor:
                                        primaryColor.withValues(alpha: 0.35),
                                    shape: RoundedRectangleBorder(
                                      borderRadius:
                                          AppRadius.all(AppRadius.md),
                                    ),
                                  ),
                                  child: _verifying
                                      ? SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: isDark
                                                ? CkColors.neutral1000
                                                : CkColors.neutral0,
                                          ),
                                        )
                                      : Text(
                                          'Verificar código',
                                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                            fontSize: AppTypography.textMd,
                                            fontWeight:
                                                AppTypography.semibold,
                                          ),
                                        ),
                                ),
                              ),
                            ),

                            const SizedBox(height: AppSpacing.px16),

                            // ── Resend ──────────────────────────────────────
                            FadeInUp(
                              duration: AppDurations.slower,
                              delay: const Duration(milliseconds: 400),
                              child: TextButton(
                                onPressed: (_cooldown > 0 || _sending)
                                    ? null
                                    : _resendEmail,
                                child: Text(
                                  _cooldown > 0
                                      ? 'Reenviar en ${_fmtCooldown(_cooldown)}'
                                      : 'Reenviar código',
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: AppTypography.textSm,
                                    fontWeight: AppTypography.semibold,
                                    color: _cooldown > 0
                                        ? AppColors.muted(context)
                                        : primaryColor,
                                  ),
                                ),
                              ),
                            ),

                            const SizedBox(height: AppSpacing.px8),
                            FadeInUp(
                              duration: AppDurations.slower,
                              delay: const Duration(milliseconds: 500),
                              child: Text(
                                '¿Correo equivocado? Cierra sesión y regístrate de nuevo.',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: AppTypography.textSm,
                                  color: AppColors.muted(context),
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.px48),
                          ],
                        ),
                      ),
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

// ─────────────────────────────────────────────────────────────────────────────
// Single OTP digit box
// ─────────────────────────────────────────────────────────────────────────────

class _CodeBox extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool autofocus;
  final bool isDark;
  final ValueChanged<String> onChanged;

  const _CodeBox({
    required this.controller,
    required this.focusNode,
    required this.autofocus,
    required this.isDark,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final filled = controller.text.isNotEmpty;
    final primary = Theme.of(context).colorScheme.primary;
    return SizedBox(
      width: 46,
      height: 56,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        autofocus: autofocus,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        maxLength: 6, // allow paste of full code in first box
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
        ),
        decoration: InputDecoration(
          counterText: '',
          filled: true,
          fillColor: filled
              ? primary.withValues(alpha: 0.08)
              : (isDark
                  ? CkColors.neutral0.withValues(alpha: 0.04)
                  : CkColors.neutral1000.withValues(alpha: 0.03)),
          contentPadding: EdgeInsets.zero,
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(
              color: filled
                  ? primary.withValues(alpha: 0.5)
                  : (isDark
                      ? CkColors.neutral0.withValues(alpha: 0.1)
                      : CkColors.neutral1000.withValues(alpha: 0.08)),
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: primary, width: 1.5),
          ),
        ),
        onChanged: onChanged,
      ),
    );
  }
}

// Animated floating mail icon with pulse ring
class _AnimatedMailIcon extends StatelessWidget {
  final AnimationController controller;
  final bool isDark;

  const _AnimatedMailIcon({required this.controller, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        final t = controller.value;
        final floatY = math.sin(t * math.pi * 2) * 6;
        final pulseScale = 1.0 + math.sin(t * math.pi * 2) * 0.05;

        return Transform.translate(
          offset: Offset(0, floatY),
          child: SizedBox(
            width: 120,
            height: 120,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Transform.scale(
                  scale: pulseScale,
                  child: Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: CkColors.info500.withValues(alpha: 0.15),
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: isDark
                          ? [
                              CkColors.info500.withValues(alpha: 0.15),
                              CkColors.info600.withValues(alpha: 0.08),
                            ]
                          : [
                              CkColors.info50,
                              CkColors.info100,
                            ],
                    ),
                  ),
                  child: Icon(
                    HugeIcons.strokeRoundedSecurityLock,
                    size: 36,
                    color: CkColors.info500,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _VerifyBgPainter extends CustomPainter {
  final double progress;
  final bool isDark;

  const _VerifyBgPainter({required this.progress, required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..color = isDark ? CkBnk.bnk1 : CkColors.neutral50,
    );
    final phase = progress * math.pi * 2;
    final orb1X = size.width * 0.75 + math.cos(phase * 0.4) * size.width * 0.08;
    final orb1Y = size.height * 0.15 + math.sin(phase * 0.3) * size.height * 0.05;
    final orb1Shader = RadialGradient(
      center: Alignment.center,
      radius: 1.0,
      colors: [
        CkColors.info500.withValues(alpha: isDark ? 0.06 : 0.04),
        CkColors.info500.withValues(alpha: 0.0),
      ],
    ).createShader(
      Rect.fromCircle(center: Offset(orb1X, orb1Y), radius: size.width * 0.4),
    );
    canvas.drawCircle(Offset(orb1X, orb1Y), size.width * 0.4,
        Paint()..shader = orb1Shader);
    final orb2X = size.width * 0.2 + math.sin(phase * 0.35) * size.width * 0.06;
    final orb2Y = size.height * 0.8 + math.cos(phase * 0.25) * size.height * 0.04;
    final orb2Shader = RadialGradient(
      center: Alignment.center,
      radius: 1.0,
      colors: [
        CkColors.secondary600.withValues(alpha: isDark ? 0.05 : 0.03),
        CkColors.secondary600.withValues(alpha: 0.0),
      ],
    ).createShader(
      Rect.fromCircle(center: Offset(orb2X, orb2Y), radius: size.width * 0.35),
    );
    canvas.drawCircle(Offset(orb2X, orb2Y), size.width * 0.35,
        Paint()..shader = orb2Shader);
  }

  @override
  bool shouldRepaint(covariant _VerifyBgPainter old) =>
      old.progress != progress || old.isDark != isDark;
}
