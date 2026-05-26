part of '../client_wallet_page.dart';

// ─────────────────────────────────────────────────────────────────────────────
// _CreditCardVisual — render de "credit card real" para mostrar abajo del
// hero o dentro de un sheet de detalle.
//
// Layout (aspect 1.585, proporcion ISO):
//
//  ┌────────────────────────────────────────────┐
//  │  VISA                          Default     │  ← brand + badge
//  │                                              │
//  │                                  [chip]     │  ← chip dorado
//  │                                              │
//  │  •••• •••• •••• 4242              12/28     │  ← masked + expiry
//  └────────────────────────────────────────────┘
//
// Brand logo: usamos un text style fuerte tipo "VISA" en italic bold;
// si nos pasan otra marca, mostramos su nombre upper-cased. Soporta
// gradient/colores personalizables via `accent`.
// ─────────────────────────────────────────────────────────────────────────────

class _CreditCardVisual extends StatelessWidget {
  final Map<String, dynamic> method;
  final bool isDark;
  final Map<String, dynamic> t;
  final VoidCallback? onTap;

  const _CreditCardVisual({
    required this.method,
    required this.isDark,
    required this.t,
    this.onTap,
  });

  String get _brand =>
      (method['brand'] ?? method['card']?['brand'] ?? 'CARD').toString();

  String get _last4 =>
      (method['last4'] ?? method['card']?['last4'] ?? '••••').toString();

  String? get _expiry {
    final m = method['exp_month'] ?? method['card']?['exp_month'];
    final y = method['exp_year'] ?? method['card']?['exp_year'];
    if (m == null || y == null) return null;
    final mm = m.toString().padLeft(2, '0');
    final yStr = y.toString();
    final yy = yStr.length >= 2 ? yStr.substring(yStr.length - 2) : yStr;
    return '$mm/$yy';
  }

  bool get _isDefault => method['default_method'] == true;

  @override
  Widget build(BuildContext context) {
    // Gradient adaptado a modo — siempre cara azul para la marca
    // "Connek", aunque en dark mode oscurecemos las paradas.
    final colors = isDark
        ? const [CkColors.primary700, CkColors.primary500, CkColors.info500]
        : const [CkColors.info500, CkColors.primary500, CkColors.primary600];

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AspectRatio(
          aspectRatio: 1.585,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: colors,
              ),
              boxShadow: [
                BoxShadow(
                  color: CkColors.primary500.withValues(alpha: 0.35),
                  blurRadius: 22,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Top: brand + Default badge ────────────────────
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _BrandMark(brand: _brand),
                      const Spacer(),
                      if (_isDefault)
                        Text(
                          t['wallet_default_badge'] ?? 'Default',
                          style: TextStyle(
                            fontFamily: 'GoogleSansFlex',
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: CkColors.neutral0.withValues(alpha: 0.85),
                          ),
                        ),
                    ],
                  ),

                  const Spacer(),

                  // ── Middle-right: chip ─────────────────────────────
                  Align(
                    alignment: Alignment.centerRight,
                    child: _CardChip(),
                  ),

                  const Spacer(),

                  // ── Bottom: masked number + expiry ─────────────────
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Text(
                          '•••• •••• •••• $_last4',
                          style: const TextStyle(
                            fontFamily: 'GoogleSansFlex',
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: CkColors.neutral0,
                            letterSpacing: 2.5,
                          ),
                        ),
                      ),
                      if (_expiry != null) ...[
                        const SizedBox(width: 10),
                        Text(
                          _expiry!,
                          style: const TextStyle(
                            fontFamily: 'GoogleSansFlex',
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: CkColors.neutral0,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _BrandMark — "VISA" / "Mastercard" / brand name en blanco.
// ─────────────────────────────────────────────────────────────────────────────

class _BrandMark extends StatelessWidget {
  final String brand;
  const _BrandMark({required this.brand});

  @override
  Widget build(BuildContext context) {
    final b = brand.toLowerCase();
    if (b.contains('visa')) {
      // Logo simple "VISA" en italic bold, estilo clasico.
      return const Text(
        'VISA',
        style: TextStyle(
          fontFamily: 'GoogleSansFlex',
          fontStyle: FontStyle.italic,
          fontSize: 22,
          fontWeight: FontWeight.w900,
          color: CkColors.neutral0,
          letterSpacing: 1.5,
        ),
      );
    }
    if (b.contains('master')) {
      // Mock simple del logo Mastercard: dos circulos overlap.
      return SizedBox(
        width: 44,
        height: 26,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: CkColors.error500.withValues(alpha: 0.95),
                ),
              ),
            ),
            Positioned(
              right: 0,
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: CkColors.warning500.withValues(alpha: 0.85),
                ),
              ),
            ),
          ],
        ),
      );
    }
    // Generico: solo el nombre upper-cased.
    return Text(
      brand.toUpperCase(),
      style: const TextStyle(
        fontFamily: 'GoogleSansFlex',
        fontSize: 16,
        fontWeight: FontWeight.w900,
        color: CkColors.neutral0,
        letterSpacing: 1.2,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _CardChip (visual) — chip dorado con grid pattern.
// ─────────────────────────────────────────────────────────────────────────────

class _CardChip extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 28,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFE5C97A),
            Color(0xFFB68A2D),
            Color(0xFFE5C97A),
          ],
        ),
        borderRadius: BorderRadius.circular(5),
      ),
      child: CustomPaint(painter: _ChipGridPainter()),
    );
  }
}

class _ChipGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = CkColors.neutral1000.withValues(alpha: 0.28)
      ..strokeWidth = 0.6
      ..style = PaintingStyle.stroke;
    const pad = 4.0;
    canvas.drawLine(
      Offset(pad, size.height / 3),
      Offset(size.width - pad, size.height / 3),
      p,
    );
    canvas.drawLine(
      Offset(pad, size.height * 2 / 3),
      Offset(size.width - pad, size.height * 2 / 3),
      p,
    );
    canvas.drawLine(
      Offset(size.width / 2, pad),
      Offset(size.width / 2, size.height - pad),
      p,
    );
  }

  @override
  bool shouldRepaint(_) => false;
}

// ─────────────────────────────────────────────────────────────────────────────
// showPaymentMethodSheet — abre un sheet modal con la tarjeta visual
// grande + acciones (Set default / Delete). Es el "detalle" del metodo.
// ─────────────────────────────────────────────────────────────────────────────

Future<void> showPaymentMethodSheet({
  required BuildContext context,
  required Map<String, dynamic> method,
  required bool isDark,
  required Map<String, dynamic> t,
  required VoidCallback onSetDefault,
  required VoidCallback onDelete,
}) {
  final isDefault = method['default_method'] == true;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag handle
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
            // Tarjeta visual grande
            _CreditCardVisual(method: method, isDark: isDark, t: t),
            const SizedBox(height: 20),
            if (!isDefault)
              ListTile(
                leading: const Icon(
                  HugeIcons.strokeRoundedCheckmarkCircle01,
                  color: CkColors.info600,
                ),
                title: Text(t['wallet_set_default'] ?? 'Set as default'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  onSetDefault();
                },
              ),
            ListTile(
              leading: const Icon(
                HugeIcons.strokeRoundedDelete02,
                color: CkColors.error500,
              ),
              title: Text(
                t['wallet_delete_method'] ?? 'Delete',
                style: const TextStyle(color: CkColors.error500),
              ),
              onTap: () {
                Navigator.of(ctx).pop();
                onDelete();
              },
            ),
          ],
        ),
      ),
    ),
  );
}
