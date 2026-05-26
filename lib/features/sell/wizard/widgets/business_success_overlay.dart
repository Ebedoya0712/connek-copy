import 'package:animate_do/animate_do.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';


import '../../../../core/theme/app_tokens.dart';
import '../../../../core/ui/componentes/widgets/neon_comet_effect.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessSuccessOverlay extends StatelessWidget {
  final String businessName;

  const BusinessSuccessOverlay({super.key, required this.businessName});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20),
      child: Center(
        child: NeonCometEffect(
          strokeWidth: 4,
          radius: 24,
          duration: const Duration(seconds: 2),
          child: Container(
            padding: const EdgeInsets.all(32),
            constraints: const BoxConstraints(maxWidth: 400),
            decoration: BoxDecoration(
              color: isDark
                  ? CkBnk.bnk1.withValues(alpha: 0.95)
                  : CkColors.neutral0.withValues(alpha: 0.98),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: CkColors.secondary600.withValues(alpha: 0.3),
                  blurRadius: 30,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Animated Icon — elastic bounce in + continuous pulse
                ElasticIn(
                  duration: const Duration(milliseconds: 900),
                  child: Pulse(
                    infinite: true,
                    duration: const Duration(milliseconds: 1800),
                    child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: CkColors.secondary600.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: CkColors.secondary600.withValues(alpha: 0.2),
                            blurRadius: 20,
                          ),
                        ],
                      ),
                      child: const Icon(
                        HugeIcons.strokeRoundedRocket01,
                        color: CkColors.secondary600,
                        size: 64,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Success Message
                FadeInUp(
                  duration: const Duration(milliseconds: 420),
                  delay: const Duration(milliseconds: 250),
                  from: 24,
                  child: Text(
                    '¡Negocio Lanzado!',
                    style: TextStyle(fontFamily: 'GoogleSansFlex',
                      color: isDark ? CkColors.neutral0 : CkColors.neutral900,
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 12),

                FadeInUp(
                  duration: const Duration(milliseconds: 420),
                  delay: const Duration(milliseconds: 380),
                  from: 18,
                  child: RichText(
                    textAlign: TextAlign.center,
                    text: TextSpan(
                      style: TextStyle(fontFamily: 'GoogleSansFlex',
                        color: isDark
                            ? CkColors.neutral400
                            : CkColors.neutral600,
                        fontSize: 16,
                        height: 1.5,
                      ),
                      children: [
                        const TextSpan(text: 'Tu negocio '),
                        TextSpan(
                          text: businessName,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: CkColors.secondary600,
                          ),
                        ),
                        const TextSpan(
                          text:
                              ' ya está en órbita y listo para recibir clientes.',
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 32),

                // Loader/Progress indicator (Subtle)
                FadeIn(
                  duration: const Duration(milliseconds: 400),
                  delay: const Duration(milliseconds: 550),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            CkColors.secondary600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Cargando tu dashboard...',
                        style: TextStyle(fontFamily: 'GoogleSansFlex',
                          color: isDark
                              ? CkColors.neutral500
                              : CkColors.neutral400,
                          fontSize: 13,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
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

// Helper to show the overlay
Future<void> showBusinessSuccessDialog(
  BuildContext context, {
  required String businessName,
  required VoidCallback onComplete,
}) async {
  showDialog(
    context: context,
    barrierDismissible: false,
    barrierColor:
        (Theme.of(context).brightness == Brightness.dark
                ? CkColors.neutral1000
                : CkColors.neutral900)
            .withValues(alpha: 0.85),
    builder: (context) => BusinessSuccessOverlay(businessName: businessName),
  );

  // Give the user time to appreciate the success
  await Future.delayed(const Duration(milliseconds: 1500));

  if (context.mounted) {
    Navigator.of(context, rootNavigator: true).pop();
    onComplete();
  }
}
