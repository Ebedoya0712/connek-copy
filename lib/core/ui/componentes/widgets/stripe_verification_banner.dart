import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:go_router/go_router.dart';
import 'package:connek_frontend/features/payments/providers/stripe_verification_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Global banner that shows when the user's business is not Stripe-verified.
/// Place this in the layout Stack so it appears on all screens.
class StripeVerificationBanner extends ConsumerWidget {
  const StripeVerificationBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final verification = ref.watch(stripeVerificationProvider).valueOrNull;
    if (verification == null) return const SizedBox.shrink();
    if (verification['needs_verification'] != true) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasStripeId = verification['stripe_id'] != null;
    final topPad = MediaQuery.of(context).padding.top;

    return Positioned(
      top: topPad + 110,
      left: 12,
      right: 12,
      child: Material(
        color: Colors.transparent,
        child: GestureDetector(
          onTap: () => context.push('/business'),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: hasStripeId
                  ? CkColors.warning500.withOpacity(isDark ? 0.15 : 0.1)
                  : CkColors.error500.withOpacity(isDark ? 0.15 : 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: hasStripeId
                    ? CkColors.warning500.withOpacity(0.3)
                    : CkColors.error500.withOpacity(0.3),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  hasStripeId ? HugeIcons.strokeRoundedAlert02 : HugeIcons.strokeRoundedAlert01,
                  size: 18,
                  color: hasStripeId ? CkColors.warning500 : CkColors.error500,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hasStripeId ? 'Verificación pendiente' : 'Negocio no verificado',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: hasStripeId ? CkColors.warning500 : CkColors.error500,
                        ),
                      ),
                      Text(
                        hasStripeId
                            ? 'Completa la verificación para recibir pagos'
                            : 'Configura Stripe para aceptar pagos',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 10,
                          color: isDark ? CkColors.white54 : CkColors.black45,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(HugeIcons.strokeRoundedArrowRight01, size: 14, color: isDark ? CkColors.white30 : CkColors.black26),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
