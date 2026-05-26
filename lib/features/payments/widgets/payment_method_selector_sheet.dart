import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:connek_frontend/features/buy/providers/wallet_provider.dart';
import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class PaymentMethodSelectorSheet extends ConsumerStatefulWidget {
  final double amount;
  final String description;

  const PaymentMethodSelectorSheet({
    super.key,
    required this.amount,
    required this.description,
  });

  @override
  ConsumerState<PaymentMethodSelectorSheet> createState() =>
      _PaymentMethodSelectorSheetState();
}

class _PaymentMethodSelectorSheetState
    extends ConsumerState<PaymentMethodSelectorSheet> {
  int? _selectedMethodId;
  bool _isProcessing = false;

  @override
  Widget build(BuildContext context) {
    final walletAsync = ref.watch(walletProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final t = ref.watch(translationProvider).valueOrNull ?? {};

    final bgColor = isDark ? CkBnk.bnk1 : CkColors.neutral100;
    final cardBg = isDark ? CkBnk.bnk2 : CkColors.neutral0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                t['payment_select_method'] ?? 'Selecciona el método de pago',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? CkColors.neutral0 : CkColors.black87,
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(HugeIcons.strokeRoundedCancel01),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${t['payment_total_to_pay'] ?? 'Total a pagar'}: \$${widget.amount.toStringAsFixed(2)}',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14,
              color: isDark ? CkColors.white54 : CkColors.black54,
            ),
          ),
          const SizedBox(height: 24),
          walletAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Error: $e')),
            data: (state) {
              final methods = state.paymentMethods;
              if (methods.isEmpty) {
                return Center(
                  child: Column(
                    children: [
                      const Icon(
                        HugeIcons.strokeRoundedCreditCard,
                        size: 48,
                        color: CkColors.neutral500,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        t['payment_no_methods'] ??
                            'No tienes tarjetas guardadas',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () => Navigator.pop(context, 'checkout'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: CkColors.primary500,
                            foregroundColor: CkColors.neutral0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            t['payment_use_checkout'] ??
                                'Pagar con nueva tarjeta',
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }

              return Column(
                children: [
                  ...methods.map((m) {
                    final id = (m['id'] as num).toInt();
                    final brand = (m['brand'] ?? 'TARJETA')
                        .toString()
                        .toUpperCase();
                    final last4 = (m['last4'] ?? '••••').toString();
                    final isSelected =
                        _selectedMethodId == id ||
                        (_selectedMethodId == null &&
                            m['default_method'] == true);

                    if (isSelected && _selectedMethodId == null) {
                      Future.microtask(
                        () => setState(() => _selectedMethodId = id),
                      );
                    }

                    return GestureDetector(
                      onTap: () => setState(() => _selectedMethodId = id),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isSelected
                                ? CkColors.primary500
                                : isDark
                                ? CkColors.neutral0.withOpacity(0.07)
                                : CkColors.neutral1000.withOpacity(0.05),
                            width: isSelected ? 2 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _getCardIcon(brand),
                              color: isSelected
                                  ? CkColors.primary500
                                  : CkColors.neutral500,
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    brand,
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: isDark
                                          ? CkColors.neutral0
                                          : CkColors.black87,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '•••• $last4',
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: 12,
                                      color: isDark
                                          ? CkColors.white54
                                          : CkColors.black54,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (isSelected)
                              const Icon(
                                HugeIcons.strokeRoundedCheckmarkCircle01,
                                color: CkColors.primary500,
                              ),
                          ],
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _isProcessing || _selectedMethodId == null
                          ? null
                          : () => Navigator.pop(context, _selectedMethodId),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: CkColors.primary500,
                        foregroundColor: CkColors.neutral0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 0,
                      ),
                      child: _isProcessing
                          ? const CircularProgressIndicator(color: CkColors.neutral0)
                          : Text(
                              t['payment_confirm_action'] ?? 'Confirmar Pago',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => Navigator.pop(context, 'checkout'),
                    child: Text(
                      t['payment_use_other'] ?? 'Usar otro método de pago',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  IconData _getCardIcon(String brand) {
    switch (brand.toLowerCase()) {
      case 'visa':
        return HugeIcons.strokeRoundedCreditCard;
      case 'mastercard':
        return HugeIcons.strokeRoundedCreditCard;
      default:
        return HugeIcons.strokeRoundedCreditCard;
    }
  }
}
