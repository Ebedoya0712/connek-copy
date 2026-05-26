/// # ClientDashboardWallet
///
/// Wallet page del cliente. La page principal vive aqui; los widgets
/// internos (`_BalanceCard`, `_CnkCard`, `_PaymentMethodCard`,
/// `_EmptyCard`, `_DepositSheet`, `_AnimatedFlowArrow`, `_CardButton`)
/// estan en archivos separados bajo `widgets/` usando `part of`.
/// Comparten scope con esta page — siguen siendo private (`_X`) pero
/// cada uno en su propio archivo.
library;

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:go_router/go_router.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/features/buy/providers/wallet_provider.dart';
import 'package:connek_frontend/features/settings/providers/profile_provider.dart';
import 'package:connek_frontend/core/services/wallet_service.dart';
import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';
import 'package:connek_frontend/core/ui/animations/animations.dart';

part 'widgets/balance_card.dart';
part 'widgets/credit_card_visual.dart';
part 'widgets/payment_method_card.dart';
part 'widgets/empty_card.dart';
part 'widgets/deposit_sheet.dart';

// Borrados del wallet por obsoletos:
//   - widgets/cnk_card.dart            → ahora `_ConnekWalletRow` dentro
//     de payment_method_card.dart.
//   - widgets/animated_flow_arrow.dart → el nuevo hero no tiene flecha.
//   - widgets/card_button.dart         → reemplazado por `_WalletAction`
//     (botones redondos) y `_AddPaymentMethodRow` (CTA outline).

class ClientDashboardWallet extends ConsumerStatefulWidget {
  const ClientDashboardWallet({super.key});

  @override
  ConsumerState<ClientDashboardWallet> createState() =>
      _ClientDashboardWalletState();
}

class _ClientDashboardWalletState extends ConsumerState<ClientDashboardWallet> {
  static const _kIndigo = CkColors.primary500;
  static const _kRed = CkColors.error500;

