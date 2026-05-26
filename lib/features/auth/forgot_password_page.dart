import 'package:flutter/material.dart';

import 'package:go_router/go_router.dart';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/locale_provider.dart';
import '../../core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class ForgotPasswordPage extends ConsumerStatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  ConsumerState<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends ConsumerState<ForgotPasswordPage> {
  final _emailController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isSubmitting = false;
  bool _emailSent = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _handleResetPassword() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_isSubmitting) return;

    final email = _emailController.text.trim();
    if (email.isEmpty) return;

    setState(() => _isSubmitting = true);
    try {
      final String redirectTo = kIsWeb
          ? Uri.base.origin
          : 'io.supabase.connek://reset-password';

      await Supabase.instance.client.auth.resetPasswordForEmail(
        email,
        redirectTo: redirectTo.contains('://') ? redirectTo : '$redirectTo/',
      );

      if (!mounted) return;
      setState(() => _emailSent = true);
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
                child: _emailSent
                    ? _buildSuccessState(t, textColor, mutedColor, isDark)
                    : _buildFormState(t, textColor, mutedColor, isDark),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSuccessState(
    Map t,
    Color textColor,
    Color mutedColor,
    bool isDark,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: AppSpacing.px32),

        // Success icon
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: CkColors.success500.withValues(alpha: 0.12),
            borderRadius: AppRadius.all(AppRadius.card),
          ),
          child: const Icon(
            Icons.mark_email_read_rounded,
            color: CkColors.success500,
            size: 28,
          ),
        ),

        const SizedBox(height: AppSpacing.px24),

        Text(
          t['auth_forgot_sent_title'] ?? 'Check your email',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: AppTypography.text3xl,
            fontWeight: AppTypography.bold,
            color: textColor,
            letterSpacing: AppTypography.trackingTight,
          ),
        ),

        const SizedBox(height: AppSpacing.px8),

        Text(
          t['auth_forgot_sent_subtitle'] ??
              'We sent a password reset link to',
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: AppTypography.textMd,
            color: mutedColor,
            height: AppTypography.leadingRelaxed,
          ),
        ),

        const SizedBox(height: AppSpacing.px4),

        Text(
          _emailController.text.trim(),
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: AppTypography.textMd,
            fontWeight: AppTypography.semibold,
            color: textColor,
          ),
        ),

        const SizedBox(height: AppSpacing.px24),

        // Info card
        Container(
          padding: const EdgeInsets.all(AppSpacing.px16),
          decoration: BoxDecoration(
            color: (isDark ? CkColors.info500 : CkColors.info50)
                .withValues(alpha: isDark ? 0.1 : 1.0),
            borderRadius: AppRadius.all(AppRadius.md),
            border: Border.all(
              color: CkColors.info500
                  .withValues(alpha: isDark ? 0.2 : 0.15),
            ),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.info_outline_rounded,
                size: 20,
                color: CkColors.info500,
              ),
              const SizedBox(width: AppSpacing.px12),
              Expanded(
                child: Text(
                  t['auth_forgot_sent_info'] ??
                      'Click the link in your email to reset your password. The link will expire in 1 hour.',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: AppTypography.textSm,
                    color: isDark ? CkColors.info400 : CkColors.info600,
                    height: AppTypography.leadingNormal,
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: AppSpacing.px32),

        // Resend button
        TextButton(
          onPressed: () => setState(() => _emailSent = false),
          child: Text(
            t['auth_forgot_resend'] ?? 'Didn\'t receive it? Try again',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: AppTypography.textSm,
              fontWeight: AppTypography.medium,
              color: mutedColor,
            ),
          ),
        ),

        const SizedBox(height: AppSpacing.px8),

        TextButton(
          onPressed: () => context.go('/login'),
          child: Text(
            t['auth_back_to_login'] ?? 'Back to login',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: AppTypography.textSm,
              fontWeight: AppTypography.semibold,
              color: CkColors.primary500,
            ),
          ),
        ),

        const SizedBox(height: AppSpacing.px48),
      ],
    );
  }

  Widget _buildFormState(
    Map t,
    Color textColor,
    Color mutedColor,
    bool isDark,
  ) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: AppSpacing.px32),

          // Back button
          GestureDetector(
            onTap: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/login');
              }
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.arrow_back_rounded,
                  size: 18,
                  color: mutedColor,
                ),
                const SizedBox(width: AppSpacing.px6),
                Text(
                  t['auth_back_to_login'] ?? 'Back to login',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: AppTypography.textSm,
                    fontWeight: AppTypography.medium,
                    color: mutedColor,
                  ),
                ),
              ],
            ),
          ),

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
              Icons.mail_outline_rounded,
              color: CkColors.neutral0,
              size: 28,
            ),
          ),

          const SizedBox(height: AppSpacing.px24),

          // Title
          Text(
            t['auth_forgot_title'] ?? 'Forgot Password',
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
            t['auth_forgot_subtitle'] ??
                'Enter your email address and we\'ll send you a link to reset your password.',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: AppTypography.textMd,
              color: mutedColor,
              height: AppTypography.leadingRelaxed,
            ),
          ),

          const SizedBox(height: AppSpacing.px32),

          // Email Field
          Text(
            t['email_label'] ?? 'Email',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: AppTypography.textSm,
              fontWeight: AppTypography.medium,
              color: textColor,
            ),
          ),
          const SizedBox(height: AppSpacing.px8),
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _handleResetPassword(),
            style: TextStyle(fontFamily: 'GoogleSansFlex', color: textColor),
            decoration: _inputDecoration(
              context,
              hint: t['email_hint'] ?? 'Enter your email',
              isDark: isDark,
            ),
            validator: (value) =>
                (value == null || value.isEmpty || !value.contains('@'))
                    ? (t['auth_error_valid_email'] ?? 'Valid email required')
                    : null,
          ),

          const SizedBox(height: AppSpacing.px32),

          // Send Button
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
                onPressed: _isSubmitting ? null : _handleResetPassword,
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
                        t['auth_button_send_email'] ?? 'Send reset link',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: AppTypography.textMd,
                          fontWeight: AppTypography.semibold,
                        ),
                      ),
              ),
            ),
          ),

          const SizedBox(height: AppSpacing.px48),
        ],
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
