part of '../client_wallet_page.dart';

// ── DEPOSIT BOTTOM SHEET ─────────────────────────────────────────

class _DepositSheet extends StatefulWidget {
  final List<Map<String, dynamic>> methods;
  final WidgetRef ref;
  final Map<String, dynamic> t;

  const _DepositSheet({
    required this.methods,
    required this.ref,
    required this.t,
  });

  @override
  State<_DepositSheet> createState() => _DepositSheetState();
}

class _DepositSheetState extends State<_DepositSheet> {
  static const _kIndigo = CkColors.primary500;
  static const _quickAmounts = [10.0, 25.0, 50.0, 100.0, 200.0, 500.0];
  static const _warnThreshold = 300.0;

  final _ctrl = TextEditingController();
  int? _selectedMethodId;
  double _amount = 0;
  bool _isLoading = false;
  bool _confirmed = false; // for the >$300 warning step

  @override
  void initState() {
    super.initState();
    if (widget.methods.isNotEmpty) {
      final def = widget.methods.firstWhere(
        (m) => m['default_method'] == true,
        orElse: () => widget.methods.first,
      );
      _selectedMethodId = (def['id'] as num).toInt();
    }
    _ctrl.addListener(() {
      final v = double.tryParse(_ctrl.text) ?? 0;
      setState(() {
        _amount = v;
        if (v <= _warnThreshold) _confirmed = false;
      });
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _setQuick(double val) {
    _ctrl.text = val.toStringAsFixed(2);
    setState(() {
      _amount = val;
      if (val <= _warnThreshold) _confirmed = false;
    });
  }

  Future<void> _submit() async {
    final methodId = _selectedMethodId;
    if (_amount <= 0 || methodId == null) return;
    if (_amount > _warnThreshold && !_confirmed) {
      setState(() => _confirmed = true);
      return;
    }
    setState(() => _isLoading = true);
    try {
      final amountCents = (_amount * 100).toInt();
      await widget.ref
          .read(walletProvider.notifier)
          .deposit(amountCents, paymentMethodId: methodId);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  String _cardBrandIcon(String brand) {
    switch (brand.toLowerCase()) {
      case 'visa': return '💳 Visa';
      case 'mastercard': return '💳 Mastercard';
      case 'amex': return '💳 Amex';
      default: return '💳 ${brand.isEmpty ? 'Card' : brand}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = Theme.of(context).scaffoldBackgroundColor;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral900;
    final subColor = isDark ? CkColors.white60 : CkColors.neutral600!;
    final fillColor = isDark ? CkBnk.bnk1 : CkColors.neutral100;
    final hasNoCard = widget.methods.isEmpty;
    final needsWarning = _amount > _warnThreshold;
    final canSubmit = _amount > 0 && !hasNoCard && _selectedMethodId != null;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom + 24,
          left: 24, right: 24, top: 12,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle
            Center(
              child: Container(
                width: 40, height: 4,
                decoration: BoxDecoration(
                  color: CkColors.neutral300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [CkColors.primary500, CkColors.primary400],
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(HugeIcons.strokeRoundedWallet01,
                    color: CkColors.neutral0, size: 22),
                ),
                const SizedBox(width: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Añadir fondos',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 20, fontWeight: FontWeight.bold, color: textColor)),
                    Text('Carga tu wallet de forma segura',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: subColor)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 28),

            // Amount input
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: BoxDecoration(
                color: fillColor,
                borderRadius: BorderRadius.circular(16),
                border: _amount > 0
                    ? Border.all(color: _kIndigo.withValues(alpha: 0.5), width: 1.5)
                    : null,
              ),
              child: Row(
                children: [
                  Text('\$',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 32, fontWeight: FontWeight.bold,
                      color: _amount > 0 ? _kIndigo : CkColors.neutral400!)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      autofocus: true,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 32, fontWeight: FontWeight.bold, color: textColor),
                      decoration: InputDecoration(
                        hintText: '0.00',
                        hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 32, fontWeight: FontWeight.bold,
                          color: CkColors.neutral400),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  if (_amount > 0)
                    GestureDetector(
                      onTap: () {
                        _ctrl.clear();
                        setState(() { _amount = 0; _confirmed = false; });
                      },
                      child: Icon(Icons.close_rounded, color: CkColors.neutral400, size: 20),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Quick amount chips
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _quickAmounts.map((v) {
                  final selected = _amount == v;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: () => _setQuick(v),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: selected ? _kIndigo : fillColor,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: selected ? _kIndigo : CkColors.neutral500.withValues(alpha: 0.2)),
                        ),
                        child: Text('\$${v.toInt()}',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: selected ? CkColors.neutral0 : subColor,
                          )),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 22),

            // Card selector
            Text('Cobrar con',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13, fontWeight: FontWeight.w600, color: subColor)),
            const SizedBox(height: 10),

            if (hasNoCard) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: CkColors.error500.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: CkColors.error500.withValues(alpha: 0.2)),
                ),
                child: Row(
                  children: [
                    const Icon(HugeIcons.strokeRoundedAlert01,
                      color: CkColors.error500, size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Agrega una tarjeta para continuar',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: CkColors.error500),
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              ...widget.methods.map((m) {
                final id = (m['id'] as num).toInt();
                final brand = (m['brand'] ?? 'Card').toString();
                final last4 = (m['last4'] ?? '••••').toString();
                final expM = m['exp_month']?.toString() ?? '';
                final expY = m['exp_year']?.toString() ?? '';
                final isSelected = _selectedMethodId == id;
                return GestureDetector(
                  onTap: () => setState(() => _selectedMethodId = id),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? _kIndigo.withValues(alpha: 0.08)
                          : fillColor,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSelected ? _kIndigo : Colors.transparent,
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 42, height: 28,
                          decoration: BoxDecoration(
                            color: isDark ? CkColors.white12 : CkColors.neutral200,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Center(
                            child: Text(
                              brand.substring(0, brand.length.clamp(0, 2)).toUpperCase(),
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: isSelected ? _kIndigo : subColor,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${_cardBrandIcon(brand)}  •••• $last4',
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 14, fontWeight: FontWeight.w600,
                                  color: textColor)),
                              if (expM.isNotEmpty && expY.isNotEmpty)
                                Text('Expira $expM/$expY',
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 11, color: subColor)),
                            ],
                          ),
                        ),
                        if (m['default_method'] == true)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: _kIndigo.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text('Default',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 10, color: _kIndigo,
                                fontWeight: FontWeight.w600)),
                          ),
                        const SizedBox(width: 8),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          width: 20, height: 20,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isSelected ? _kIndigo : Colors.transparent,
                            border: Border.all(
                              color: isSelected ? _kIndigo : CkColors.neutral500.withValues(alpha: 0.3),
                              width: 2),
                          ),
                          child: isSelected
                              ? const Icon(Icons.check, size: 12, color: CkColors.neutral0)
                              : null,
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],

            const SizedBox(height: 16),

            // Warning banner (>$300)
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              child: needsWarning
                  ? Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _confirmed
                            ? CkColors.warning500.withValues(alpha: 0.08)
                            : CkColors.warning500.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _confirmed
                              ? CkColors.warning500.withValues(alpha: 0.4)
                              : CkColors.warning500.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            _confirmed
                                ? HugeIcons.strokeRoundedAlert01
                                : HugeIcons.strokeRoundedInformationCircle,
                            color: _confirmed ? CkColors.warning500 : CkColors.warning700,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _confirmed
                                  ? 'Confirma el cargo de \$${_amount.toStringAsFixed(2)} a tu tarjeta. Esta operación no se puede revertir.'
                                  : 'Estás añadiendo más de \$300. Asegúrate de que el monto es correcto antes de continuar.',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 12,
                                color: _confirmed ? CkColors.warning800 : CkColors.warning800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),

            // Security row
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(HugeIcons.strokeRoundedLockPassword,
                  size: 13, color: CkColors.neutral400),
                const SizedBox(width: 4),
                Text('Pago procesado de forma segura · Stripe',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: CkColors.neutral400)),
              ],
            ),
            const SizedBox(height: 14),

            // CTA button
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: canSubmit && !_isLoading ? _submit : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: needsWarning && !_confirmed
                      ? CkColors.warning700
                      : _kIndigo,
                  foregroundColor: CkColors.neutral0,
                  elevation: 0,
                  disabledBackgroundColor: CkColors.neutral300,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
                ),
                child: _isLoading
                    ? const SizedBox(
                        width: 22, height: 22,
                        child: CircularProgressIndicator(
                          color: CkColors.neutral0, strokeWidth: 2.5))
                    : Text(
                        needsWarning && !_confirmed
                            ? 'Entiendo, continuar'
                            : _amount > 0
                                ? 'Añadir \$${_amount.toStringAsFixed(2)}'
                                : 'Añadir fondos',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        )),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
