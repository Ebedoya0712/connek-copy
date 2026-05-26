part of '../client_wallet_page.dart';

// ─────────────────────────────────────────────────────────────────────────────
// _PaymentMethodCard — fila tipo lista con icono + texto + chevron.
//
// Layout:
//
//   [icon] Visa ending in 4242            [Default badge]  ›
//          Expires 12/28
//
// El popup menu (...) se accede con long-press para no llenar la fila
// de iconos; tap normal abre el detalle (callback `onTap`).
// ─────────────────────────────────────────────────────────────────────────────

class _PaymentMethodCard extends StatelessWidget {
  final Map<String, dynamic> method;
  final bool isDark;
  final Color cardBg;
  final Color borderClr;
  final Map<String, dynamic> t;
  final VoidCallback onSetDefault;
  final VoidCallback onDelete;

  const _PaymentMethodCard({
    required this.method,
    required this.isDark,
    required this.cardBg,
    required this.borderClr,
    required this.t,
    required this.onSetDefault,
    required this.onDelete,
  });

  /// Iconos por marca — usa Connek tokens sin literales.
  IconData _brandIcon(String brand) {
    // Solo manejamos credit card icon — los SVG de marca real (Visa,
    // Mastercard) viven en assets si despues queres especializar.
    return HugeIcons.strokeRoundedCreditCard;
  }

  String _displayTitle() {
    final brand =
        (method['brand'] ?? method['card']?['brand'] ?? 'Card').toString();
    final last4 =
        (method['last4'] ?? method['card']?['last4'] ?? '••••').toString();
    // Capitalizamos solo la primera letra del brand para que quede
    // "Visa ending in 4242" en lugar de "VISA ending in 4242".
    final brandPretty = brand.isEmpty
        ? 'Card'
        : '${brand[0].toUpperCase()}${brand.substring(1).toLowerCase()}';
    return '$brandPretty ending in $last4';
  }

  String _displaySubtitle() {
    final m = method['exp_month'] ?? method['card']?['exp_month'];
    final y = method['exp_year'] ?? method['card']?['exp_year'];
    if (m == null || y == null) return '';
    final mm = m.toString().padLeft(2, '0');
    final yStr = y.toString();
    final yy = yStr.length >= 2 ? yStr.substring(yStr.length - 2) : yStr;
    final label = t['wallet_expires'] ?? 'Expires';
    return '$label $mm/$yy';
  }

