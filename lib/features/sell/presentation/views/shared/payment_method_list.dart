import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:url_launcher/url_launcher.dart';

import '../../../../../core/ui/ui.dart';
import '../../../../../features/payments/providers/wallet_provider.dart';
import '../../../../../core/services/wallet_service.dart';
import '../../../../settings/providers/profile_provider.dart';
import '../../../../../features/auth/providers/accounts_provider.dart';
import '../../../../../core/theme/locale_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class PaymentMethodList extends ConsumerStatefulWidget {
  const PaymentMethodList({super.key});

  @override
  ConsumerState<PaymentMethodList> createState() => _PaymentMethodListState();
}

class _PaymentMethodListState extends ConsumerState<PaymentMethodList> {
  static const _kIndigo = CkColors.primary500;
  static const _kViolet = CkColors.secondary500;
  static const _kRed = CkColors.error500;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.invalidate(walletProvider));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final walletAsync = ref.watch(walletProvider);
    final t = ref.watch(translationProvider).value ?? {};

    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral100;
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final borderClr = isDark
        ? CkColors.neutral0.withValues(alpha: 0.07)
        : CkColors.neutral1000.withValues(alpha: 0.06);
    final mutedClr = isDark
        ? CkColors.neutral0.withValues(alpha: 0.42)
        : CkColors.neutral1000.withValues(alpha: 0.42);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        title: Text(
          t['wallet_payment_methods'] ?? 'Payment Methods',
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
      ),
      body: SafeArea(
        child: walletAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Error: $e')),
          data: (state) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              physics: const BouncingScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'SAVED CARDS',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                          color: mutedClr,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: () => _handleSync(context, ref, t),
                        icon: Icon(HugeIcons.strokeRoundedRefresh, size: 18, color: mutedClr),
                        tooltip: 'Sync with Stripe',
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (state.paymentMethods.isEmpty)
                    DsEmptyState.withIcon(
                      icon: HugeIcons.strokeRoundedCreditCard,
                      text: 'No saved cards',
                      hint: 'Add a payment method to start booking services.',
                    )
                  else
                    ...state.paymentMethods.map(
                      (m) => _CardItem(
                        method: m,
                        isDark: isDark,
                        cardBg: cardBg,
                        borderClr: borderClr,
                        t: t,
                        onSetDefault: () => _handleSetDefault(context, ref, m, t),
                        onDelete: () => _handleDelete(context, ref, m, t),
                      ),
                    ),
                  const SizedBox(height: 32),
                  _AddCardBtn(
                    onTap: () => _handleAdd(context, ref, t),
                    isDark: isDark,
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  // ── Actions ────────────────────────────────────────────────────────────────

  Future<void> _handleSync(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> t,
  ) async {
    try {
      final profile = ref.read(profileProvider).value;
      if (profile == null) return;
      final business = ref.read(activeBusinessProvider);
      
      await ref.read(walletServiceProvider).syncPaymentMethods(
        clientId: profile.id,
        businessId: business?.id,
      );
      ref.invalidate(walletProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Synced successfully')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Sync error: $e')),
        );
      }
    }
  }

  Future<void> _handleAdd(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> t,
  ) async {
    try {
      final profile = ref.read(profileProvider).value;
      if (profile == null) throw 'No profile found';
      final business = ref.read(activeBusinessProvider);
      final service = ref.read(walletServiceProvider);

      var stripeId = profile.stripeId;
      if (stripeId == null || stripeId.isEmpty) {
        final name = '${profile.firstName} ${profile.lastName}'.trim();
        final email = profile.email;
        stripeId = await service.createStripeCustomer(
          name: name.isNotEmpty ? name : 'User ${profile.id}',
          email: email,
        );
        await service.updateClientStripeId(
          clientId: profile.id,
          stripeCustomerId: stripeId,
        );
        await ref.read(profileProvider.notifier).refresh();
      }

      final url = await service.getPaymentSetupUrl(
        clientId: profile.id,
        stripeCustomerId: stripeId,
      );
      
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        _waitForResumeAndSync(ref, service, profile.id, business?.id);
      } else {
        throw 'Could not launch setup URL';
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  void _waitForResumeAndSync(
    WidgetRef ref,
    WalletService service,
    int clientId,
    int? businessId,
  ) {
    late final AppLifecycleListener listener;
    listener = AppLifecycleListener(
      onResume: () async {
        listener.dispose();
        try {
          await service.syncPaymentMethods(
            clientId: clientId,
            businessId: businessId,
          );
        } catch (_) {}
        ref.invalidate(walletProvider);
      },
    );
  }

  Future<void> _handleSetDefault(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> method,
    Map<String, dynamic> t,
  ) async {
    final stripeId = method['payment_method_id']?.toString();
    if (stripeId == null) return;
    try {
      final profile = ref.read(profileProvider).value;
      if (profile == null) return;
      final business = ref.read(activeBusinessProvider);
      
      await ref.read(walletServiceProvider).setDefaultPaymentMethod(
        clientId: profile.id,
        paymentMethodStripeId: stripeId,
        businessId: business?.id,
      );
      ref.invalidate(walletProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  Future<void> _handleDelete(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> method,
    Map<String, dynamic> t,
  ) async {
    final stripeId = method['payment_method_id']?.toString();
    if (stripeId == null) return;
    
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Card'),
        content: const Text('Are you sure you want to remove this card?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete', style: TextStyle(color: CkColors.error500))),
        ],
      ),
    );
    
    if (confirm != true) return;

    try {
      final profile = ref.read(profileProvider).value;
      if (profile == null) return;
      final business = ref.read(activeBusinessProvider);
      
      await ref.read(walletServiceProvider).deletePaymentMethod(
        clientId: profile.id,
        paymentMethodStripeId: stripeId,
        businessId: business?.id,
      );
      ref.invalidate(walletProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }
}

class _CardItem extends StatelessWidget {
  final Map<String, dynamic> method;
  final bool isDark;
  final Color cardBg;
  final Color borderClr;
  final Map<String, dynamic> t;
  final VoidCallback onSetDefault;
  final VoidCallback onDelete;

  const _CardItem({
    required this.method,
    required this.isDark,
    required this.cardBg,
    required this.borderClr,
    required this.t,
    required this.onSetDefault,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final brand = (method['brand'] ?? 'card').toString().toLowerCase();
    final last4 = method['last4'] ?? '••••';
    final isDefault = method['default_method'] == true;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDefault ? CkColors.primary500 : borderClr, width: isDefault ? 1.5 : 1),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: isDark ? CkColors.neutral0.withValues(alpha: 0.05) : CkColors.neutral1000.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              brand.contains('visa') ? HugeIcons.strokeRoundedCreditCard : HugeIcons.strokeRoundedCreditCard,
              color: isDark ? CkColors.white70 : CkColors.black54,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '${brand.toUpperCase()} •••• $last4',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                      ),
                    ),
                    if (isDefault) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: CkColors.success500.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'DEFAULT',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            color: CkColors.success500,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                Text(
                  'Expires ${method['exp_month']}/${method['exp_year']}',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    color: isDark ? CkColors.white38 : CkColors.black38,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            icon: const Icon(HugeIcons.strokeRoundedMoreVertical, size: 20),
            onSelected: (val) {
              if (val == 'default') onSetDefault();
              if (val == 'delete') onDelete();
            },
            itemBuilder: (context) => [
              if (!isDefault)
                const PopupMenuItem(value: 'default', child: Text('Set as default')),
              const PopupMenuItem(value: 'delete', child: Text('Remove card', style: TextStyle(color: CkColors.error500))),
            ],
          ),
        ],
      ),
    );
  }
}

class _AddCardBtn extends StatelessWidget {
  final VoidCallback onTap;
  final bool isDark;

  const _AddCardBtn({required this.onTap, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [CkColors.primary500, CkColors.primary700],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: CkColors.primary500.withValues(alpha: 0.25),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(HugeIcons.strokeRoundedCreditCardAdd, color: CkColors.neutral0, size: 20),
            const SizedBox(width: 10),
            Text(
              'Add New Card',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: CkColors.neutral0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
