part of '../client_wallet_page.dart';

// ─────────────────────────────────────────────────────────────────────────────
// _BalanceCard — wallet hero con gradiente full-width.
//
// Layout (siguiendo el ref de diseno):
//
//  ╭────────────────────────────────────────────╮
//  │     [ Wallet  | Connektions ]              │   ← toggle pill
//  │                                              │
//  │             $850.00  👁                      │   ← balance + visibility
//  │                                              │
//  │       [⬇]      [+]      [⇄]                 │   ← 3 round buttons
//  │     Withdraw  Top up  Exchange              │
//  ╰────────────────────────────────────────────╯
//
// El boton "Top up" arranca el flujo de deposito; cuando no hay metodo
// de pago, automaticamente abre el flujo de agregar tarjeta primero
// (logica que vive en el padre — el hero solo dispara los callbacks).
//
// Light mode: gradient cyan-azul claro → blanco/very-light al fondo.
// Dark mode:  gradient azul medio → navy oscuro.
// ─────────────────────────────────────────────────────────────────────────────

class _BalanceCard extends StatefulWidget {
  final double balance;
  final List<Map<String, dynamic>> paymentMethods;
  final String cardholderName;
  final bool isDark;
  final Map<String, dynamic> t;
  final VoidCallback onDeposit;
  final VoidCallback onWithdraw;

  const _BalanceCard({
    required this.balance,
    required this.t,
    required this.onDeposit,
    required this.onWithdraw,
    required this.cardholderName,
    required this.isDark,
    this.paymentMethods = const [],
  });

  @override
  State<_BalanceCard> createState() => _BalanceCardState();
}

class _BalanceCardState extends State<_BalanceCard> {
  String _selectedTab = 'wallet'; // 'wallet' | 'connektions'
  bool _balanceVisible = true;
  double _previousBalance = 0;

  @override
  void initState() {
    super.initState();
    _previousBalance = widget.balance;
  }

  @override
  void didUpdateWidget(covariant _BalanceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.balance != oldWidget.balance) {
      _previousBalance = oldWidget.balance;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final isDark = widget.isDark;

    // Gradient adaptado a modo.
    final gradientColors = isDark
        ? const [CkColors.primary700, CkColors.primary500, CkColors.info600]
        : const [CkColors.info400, CkColors.info300, CkColors.info100];

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: gradientColors,
          stops: const [0.0, 0.6, 1.0],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      child: Column(
        children: [
          // ── Toggle Wallet / Connektions ─────────────────────────────
          _WalletTabToggle(
            selected: _selectedTab,
            isDark: isDark,
            onSelect: (v) => setState(() => _selectedTab = v),
            walletLabel: t['wallet_tab_wallet'] ?? 'Wallet',
            connektionsLabel: t['wallet_tab_connektions'] ?? 'Connektions',
          ),
          const SizedBox(height: 26),

          // ── Big balance + eye icon ─────────────────────────────────
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween<double>(
                  begin: _previousBalance,
                  end: widget.balance,
                ),
                duration: const Duration(milliseconds: 700),
                curve: Curves.easeOutCubic,
                builder: (_, value, _) => Text(
                  _balanceVisible
                      ? NumberFormat.currency(
                          symbol: '\$',
                          decimalDigits: 2,
                        ).format(value)
                      : '•••••••',
                  style: const TextStyle(
                    fontFamily: 'GoogleSansFlex',
                    fontSize: 36,
                    fontWeight: FontWeight.w800,
                    color: CkColors.neutral0,
                    height: 1.05,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: () =>
                    setState(() => _balanceVisible = !_balanceVisible),
                child: Icon(
                  _balanceVisible
                      ? HugeIcons.strokeRoundedView
                      : HugeIcons.strokeRoundedViewOff,
                  size: 22,
                  color: CkColors.neutral0.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),

          // ── 3 round action buttons ──────────────────────────────────
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _WalletAction(
                icon: HugeIcons.strokeRoundedArrowUpRight01,
                label: t['wallet_withdraw'] ?? 'Withdraw',
                onTap: widget.onWithdraw,
                isDark: isDark,
              ),
              _WalletAction(
                icon: HugeIcons.strokeRoundedAdd01,
                label: t['wallet_top_up'] ?? 'Top up',
                onTap: widget.onDeposit,
                isDark: isDark,
              ),
              _WalletAction(
                icon: HugeIcons.strokeRoundedExchange01,
                label: t['wallet_exchange'] ?? 'Exchange',
                // Exchange aun no esta implementado — mostramos un
                // snackbar "proximamente" hasta que se conecte la
                // logica de conversion CNK ↔ fiat.
                onTap: () => _showComingSoon(context, t),
                isDark: isDark,
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showComingSoon(BuildContext context, Map<String, dynamic> t) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(t['wallet_exchange_soon'] ?? 'Próximamente'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _WalletTabToggle — pill con dos tabs (Wallet / Connektions).
// ─────────────────────────────────────────────────────────────────────────────

class _WalletTabToggle extends StatelessWidget {
  final String selected;
  final bool isDark;
  final ValueChanged<String> onSelect;
  final String walletLabel;
  final String connektionsLabel;

  const _WalletTabToggle({
    required this.selected,
    required this.isDark,
    required this.onSelect,
    required this.walletLabel,
    required this.connektionsLabel,
  });

  @override
  Widget build(BuildContext context) {
    // Pill flotante sobre el gradient — fondo translucido glass.
    final pillBg = CkColors.neutral0.withValues(alpha: 0.22);

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: pillBg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: CkColors.neutral0.withValues(alpha: 0.25),
          width: 0.6,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _tab(
            label: walletLabel,
            active: selected == 'wallet',
            onTap: () => onSelect('wallet'),
          ),
          _tab(
            label: connektionsLabel,
            active: selected == 'connektions',
            onTap: () => onSelect('connektions'),
          ),
        ],
      ),
    );
  }

  Widget _tab({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 9),
        decoration: BoxDecoration(
          color: active ? CkColors.neutral0 : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: CkColors.neutral1000.withValues(alpha: 0.08),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'GoogleSansFlex',
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: active ? CkColors.info600 : CkColors.neutral0,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _WalletAction — boton circular con icono + label debajo.
// ─────────────────────────────────────────────────────────────────────────────

class _WalletAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isDark;

  const _WalletAction({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final circleBg = isDark
        ? CkColors.neutral0.withValues(alpha: 0.18)
        : CkColors.neutral0;
    final iconColor = isDark ? CkColors.neutral0 : CkColors.info600;
    final labelColor = CkColors.neutral0;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: circleBg,
              shape: BoxShape.circle,
              boxShadow: isDark
                  ? null
                  : [
                      BoxShadow(
                        color: CkColors.neutral1000.withValues(alpha: 0.08),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
            ),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'GoogleSansFlex',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: labelColor.withValues(alpha: 0.92),
            ),
          ),
        ],
      ),
    );
  }
}