  @override
  void initState() {
    super.initState();
    // Refresh wallet data every time this page is opened
    Future.microtask(() => ref.invalidate(walletProvider));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final walletAsync = ref.watch(walletProvider);
    final t = ref.watch(translationProvider).value ?? {};

    // Nombre del usuario para mostrar en la banda inferior de la tarjeta
    // (estilo cardholder name). Si no hay nombre, "CONNEK USER" generico.
    final profile = ref.watch(profileProvider).value;
    final cardholderName = _resolveCardholderName(profile);

    final bg = Theme.of(context).scaffoldBackgroundColor;
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final borderClr = isDark
        ? CkColors.neutral0.withValues(alpha: 0.07)
        : CkColors.neutral1000.withValues(alpha: 0.06);
    final mutedClr = isDark
        ? CkColors.neutral0.withValues(alpha: 0.42)
        : CkColors.neutral1000.withValues(alpha: 0.42);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: CkPageEntry(
        child: Column(
          children: [
            // ── Header: back + title (same style as Chats) ──────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 14, 4),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go('/profile');
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(
                        HugeIcons.strokeRoundedArrowLeft01,
                        size: 20,
                        color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  Text(
                    t['wallet_title'] ?? 'Wallet',
                    style: TextStyle(fontFamily: 'GoogleSansFlex',
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    ),
                  ),
                  const Spacer(),
                  // NotificationBell removida — el header global de
                  // AppLayout ya tiene la campana en el corner superior
                  // derecho, no hace falta duplicarla aqui.
                ],
              ),
            ),
            Expanded(
              child: walletAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Error: $e')),
          data: (state) {
            return SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              // Sin padding lateral en el outer scroll — el hero llega de
              // borde a borde y las secciones interiores aplican su propio
              // padding horizontal.
              padding: const EdgeInsets.only(bottom: 100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Wallet hero (gradient full-width) ────────────────────
                  _BalanceCard(
                    balance: state.balance,
                    paymentMethods: state.paymentMethods,
                    cardholderName: cardholderName,
                    isDark: isDark,
                    t: t,
                    onDeposit: () {
                      if (state.paymentMethods.isEmpty) {
                        _handleAddPaymentMethod(context, ref, t);
                      } else {
                        _showDepositDialog(context, ref, t);
                      }
                    },
                    onWithdraw: () {
                      if (state.paymentMethods.isEmpty) {
                        _handleAddPaymentMethod(context, ref, t);
                      } else {
                        _showWithdrawDialog(context, ref, state.balance, t);
                      }
                    },
                  ),

                  const SizedBox(height: 22),

                  // ── Tarjeta visual prominente (metodo default) ────────────
                  // Solo se muestra cuando hay tarjeta vinculada — sirve
                  // como "hero secundario" para que el usuario VEA su
                  // tarjeta en estilo bancario, no solo como fila de lista.
                  if (state.paymentMethods.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: _CreditCardVisual(
                        method: state.paymentMethods.firstWhere(
                          (m) => m['default_method'] == true,
                          orElse: () => state.paymentMethods.first,
                        ),
                        isDark: isDark,
                        t: t,
                        onTap: () {
                          final m = state.paymentMethods.firstWhere(
                            (m) => m['default_method'] == true,
                            orElse: () => state.paymentMethods.first,
                          );
                          showPaymentMethodSheet(
                            context: context,
                            method: m,
                            isDark: isDark,
                            t: t,
                            onSetDefault: () =>
                                _handleSetDefault(context, ref, m, t),
                            onDelete: () =>
                                _handleDelete(context, ref, m, t),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 22),
                  ],

                  // ── Payment methods section ──────────────────────────────
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        Text(
                          t['wallet_payment_methods'] ?? 'Payment Method',
                          style: TextStyle(
                            fontFamily: 'GoogleSansFlex',
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? CkColors.neutral0
                                : CkColors.neutral1000,
                          ),
                        ),
                        const Spacer(),
                        // Sync icon — sigue util para refrescar Stripe.
                        GestureDetector(
                          onTap: () =>
                              _handleSyncPaymentMethods(context, ref, t),
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? CkColors.neutral0.withValues(alpha: 0.06)
                                  : CkColors.neutral1000
                                      .withValues(alpha: 0.04),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: borderClr),
                            ),
                            child: Icon(
                              HugeIcons.strokeRoundedRefresh,
                              size: 16,
                              color: mutedClr,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // ── Lista de metodos: tarjetas + Connek Wallet + CTA ────
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      children: [
                        ...state.paymentMethods.map(
                          (m) => _PaymentMethodCard(
                            method: m,
                            isDark: isDark,
                            cardBg: cardBg,
                            borderClr: borderClr,
                            t: t,
                            onSetDefault: () =>
                                _handleSetDefault(context, ref, m, t),
                            onDelete: () => _handleDelete(context, ref, m, t),
                          ),
                        ),
                        // Connek Wallet siempre aparece al final de la lista
                        // — es un metodo de pago interno aunque no este en
                        // state.paymentMethods.
                        _ConnekWalletRow(
                          isDark: isDark,
                          cardBg: cardBg,
                          borderClr: borderClr,
                          t: t,
                        ),
                        // CTA para agregar nueva tarjeta.
                        _AddPaymentMethodRow(
                          isDark: isDark,
                          borderClr: borderClr,
                          t: t,
                          onTap: () =>
                              _handleAddPaymentMethod(context, ref, t),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 18),

                  // ── Recent activity ──────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Text(
                      t['wallet_recent_activity'] ?? 'Recent activity',
                      style: TextStyle(
                        fontFamily: 'GoogleSansFlex',
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color:
                            isDark ? CkColors.neutral0 : CkColors.neutral1000,
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: state.transactions.isEmpty
                        ? _EmptyCard(
                            icon: HugeIcons.strokeRoundedReceiptDollar,
                            label: t['wallet_no_activity'] ??
                                'No recent activity yet',
                            isDark: isDark,
                            cardBg: cardBg,
                            borderClr: borderClr,
                          )
                        : Container(
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: borderClr),
                              boxShadow: [
                                BoxShadow(
                                  color: CkColors.neutral1000
                                      .withValues(alpha: 0.04),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Column(
                              children: state.transactions
                                  .take(20)
                                  .toList()
                                  .asMap()
                                  .entries
                                  .map((entry) {
                                    final i = entry.key;
                                    final tx = entry.value;
                                    final isLast = i ==
                                        state.transactions
                                                .take(20)
                                                .length -
                                            1;
                                    final isPositive = tx.amount >= 0;
                                    final color = isPositive
                                        ? CkColors.success500
                                        : CkColors.error500;
                                    final icon = tx.type == 'deposit'
                                        ? HugeIcons.strokeRoundedArrowDown01
                                        : tx.type == 'withdrawal'
                                            ? HugeIcons.strokeRoundedArrowUp01
                                            : HugeIcons
                                                .strokeRoundedExchange01;
                                    return TransactionRow(
                                      icon: icon,
                                      iconColor: color,
                                      title: tx.title,
                                      subtitle: DateFormat('MMM d, y')
                                          .format(tx.date),
                                      amount:
                                          '${isPositive ? '+' : ''}\$${tx.amount.abs().toStringAsFixed(2)}',
                                      amountColor: color,
                                      showBottomDivider: !isLast,
                                    );
                                  })
                                  .toList(),
                            ),
                          ),
                  ),
                ],
              ),
            );
          },
        ),
            ),
          ],
        ),
        ),
      ),
    );
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  /// Devuelve el nombre del titular en mayusculas para la banda inferior
  /// de la tarjeta — al estilo "JOHN CARTER" del screenshot de referencia.
  /// Cae a 'CONNEK USER' si no hay nombre disponible.
  String _resolveCardholderName(dynamic profile) {
    if (profile == null) return 'CONNEK USER';
    final first = (profile.firstName as String?)?.trim() ?? '';
    final last = (profile.lastName as String?)?.trim() ?? '';
    final joined = '$first $last'.trim();
    if (joined.isEmpty) return 'CONNEK USER';
    return joined.toUpperCase();
  }

  void _waitForResumeAndSync(
    WidgetRef ref,
    WalletService service,
    int clientId,
  ) {
    late final AppLifecycleListener listener;
    listener = AppLifecycleListener(
      onResume: () async {
        listener.dispose();
        try {
          await service.syncPaymentMethods(clientId: clientId);
        } catch (_) {}
        ref.invalidate(walletProvider);
      },
    );
  }

  // ── Handlers ──────────────────────────────────────────────────────────────

  Future<void> _handleAddPaymentMethod(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> t,
  ) async {
    try {
      final profileState = ref.read(profileProvider);
      if (profileState.value == null) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                t['wallet_error_no_client'] ?? 'Could not identify client',
              ),
            ),
          );
        }
        return;
      }
      final clientId = profileState.value!.id;
      var stripeId = profileState.value!.stripeId;
      final service = ref.read(walletServiceProvider);

      if (stripeId == null || stripeId.isEmpty) {
        final name =
            '${profileState.value!.firstName} ${profileState.value!.lastName}'
                .trim();
        final email = profileState.value!.email;
        final cId = await service.createStripeCustomer(
          name: name.isNotEmpty ? name : 'Client $clientId',
          email: email,
        );
        await service.updateClientStripeId(
          clientId: clientId,
          stripeCustomerId: cId,
        );
        await ref.read(profileProvider.notifier).refresh();
        stripeId = cId;
      }

      final url = await service.getPaymentSetupUrl(
        clientId: clientId,
        stripeCustomerId: stripeId,
      );
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        // Listen for app resume to sync payment methods
        _waitForResumeAndSync(ref, service, clientId);
      } else {
        throw 'Could not open $url';
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${t['wallet_payment_setup_error'] ?? 'Error'}: $e'),
          ),
        );
      }
    }
  }

  Future<void> _handleSyncPaymentMethods(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> t,
  ) async {
    try {
      final profile = ref.read(profileProvider).value;
      if (profile == null) return;
      await ref
          .read(walletServiceProvider)
          .syncPaymentMethods(clientId: profile.id);
      ref.invalidate(walletProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t['wallet_sync_done'] ?? 'Sync completed')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${t['wallet_sync_error'] ?? 'Sync error'}: $e'),
          ),
        );
      }
    }
  }

  Future<void> _handleSetDefault(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> method,
    Map<String, dynamic> t,
  ) async {
    final id = method['payment_method_id']?.toString();
    if (id == null || id.isEmpty) return;
    try {
      final profile = ref.read(profileProvider).value;
      if (profile == null) return;
      await ref
          .read(walletServiceProvider)
          .setDefaultPaymentMethod(
            clientId: profile.id,
            paymentMethodStripeId: id,
          );
      ref.invalidate(walletProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(t['wallet_default_done'] ?? 'Default updated'),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  Future<void> _handleDelete(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> method,
    Map<String, dynamic> t,
  ) async {
    final id = method['payment_method_id']?.toString();
    if (id == null || id.isEmpty) return;
    try {
      final profile = ref.read(profileProvider).value;
      if (profile == null) return;
      await ref
          .read(walletServiceProvider)
          .deletePaymentMethod(clientId: profile.id, paymentMethodStripeId: id);
      ref.invalidate(walletProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t['wallet_delete_done'] ?? 'Card removed')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  void _showDepositDialog(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> t,
  ) {
    final walletState = ref.read(walletProvider).value;
    final methods = walletState?.paymentMethods ?? [];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _DepositSheet(methods: methods, ref: ref, t: t),
    );
  }

  void _showWithdrawDialog(
    BuildContext context,
    WidgetRef ref,
    double currentBalance,
    Map<String, dynamic> t,
  ) {
    final ctrl = TextEditingController();
    final walletState = ref.read(walletProvider).value;
    final methods = walletState?.paymentMethods ?? [];

    int? selectedMethodId;
    if (methods.isNotEmpty) {
      final def = methods.firstWhere(
        (m) => m['default_method'] == true,
        orElse: () => methods.first,
      );
      selectedMethodId = (def['id'] as num).toInt();
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            t['wallet_withdraw_title'] ?? 'Withdraw Funds',
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${t['wallet_available_balance'] ?? 'Available balance'}: \$${currentBalance.toStringAsFixed(2)}',
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: CkColors.neutral500),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.bold),
                decoration: InputDecoration(
                  hintText: '0.00',
                  prefixText: '\$ ',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _kIndigo, width: 2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              if (methods.isNotEmpty) ...[
                Text(
                  t['wallet_withdraw_method'] ?? 'Deposit to Method',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: CkColors.neutral500.withValues(alpha: 0.3),
                    ),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      isExpanded: true,
                      value: selectedMethodId,
                      onChanged: (val) {
                        setState(() => selectedMethodId = val);
                      },
                      items: methods.map((m) {
                        final brand = (m['brand'] ?? 'CARD').toString();
                        final last4 = (m['last4'] ?? '••••').toString();
                        return DropdownMenuItem<int>(
                          value: (m['id'] as num).toInt(),
                          child: Text('$brand •••• $last4'),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ] else ...[
                Text(
                  t['wallet_add_card_first'] ??
                      'Please add a payment method first.',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: _kRed),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(t['wallet_cancel'] ?? 'Cancel'),
            ),
            ElevatedButton(
              onPressed: (selectedMethodId == null)
                  ? null
                  : () {
                      final amt = double.tryParse(ctrl.text);
                      if (amt != null && amt > 0 && amt <= currentBalance) {
                        final amountCents = (amt * 100).toInt();
                        ref
                            .read(walletProvider.notifier)
                            .withdraw(amountCents, paymentMethodId: selectedMethodId!);
                        Navigator.pop(ctx);
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: _kIndigo,
                foregroundColor: CkColors.neutral0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(t['wallet_confirm_withdraw'] ?? 'Withdraw'),
            ),
          ],
        ),
      ),
    );
  }
}
