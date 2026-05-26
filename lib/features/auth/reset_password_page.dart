import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:go_router/go_router.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/locale_provider.dart';
import '../../core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class ResetPasswordPage extends ConsumerStatefulWidget {
  const ResetPasswordPage({super.key});

  @override
  ConsumerState<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends ConsumerState<ResetPasswordPage> {
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  bool _passwordVisible = false;
  bool _confirmPasswordVisible = false;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleUpdatePassword() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_isSubmitting) return;

    final password = _passwordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (password != confirmPassword) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Las contraseñas no coinciden.")),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final supabase = Supabase.instance.client;
      if (supabase.auth.currentUser == null) {
        throw const AuthException(
          'Abre el enlace de restablecimiento desde tu correo e intenta de nuevo.',
        );
      }

      await supabase.auth.updateUser(UserAttributes(password: password));

      // After password update, sign out to force re-login with new creds.
      await supabase.auth.signOut();

      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Contraseña actualizada.')));
      context.go('/login');
    } on AuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = AppColors.primary(context);
    final mutedColor = AppColors.muted(context);
    final surfaceColor = AppColors.surface(context);

    return GestureDetector(
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: Scaffold(
        backgroundColor: AppColors.scaffold(context),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.px24,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: AppSpacing.px32),

                      // Icon
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [CkColors.primary500, CkColors.primary700],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: AppRadius.all(AppRadius.card),
                          boxShadow: [
                            BoxShadow(
                              color: CkColors.primary500.withValues(alpha: 0.3),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.lock_reset_rounded,
                          color: CkColors.neutral0,
                          size: 28,
                        ),
                      ),

                      const SizedBox(height: AppSpacing.px24),

                      // Title
                      Text(
                        t['auth_reset_title'] ?? 'Set new password',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: AppTypography.text3xl,
                          fontWeight: AppTypography.bold,
                          color: textColor,
                          letterSpacing: AppTypography.trackingTight,
                        ),
                      ),

                      const SizedBox(height: AppSpacing.px8),

                      // Subtitle
                      Text(
                        t['auth_reset_subtitle'] ??
                            'Enter your new password below to regain access to your account.',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: AppTypography.textMd,
                          color: mutedColor,
                          height: AppTypography.leadingRelaxed,
                        ),
                      ),

                      const SizedBox(height: AppSpacing.px32),

                      // Password Field
                      Text(
                        t['auth_label_new_password'] ?? 'New Password',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: AppTypography.textSm,
                          fontWeight: AppTypography.medium,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.px8),
                      TextFormField(
                        controller: _passwordController,
                        obscureText: !_passwordVisible,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', color: textColor),
                        decoration: _inputDecoration(
                          context,
                          hint:
                              t['auth_hint_new_password'] ??
                              'Enter new password',
                          isDark: isDark,
                          suffixIcon: IconButton(
                            icon: Icon(
                              _passwordVisible
                                  ? HugeIcons.strokeRoundedEye
                                  : HugeIcons.strokeRoundedViewOff,
                              color: CkColors.neutral500,
                            ),
                            onPressed: () => setState(
                              () => _passwordVisible = !_passwordVisible,
                            ),
                          ),
                        ),
                        validator: (value) => (value == null || value.isEmpty)
                            ? (t['auth_error_required'] ?? 'Required')
                            : null,
                      ),

                      const SizedBox(height: AppSpacing.px16),

                      // Confirm Password Field
                      Text(
                        t['auth_label_confirm_new_password'] ??
                            'Confirm Password',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: AppTypography.textSm,
                          fontWeight: AppTypography.medium,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.px8),
                      TextFormField(
                        controller: _confirmPasswordController,
                        obscureText: !_confirmPasswordVisible,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _handleUpdatePassword(),
                        style: TextStyle(fontFamily: 'GoogleSansFlex', color: textColor),
                        decoration: _inputDecoration(
                          context,
                          hint:
                              t['auth_hint_confirm_new_password'] ??
                              'Confirm new password',
                          isDark: isDark,
                          suffixIcon: IconButton(
                            icon: Icon(
                              _confirmPasswordVisible
                                  ? HugeIcons.strokeRoundedEye
                                  : HugeIcons.strokeRoundedViewOff,
                              color: CkColors.neutral500,
                            ),
                            onPressed: () => setState(
                              () => _confirmPasswordVisible =
                                  !_confirmPasswordVisible,
                            ),
                          ),
                        ),
                        validator: (value) => (value == null || value.isEmpty)
                            ? (t['auth_error_required'] ?? 'Required')
                            : null,
                      ),

                      const SizedBox(height: AppSpacing.px32),

                      // Reset Button
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [CkColors.primary500, CkColors.primary700],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: AppRadius.all(AppRadius.md),
                            boxShadow: [
                              BoxShadow(
                                color: CkColors.primary500.withValues(alpha: 0.3),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ElevatedButton(
                            onPressed: _isSubmitting
                                ? null
                                : _handleUpdatePassword,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              foregroundColor: CkColors.neutral0,
                              shape: RoundedRectangleBorder(
                                borderRadius: AppRadius.all(AppRadius.md),
                              ),
                            ),
                            child: _isSubmitting
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: CkColors.neutral0,
                                    ),
                                  )
                                : Text(
                                    t['auth_button_reset_password'] ??
                                        'Reset password',
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: AppTypography.textMd,
                                      fontWeight: AppTypography.semibold,
                                    ),
                                  ),
                          ),
                        ),
                      ),

                      const SizedBox(height: AppSpacing.px16),

                      // Back to login
                      Center(
                        child: TextButton(
                          onPressed: () => context.go('/login'),
                          child: Text(
                            t['auth_back_to_login'] ?? 'Back to login',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: AppTypography.textSm,
                              fontWeight: AppTypography.medium,
                              color: mutedColor,
                            ),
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
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(
    BuildContext context, {
    required String hint,
    required bool isDark,
    Widget? suffixIcon,
  }) {
    final fillColor = isDark ? CkBnk.bnk2 : CkColors.neutral100;
    final hintColor = isDark ? CkColors.neutral600 : CkColors.neutral400;
    final borderColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.07)
        : CkColors.neutral1000.withValues(alpha: 0.06);

    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', color: hintColor, fontSize: AppTypography.textMd),
      filled: true,
      fillColor: fillColor,
      border: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: BorderSide(color: borderColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: BorderSide(color: borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: BorderSide(
          color: CkColors.primary500.withValues(alpha: 0.5),
          width: 1.5,
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.px16,
        vertical: AppSpacing.px14,
      ),
      suffixIcon: suffixIcon,
    );
  }
}