  @override
  Widget build(BuildContext context) {
    final isDefault = method['default_method'] == true;
    final title = _displayTitle();
    final subtitle = _displaySubtitle();
    final brand =
        (method['brand'] ?? method['card']?['brand'] ?? '').toString();

    final titleColor = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final subtitleColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.5)
        : CkColors.neutral500;
    final chevronColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.4)
        : CkColors.neutral400;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderClr, width: 1),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          // Tap → sheet con la tarjeta visual grande + acciones.
          // Long-press → mismo sheet (en caso de tap rapido accidental
          // el usuario tiene un fallback consistente).
          onTap: () => _openDetailSheet(context),
          onLongPress: () => _openDetailSheet(context),
          child: Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: CkColors.info500.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    _brandIcon(brand),
                    color: CkColors.info600,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'GoogleSansFlex',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: titleColor,
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontFamily: 'GoogleSansFlex',
                            fontSize: 12,
                            color: subtitleColor,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (isDefault) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: CkColors.info500.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      t['wallet_default_badge'] ?? 'Default',
                      style: const TextStyle(
                        fontFamily: 'GoogleSansFlex',
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: CkColors.info600,
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 6),
                Icon(
                  HugeIcons.strokeRoundedArrowRight01,
                  size: 18,
                  color: chevronColor,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Abre el sheet de detalle del metodo de pago — muestra la tarjeta
  /// visual grande + acciones (set default / delete). La logica vive
  /// en `showPaymentMethodSheet` (credit_card_visual.dart) para que se
  /// pueda reusar desde otros call sites.
  void _openDetailSheet(BuildContext context) {
    showPaymentMethodSheet(
      context: context,
      method: method,
      isDark: isDark,
      t: t,
      onSetDefault: onSetDefault,
      onDelete: onDelete,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _ConnekWalletRow — item especial al final de Payment Methods que muestra
// el balance CNK del usuario con un icono gradient violeta/rosa.
// ─────────────────────────────────────────────────────────────────────────────

class _ConnekWalletRow extends StatelessWidget {
  final bool isDark;
  final Color cardBg;
  final Color borderClr;
  final Map<String, dynamic> t;

  const _ConnekWalletRow({
    required this.isDark,
    required this.cardBg,
    required this.borderClr,
    required this.t,
  });

  @override
  Widget build(BuildContext context) {
    final titleColor = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final subtitleColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.5)
        : CkColors.neutral500;
    final chevronColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.4)
        : CkColors.neutral400;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderClr, width: 1),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _showCnkInfo(context, isDark),
          child: Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [CkColors.secondary500, CkColors.error400],
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    HugeIcons.strokeRoundedWallet01,
                    color: CkColors.neutral0,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        t['wallet_cnk_title'] ?? 'Connek Wallet',
                        style: TextStyle(
                          fontFamily: 'GoogleSansFlex',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: titleColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '0 CNK',
                        style: TextStyle(
                          fontFamily: 'GoogleSansFlex',
                          fontSize: 12,
                          color: subtitleColor,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  HugeIcons.strokeRoundedArrowRight01,
                  size: 18,
                  color: chevronColor,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Abre un sheet informativo sobre el Connek Wallet (CNK token).
  /// En el futuro este sheet podria mostrar historial, transfer y
  /// conversion CNK ↔ USD, pero por ahora solo explica que es.
  void _showCnkInfo(BuildContext context, bool isDark) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: isDark
                      ? CkColors.neutral0.withValues(alpha: 0.18)
                      : CkColors.neutral300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [CkColors.secondary500, CkColors.error400],
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Icon(
                  HugeIcons.strokeRoundedWallet01,
                  color: CkColors.neutral0,
                  size: 30,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                t['wallet_cnk_title'] ?? 'Connek Wallet',
                style: TextStyle(
                  fontFamily: 'GoogleSansFlex',
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '0 CNK',
                style: TextStyle(
                  fontFamily: 'GoogleSansFlex',
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: CkColors.secondary500,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                t['wallet_cnk_info'] ??
                    'Tu balance de Connek Token. Lo usas dentro '
                        'de la app para premios, descuentos y referidos. '
                        'Pronto vas a poder convertirlo a tu wallet en USD.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'GoogleSansFlex',
                  fontSize: 13,
                  height: 1.45,
                  color: isDark
                      ? CkColors.neutral0.withValues(alpha: 0.65)
                      : CkColors.neutral500,
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: Material(
                  color: CkColors.info500,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => Navigator.of(ctx).pop(),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Center(
                        child: Text(
                          'Entendido',
                          style: TextStyle(
                            fontFamily: 'GoogleSansFlex',
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: CkColors.neutral0,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _AddPaymentMethodRow — CTA al final de la lista para agregar tarjeta.
// ─────────────────────────────────────────────────────────────────────────────

class _AddPaymentMethodRow extends StatelessWidget {
  final bool isDark;
  final Color borderClr;
  final VoidCallback onTap;
  final Map<String, dynamic> t;

  const _AddPaymentMethodRow({
    required this.isDark,
    required this.borderClr,
    required this.onTap,
    required this.t,
  });

  @override
  Widget build(BuildContext context) {
    final fg = isDark
        ? CkColors.neutral0.withValues(alpha: 0.7)
        : CkColors.neutral600;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderClr, width: 1),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  HugeIcons.strokeRoundedAdd01,
                  color: fg,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Text(
                  t['wallet_add_new_method'] ?? 'Add New Payment method',
                  style: TextStyle(
                    fontFamily: 'GoogleSansFlex',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: fg,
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
