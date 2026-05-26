import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';


import '../../../../core/ui/componentes/widgets/neon_comet_effect.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class AuthSuccessOverlay extends StatelessWidget {
  final String message;
  final bool isLogin;

  const AuthSuccessOverlay({
    super.key,
    required this.message,
    this.isLogin = true,
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20),
      child: Center(
        child: NeonCometEffect(
          strokeWidth: 4,
          radius: 20,
          duration: const Duration(seconds: 2),
          child: Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: CkColors.neutral900.withValues(alpha: 0.95), // Dark modal bg
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: CkColors.info500.withValues(alpha: 0.3),
                  blurRadius: 30,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Icon with glow
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: CkColors.success500.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: CkColors.success500.withValues(alpha: 0.2),
                        blurRadius: 20,
                      ),
                    ],
                  ),
                  child: Icon(
                    isLogin
                        ? HugeIcons.strokeRoundedCheckmarkCircle01
                        : HugeIcons.strokeRoundedCheckmarkBadge01,
                    color: Colors.greenAccent,
                    size: 60,
                  ),
                ),
                const SizedBox(height: 24),

                // Message
                Text(
                  isLogin ? 'Login Successful' : 'Logout Successful',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: CkColors.neutral0,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  message,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: CkColors.neutral400,
                    fontSize: 16,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Helper to show the overlay
Future<void> showAuthSuccessDialog(
  BuildContext context, {
  required String message,
  required bool isLogin,
  VoidCallback? onSuccess,
}) async {
  showDialog(
    context: context,
    barrierDismissible: false,
    barrierColor: CkColors.neutral1000.withValues(alpha: 0.8),
    builder: (context) =>
        AuthSuccessOverlay(message: message, isLogin: isLogin),
  );

  await Future.delayed(const Duration(seconds: 2));

  if (onSuccess != null) {
    onSuccess();
    return;
  }

  // Default: Pop if no callback provided
  if (context.mounted) {
    Navigator.of(context, rootNavigator: true).pop();
  }
}
