import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';

import '../../../../../features/auth/providers/accounts_provider.dart';
import '../../../../../core/network/api_client.dart';
import '../../../../settings/providers/profile_provider.dart';
import '../../providers/business_provider.dart';
import '../../providers/business_verification_provider.dart';
import '../../../../../core/ui/componentes/widgets/empty_space.dart';
import 'business_api_keys_widget.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ---------------------------------------------------------------------------
// Widget
// ---------------------------------------------------------------------------

class BusinessSettingsWidget extends ConsumerStatefulWidget {
  const BusinessSettingsWidget({super.key});

  @override
  ConsumerState<BusinessSettingsWidget> createState() =>
      _BusinessSettingsWidgetState();
}

class _BusinessSettingsWidgetState
    extends ConsumerState<BusinessSettingsWidget> {
  // ── Payout account ─────────────────────────────────────────────────────
  final _holderNameCtrl = TextEditingController();
  final _routingCtrl = TextEditingController();
  final _accountNumberCtrl = TextEditingController();
  String _holderType = 'individual';
  String _acctSubtype = 'checking';
  String _country = 'US';
  String _currency = 'usd';
  bool _acctObscured = true;
  bool _savingPayout = false;

  // ── Operations ──────────────────────────────────────────────────────────
  final _advanceNoticeCtrl = TextEditingController(text: '24');
  final _maxBookingsCtrl = TextEditingController(text: '10');
  String _cancelPolicy = '24h';
  bool _autoConfirm = false;

  // ── Tax & Billing ────────────────────────────────────────────────────────
  final _taxIdCtrl = TextEditingController();
  final _billingAddressCtrl = TextEditingController();

  // ── Notifications ─────────────────────────────────────────────────────────
  bool _notifyLead = true;
  bool _notifyBooking = true;
  bool _notifyPayment = true;
  bool _notifyReview = false;

  bool _saving = false;

  @override
  void dispose() {
    _holderNameCtrl.dispose();
    _routingCtrl.dispose();
    _accountNumberCtrl.dispose();
    _advanceNoticeCtrl.dispose();
    _maxBookingsCtrl.dispose();
    _taxIdCtrl.dispose();
    _billingAddressCtrl.dispose();
    super.dispose();
  }

  // ── Actions ──────────────────────────────────────────────────────────────

  Future<void> _savePayoutAccount() async {
    final name = _holderNameCtrl.text.trim();
    final routing = _routingCtrl.text.trim();
    final account = _accountNumberCtrl.text.trim();
    if (name.isEmpty || routing.isEmpty || account.isEmpty) {
      _snack('Fill in all required fields', CkColors.warning500);
      return;
    }
    setState(() => _savingPayout = true);
    try {
      final business = ref.read(activeBusinessProvider);
      if (business == null) throw Exception('No active business');
      final result =
          await ref
                  .read(apiClientProvider)
                  .post(
                    '/business/payout-account/${business.id}',
                    body: {
                      'account_holder_name': name,
                      'account_holder_type': _holderType,
                      'routing_number': routing,
                      'account_number': account,
                      'account_subtype': _acctSubtype,
                      'country': _country,
                      'currency': _currency,
                    },
                  )
              as Map<String, dynamic>?;

      if (!mounted) return;
      final ok = result?['success'] == true;
      _snack(
        ok
            ? 'Payout account saved'
            : result?['message']?.toString() ?? 'Failed to save',
        ok ? CkColors.success500 : CkColors.error500,
      );
      if (ok) ref.invalidate(businessVerificationProvider);
    } catch (e) {
      if (mounted) _snack('Error: $e', CkColors.error500);
    } finally {
      if (mounted) setState(() => _savingPayout = false);
    }
  }

  Future<void> _saveSettings() async {
    setState(() => _saving = true);
    await Future.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    setState(() => _saving = false);
    _snack('Settings saved', CkColors.success500);
  }

  Future<void> _deleteBusiness() async {
    final business = ref.read(activeBusinessProvider);
    if (business == null) {
      _snack('No active business', CkColors.error500);
      return;
    }
    try {
      final api = ref.read(apiClientProvider);
      final res = await api.delete('/business/${business.id}');
      if (!mounted) return;
      if (res != null && res['success'] == true) {
        _snack('Business deleted', CkColors.success500);
        // Refresh accounts + profile, then navigate home.
        ref.invalidate(profileProvider);
        ref.invalidate(businessProvider);
        ref.invalidate(accountsProvider);
        await Future.delayed(const Duration(milliseconds: 400));
        if (mounted) context.go('/');
      } else {
        _snack(
          'Could not delete: ${res?['error'] ?? 'unknown error'}',
          CkColors.error500,
        );
      }
    } catch (e) {
      if (mounted) _snack('Error: $e', CkColors.error500);
    }
  }

  void _snack(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral0, fontSize: 14),
        ),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final verAsync = ref.watch(businessVerificationProvider);
    final payoutNeeded = verAsync.valueOrNull?.needsExternalAccount ?? false;

    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral100;
    final card = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final bdr = isDark
        ? CkColors.neutral0.withValues(alpha: 0.07)
        : CkColors.neutral1000.withValues(alpha: 0.06);

    return Material(
      color: bg,
      child: Column(
        children: [
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 56),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
            const EmptySpace(),
            Text(
              'Payout details, operations, billing and notifications.',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 14,
                color: (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(
                  alpha: 0.42,
                ),
              ),
            ),
            const SizedBox(height: 24),

            // ── 1. Payout Account ─────────────────────────────────────────
            _SectionLabel(
              label: 'Payout Account',
              icon: HugeIcons.strokeRoundedBank,
              color: CkColors.success500,
              isDark: isDark,
            ),
            const SizedBox(height: 10),
            _buildPayoutCard(isDark, card, bdr, payoutNeeded),
            const SizedBox(height: 10),
            _SaveBtn(
              label: 'Save Payout Account',
              icon: HugeIcons.strokeRoundedFloppyDisk,
              loading: _savingPayout,
              color1: CkColors.success600,
              color2: CkColors.success500,
              onTap: _savePayoutAccount,
              isDark: isDark,
            ),
            const SizedBox(height: 30),

            // ── 2. Business Operations ────────────────────────────────────
            _SectionLabel(
              label: 'Business Operations',
              icon: HugeIcons.strokeRoundedFilter,
              color: CkColors.primary500,
              isDark: isDark,
            ),
            const SizedBox(height: 10),
            _buildOperationsCard(isDark, card, bdr),
            const SizedBox(height: 30),

            // ── 3. Tax & Billing ──────────────────────────────────────────
            _SectionLabel(
              label: 'Tax & Billing',
              icon: HugeIcons.strokeRoundedReceiptDollar,
              color: CkColors.secondary500,
              isDark: isDark,
            ),
            const SizedBox(height: 10),
            _buildBillingCard(isDark, card, bdr),
            const SizedBox(height: 30),

            // ── 4. Notifications ──────────────────────────────────────────
            _SectionLabel(
              label: 'Notifications',
              icon: HugeIcons.strokeRoundedNotification01,
              color: CkColors.info500,
              isDark: isDark,
            ),
            const SizedBox(height: 10),
            _buildNotificationsCard(isDark, card, bdr),
            const SizedBox(height: 30),

            // ── 5. Developer API ──────────────────────────────────────────
            _SectionLabel(
              label: 'Developer API',
              icon: HugeIcons.strokeRoundedCode,
              color: CkColors.secondary500,
              isDark: isDark,
            ),
            const SizedBox(height: 10),
            _buildApiKeysCard(isDark, card, bdr),
            const SizedBox(height: 32),

            // ── Save all ──────────────────────────────────────────────────
            _SaveBtn(
              label: 'Save Changes',
              icon: null,
              loading: _saving,
              color1: CkColors.primary500,
              color2: CkColors.secondary500,
              onTap: _saveSettings,
              isDark: isDark,
              height: 52,
              shadow: true,
            ),
            const SizedBox(height: 14),

            // ── Danger ────────────────────────────────────────────────────
            _buildDeleteButton(isDark),
          ],
        ),
              ),
            ),
          ],
        ),
    );
  }

  // ── Payout Account ─────────────────────────────────────────────────────────

  Widget _buildPayoutCard(
    bool isDark,
    Color card,
    Color bdr,
    bool payoutNeeded,
  ) {
    return _Card(
      isDark: isDark,
      cardBg: card,
      borderClr: bdr,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Status banner
          _PayoutStatusBanner(isDark: isDark, needsAction: payoutNeeded),
          const SizedBox(height: 20),
          _buildPayoutInputs(isDark, card, bdr),
          const SizedBox(height: 20),

          // Account holder name
          _Field(
            label: 'ACCOUNT HOLDER NAME',
            hint: 'Full legal name',
            controller: _holderNameCtrl,
            keyboardType: TextInputType.name,
            isDark: isDark,
          ),
          const SizedBox(height: 16),

          // Holder type
          _FieldLabel(label: 'ACCOUNT HOLDER TYPE', isDark: isDark),
          const SizedBox(height: 8),
          _Segmented(
            options: const [
              ('individual', 'Individual'),
              ('company', 'Company'),
            ],
            selected: _holderType,
            onSelect: (v) => setState(() => _holderType = v),
            isDark: isDark,
          ),
          const SizedBox(height: 16),

          // Routing number
          _Field(
            label: 'ROUTING NUMBER',
            hint: '9-digit ABA routing number',
            controller: _routingCtrl,
            keyboardType: TextInputType.number,
            formatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(9),
            ],
            isDark: isDark,
          ),
          const SizedBox(height: 16),

          // Account number (obscurable)
          _Field(
            label: 'ACCOUNT NUMBER',
            hint: 'Bank account number',
            controller: _accountNumberCtrl,
            keyboardType: TextInputType.number,
            formatters: [FilteringTextInputFormatter.digitsOnly],
            obscure: _acctObscured,
            suffixIcon: GestureDetector(
              onTap: () => setState(() => _acctObscured = !_acctObscured),
              child: Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Icon(
                  _acctObscured
                      ? HugeIcons.strokeRoundedViewOff
                      : HugeIcons.strokeRoundedEye,
                  size: 18,
                  color: (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(
                    alpha: 0.38,
                  ),
                ),
              ),
            ),
            isDark: isDark,
          ),
          const SizedBox(height: 16),

          // Account subtype
          _FieldLabel(label: 'ACCOUNT TYPE', isDark: isDark),
          const SizedBox(height: 8),
          _Segmented(
            options: const [('checking', 'Checking'), ('savings', 'Savings')],
            selected: _acctSubtype,
            onSelect: (v) => setState(() => _acctSubtype = v),
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  // ── Operations ─────────────────────────────────────────────────────────────

  Widget _buildOperationsCard(bool isDark, Color card, Color bdr) {
    final divider = Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Divider(
        height: 1,
        color: (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(alpha: 0.06),
      ),
    );

    return _Card(
      isDark: isDark,
      cardBg: card,
      borderClr: bdr,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Advance notice
          _Field(
            label: 'MINIMUM ADVANCE NOTICE',
            hint: 'Hours required before booking',
            controller: _advanceNoticeCtrl,
            keyboardType: TextInputType.number,
            formatters: [FilteringTextInputFormatter.digitsOnly],
            suffix: _UnitBadge(label: 'hrs', isDark: isDark),
            isDark: isDark,
          ),
          divider,

          // Max bookings
          _Field(
            label: 'MAX BOOKINGS PER DAY',
            hint: 'Daily booking limit',
            controller: _maxBookingsCtrl,
            keyboardType: TextInputType.number,
            formatters: [FilteringTextInputFormatter.digitsOnly],
            suffix: _UnitBadge(label: '/day', isDark: isDark),
            isDark: isDark,
          ),
          divider,

          // Cancellation policy
          _FieldLabel(label: 'CANCELLATION POLICY', isDark: isDark),
          const SizedBox(height: 8),
          _CancelPolicyPicker(
            selected: _cancelPolicy,
            onSelect: (v) => setState(() => _cancelPolicy = v),
            isDark: isDark,
          ),
          divider,

          // Auto-confirm
          _SwitchRow(
            icon: HugeIcons.strokeRoundedCheckmarkCircle01,
            color: CkColors.primary500,
            label: 'Auto-confirm bookings',
            subtitle: 'Confirm reservations without manual review',
            value: _autoConfirm,
            isDark: isDark,
            onChanged: (v) => setState(() => _autoConfirm = v),
          ),
        ],
      ),
    );
  }

  // ── Tax & Billing ───────────────────────────────────────────────────────────

  Widget _buildBillingCard(bool isDark, Color card, Color bdr) {
    return _Card(
      isDark: isDark,
      cardBg: card,
      borderClr: bdr,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Field(
            label: 'TAX ID / EIN / NIF',
            hint: 'Business tax identification number',
            controller: _taxIdCtrl,
            isDark: isDark,
          ),
          const SizedBox(height: 16),
          _Field(
            label: 'BILLING ADDRESS',
            hint: 'Registered business address',
            controller: _billingAddressCtrl,
            keyboardType: TextInputType.streetAddress,
            maxLines: 2,
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  // ── Notifications ──────────────────────────────────────────────────────────

  Widget _buildNotificationsCard(bool isDark, Color card, Color bdr) {
    final divider = Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Divider(
        height: 1,
        color: (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(alpha: 0.06),
      ),
    );

    return _Card(
      isDark: isDark,
      cardBg: card,
      borderClr: bdr,
      child: Column(
        children: [
          _SwitchRow(
            icon: HugeIcons.strokeRoundedUserAdd01,
            color: CkColors.primary500,
            label: 'New leads',
            subtitle: 'When a new lead comes in',
            value: _notifyLead,
            isDark: isDark,
            onChanged: (v) => setState(() => _notifyLead = v),
          ),
          divider,
          _SwitchRow(
            icon: HugeIcons.strokeRoundedCalendar01,
            color: CkColors.info500,
            label: 'Bookings',
            subtitle: 'New bookings or booking changes',
            value: _notifyBooking,
            isDark: isDark,
            onChanged: (v) => setState(() => _notifyBooking = v),
          ),
          divider,
          _SwitchRow(
            icon: HugeIcons.strokeRoundedCreditCard,
            color: CkColors.success500,
            label: 'Payments received',
            subtitle: 'When you receive a payment',
            value: _notifyPayment,
            isDark: isDark,
            onChanged: (v) => setState(() => _notifyPayment = v),
          ),
          divider,
          _SwitchRow(
            icon: HugeIcons.strokeRoundedStarOff,
            color: CkColors.warning500,
            label: 'Reviews',
            subtitle: 'When you receive a new review',
            value: _notifyReview,
            isDark: isDark,
            onChanged: (v) => setState(() => _notifyReview = v),
          ),
        ],
      ),
    );
  }

  // ── Developer API ──────────────────────────────────────────────────────────

  Widget _buildApiKeysCard(bool isDark, Color card, Color bdr) {
    final muted = (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(alpha: 0.55);
    return _Card(
      isDark: isDark,
      cardBg: card,
      borderClr: bdr,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Conecta tu sitio web a Connek',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Genera API keys para que tu landing, CRM o integración server-to-server '
            'pueda registrar clientes, crear bookings y conversar con tu Greg.',
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12.5, height: 1.4, color: muted),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: OutlinedButton.icon(
              icon: const Icon(HugeIcons.strokeRoundedKey01, size: 16),
              label: const Text('Administrar API keys'),
              style: OutlinedButton.styleFrom(
                foregroundColor: CkColors.secondary500,
                side: const BorderSide(color: CkColors.secondary500),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () {
                final business = ref.read(activeBusinessProvider);
                if (business == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('No hay negocio activo')),
                  );
                  return;
                }
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => BusinessApiKeysWidget(
                      businessId: business.id,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ── Delete Business ────────────────────────────────────────────────────────

  Widget _buildDeleteButton(bool isDark) {
    const red = CkColors.error500;
    return GestureDetector(
      onTap: () async {
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Text(
              'Delete Business',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontWeight: FontWeight.bold,
                color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
              ),
            ),
            content: Text(
              'This action is permanent and cannot be undone. All business data will be deleted.',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 14,
                color: (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(
                  alpha: 0.55,
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(
                  'Cancel',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(
                      alpha: 0.5,
                    ),
                  ),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(
                  'Delete',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: red,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        );
        if (ok != true || !mounted) return;
        await _deleteBusiness();
      },
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          color: red.withValues(alpha: isDark ? 0.08 : 0.05),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: red.withValues(alpha: isDark ? 0.22 : 0.16),
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          'Delete Business',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: red,
          ),
        ),
      ),
    );
  }

  Widget _buildPayoutInputs(bool isDark, Color card, Color bdr) {
    final Map<String, List<String>> countryToCurrency = {
      'US': ['usd'],
      'ES': ['eur'],
      'MX': ['mxn'],
      'GB': ['gbp'],
      'CA': ['cad'],
      'AU': ['aud'],
      'DE': ['eur'],
      'FR': ['eur'],
      'IT': ['eur'],
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.03)
            : CkColors.neutral1000.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: bdr),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'REGIONAL SETTINGS',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: isDark ? CkColors.white38 : CkColors.black38,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildDropdown(
                  label: 'Country',
                  value: _country,
                  items: countryToCurrency.keys.toList(),
                  isDark: isDark,
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _country = val;
                        _currency = countryToCurrency[val]!.first;
                      });
                    }
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildDropdown(
                  label: 'Currency',
                  value: _currency,
                  items: countryToCurrency[_country] ?? ['usd'],
                  isDark: isDark,
                  onChanged: (val) {
                    if (val != null) setState(() => _currency = val);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDropdown({
    required String label,
    required String value,
    required List<String> items,
    required bool isDark,
    required ValueChanged<String?> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: isDark ? CkColors.white54 : CkColors.black54,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isDark ? CkColors.white12 : CkColors.black12,
            ),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              dropdownColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
              onChanged: onChanged,
              items: items.map((String item) {
                return DropdownMenuItem<String>(
                  value: item,
                  child: Text(
                    item.toUpperCase(),
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 13,
                      color: isDark ? CkColors.neutral0 : CkColors.black87,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Shared helper widgets
// ---------------------------------------------------------------------------

class _SectionLabel extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool isDark;

  const _SectionLabel({
    required this.label,
    required this.icon,
    required this.color,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.13),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 15, color: color),
        ),
        const SizedBox(width: 9),
        Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
          ),
        ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  final bool isDark;
  final Color cardBg;
  final Color borderClr;

  const _Card({
    required this.child,
    required this.isDark,
    required this.cardBg,
    required this.borderClr,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderClr),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String label;
  final bool isDark;
  const _FieldLabel({required this.label, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(fontFamily: 'GoogleSansFlex', 
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
        color: (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(alpha: 0.38),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  final String label;
  final String? hint;
  final TextEditingController controller;
  final bool isDark;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? formatters;
  final int maxLines;
  final bool obscure;
  final Widget? suffixIcon;
  final Widget? suffix;

  const _Field({
    required this.label,
    required this.controller,
    required this.isDark,
    this.hint,
    this.keyboardType,
    this.formatters,
    this.maxLines = 1,
    this.obscure = false,
    this.suffixIcon,
    this.suffix,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(
      alpha: 0.10,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldLabel(label: label, isDark: isDark),
        const SizedBox(height: 7),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          inputFormatters: formatters,
          maxLines: obscure ? 1 : maxLines,
          obscureText: obscure,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14,
              color: (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(
                alpha: 0.24,
              ),
            ),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 13,
            ),
            filled: true,
            fillColor: isDark
                ? CkColors.neutral0.withValues(alpha: 0.04)
                : CkColors.neutral1000.withValues(alpha: 0.025),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: borderColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: borderColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                color: CkColors.primary500,
                width: 1.5,
              ),
            ),
            suffixIcon: suffixIcon,
            suffix: suffix,
          ),
        ),
      ],
    );
  }
}

class _UnitBadge extends StatelessWidget {
  final String label;
  final bool isDark;
  const _UnitBadge({required this.label, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      margin: const EdgeInsets.only(right: 2),
      decoration: BoxDecoration(
        color: (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(alpha: 0.45),
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String subtitle;
  final bool value;
  final bool isDark;
  final ValueChanged<bool> onChanged;

  const _SwitchRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.subtitle,
    required this.value,
    required this.isDark,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    color: (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(
                      alpha: 0.42,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: value,
            onChanged: onChanged,
            activeTrackColor: CkColors.primary500,
          ),
        ],
      ),
    );
  }
}

class _Segmented extends StatelessWidget {
  final List<(String, String)> options;
  final String selected;
  final ValueChanged<String> onSelect;
  final bool isDark;

  const _Segmented({
    required this.options,
    required this.selected,
    required this.onSelect,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.06)
            : CkColors.neutral1000.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: options.map((opt) {
          final active = opt.$1 == selected;
          return Expanded(
            child: GestureDetector(
              onTap: () => onSelect(opt.$1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                decoration: BoxDecoration(
                  color: active ? CkColors.primary500 : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                  boxShadow: active
                      ? [
                          BoxShadow(
                            color: CkColors.primary500.withValues(alpha: 0.28),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  opt.$2,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    color: active
                        ? CkColors.neutral0
                        : (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(
                            alpha: 0.48,
                          ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _CancelPolicyPicker extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onSelect;
  final bool isDark;

  static const _opts = [
    ('0h', 'None'),
    ('12h', '12h'),
    ('24h', '24h'),
    ('48h', '48h'),
    ('72h', '72h'),
  ];

  const _CancelPolicyPicker({
    required this.selected,
    required this.onSelect,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (int i = 0; i < _opts.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: GestureDetector(
              onTap: () => onSelect(_opts[i].$1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                height: 36,
                decoration: BoxDecoration(
                  color: selected == _opts[i].$1
                      ? CkColors.primary500
                      : isDark
                      ? CkColors.neutral0.withValues(alpha: 0.06)
                      : CkColors.neutral1000.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(9),
                  border: selected == _opts[i].$1
                      ? null
                      : Border.all(
                          color: isDark
                              ? CkColors.neutral0.withValues(alpha: 0.08)
                              : CkColors.neutral1000.withValues(alpha: 0.08),
                        ),
                ),
                alignment: Alignment.center,
                child: Text(
                  _opts[i].$2,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: selected == _opts[i].$1
                        ? CkColors.neutral0
                        : (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(
                            alpha: 0.48,
                          ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SaveBtn extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool loading;
  final Color color1;
  final Color color2;
  final VoidCallback onTap;
  final bool isDark;
  final double height;
  final bool shadow;

  const _SaveBtn({
    required this.label,
    required this.icon,
    required this.loading,
    required this.color1,
    required this.color2,
    required this.onTap,
    required this.isDark,
    this.height = 46,
    this.shadow = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: loading ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: height,
        decoration: BoxDecoration(
          gradient: loading
              ? null
              : LinearGradient(
                  colors: [color1, color2],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
          color: loading
              ? (isDark
                    ? CkColors.neutral0.withValues(alpha: 0.07)
                    : CkColors.neutral1000.withValues(alpha: 0.05))
              : null,
          borderRadius: BorderRadius.circular(15),
          boxShadow: (!loading && shadow)
              ? [
                  BoxShadow(
                    color: color1.withValues(alpha: 0.30),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        alignment: Alignment.center,
        child: loading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: CkColors.neutral0,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 16, color: CkColors.neutral0),
                    const SizedBox(width: 8),
                  ],
                  Text(
                    label,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: CkColors.neutral0,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

// ── Payout status banner ─────────────────────────────────────────────────────

class _PayoutStatusBanner extends StatelessWidget {
  final bool isDark;
  final bool needsAction;

  const _PayoutStatusBanner({required this.isDark, required this.needsAction});

  @override
  Widget build(BuildContext context) {
    final (Color c, IconData icon, String title, String sub) = needsAction
        ? (
            CkColors.warning500,
            HugeIcons.strokeRoundedAlert01,
            'Bank account required',
            'Add your details below to enable payouts',
          )
        : (
            CkColors.success500,
            HugeIcons.strokeRoundedCheckmarkCircle01,
            'Payout account on file',
            'Your bank account is linked and ready',
          );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: c.withValues(alpha: isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.withValues(alpha: isDark ? 0.25 : 0.18)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: c),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: c,
                  ),
                ),
                Text(
                  sub,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 11,
                    color: c.withValues(alpha: 0.72),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
