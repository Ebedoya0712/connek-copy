import 'dart:io';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:image_picker/image_picker.dart';

import '../providers/business_verification_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';
import 'package:connek_frontend/core/ui/animations/animations.dart';

// ---------------------------------------------------------------------------
// Page
// ---------------------------------------------------------------------------

class BusinessVerificationPage extends ConsumerStatefulWidget {
  const BusinessVerificationPage({super.key});

  @override
  ConsumerState<BusinessVerificationPage> createState() =>
      _BusinessVerificationPageState();
}

class _BusinessVerificationPageState
    extends ConsumerState<BusinessVerificationPage> {
  XFile? _idFront;
  XFile? _idBack;
  XFile? _addressFront;
  XFile? _addressBack;
  XFile? _companyFront;
  XFile? _companyRegistration;
  bool _isSubmitting = false;

  final _picker = ImagePicker();

  Future<void> _pickImage(void Function(XFile?) setter) async {
    final source = await _showSourceSheet();
    if (source == null || !mounted) return;
    final file = await _picker.pickImage(source: source, imageQuality: 85);
    if (file != null && mounted) {
      setState(() => setter(file));
    }
  }

  Future<ImageSource?> _showSourceSheet() {
    return showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          _SourceSheet(isDark: Theme.of(context).brightness == Brightness.dark),
    );
  }

  bool get _hasAnyFile =>
      _idFront != null ||
      _idBack != null ||
      _addressFront != null ||
      _addressBack != null ||
      _companyFront != null ||
      _companyRegistration != null;

  Future<void> _submit() async {
    if (_isSubmitting || !_hasAnyFile) return;
    setState(() => _isSubmitting = true);
    try {
      final result = await ref
          .read(businessVerificationProvider.notifier)
          .submitDocuments(
            idFront: _idFront,
            idBack: _idBack,
            addressFront: _addressFront,
            addressBack: _addressBack,
            companyFront: _companyFront,
            companyRegistration: _companyRegistration,
          );
      if (!mounted) return;
      final success = result['success'] == true;
      _showSnack(
        success
            ? 'Documents submitted for review'
            : (result['message']?.toString() ?? 'Submission failed'),
        success ? CkColors.success500 : CkColors.error500,
      );
      if (success) {
        setState(() {
          _idFront = null;
          _idBack = null;
          _addressFront = null;
          _addressBack = null;
          _companyFront = null;
          _companyRegistration = null;
        });
        await ref.read(businessVerificationProvider.notifier).refresh();
      }
    } catch (e) {
      if (mounted) _showSnack('Error: $e', CkColors.error500);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showSnack(String msg, Color color) {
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final verAsync = ref.watch(businessVerificationProvider);

    return Scaffold(
      backgroundColor: isDark
          ? CkBnk.bnk1
          : CkColors.neutral100,
      body: verAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) =>
            _buildEmpty('Could not load verification status.\n$e', isDark),
        data: (data) => data == null
            ? _buildEmpty('No verification data available', isDark)
            : _buildBody(data, isDark),
      ),
    );
  }

  Widget _buildEmpty(String msg, bool isDark) {
    final muted = (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(
      alpha: 0.35,
    );
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(HugeIcons.strokeRoundedShield01, size: 56, color: muted),
              const SizedBox(height: 16),
              Text(
                msg,
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: muted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BusinessVerificationData data, bool isDark) {
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final borderClr = isDark
        ? CkColors.neutral0.withValues(alpha: 0.07)
        : CkColors.neutral1000.withValues(alpha: 0.06);

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: CkPageEntry(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 175),

          // Status banner
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _buildStatusBanner(data, isDark),
          ),
          const SizedBox(height: 16),

          // Capabilities
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _buildCapabilitiesCard(data, isDark, cardBg, borderClr),
          ),
          const SizedBox(height: 16),

          // Requirements
          if (data.needsAction || data.pendingVerification.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _buildRequirementsCard(data, isDark, cardBg, borderClr),
            ),
            const SizedBox(height: 16),
          ],

          // Errors
          if (data.errors.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _buildErrorsCard(data, isDark, cardBg, borderClr),
            ),
            const SizedBox(height: 16),
          ],

          // Document upload (only if not fully verified)
          if (!data.isVerified) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
              child: Text(
                'Upload Documents',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Text(
                'Provide clear photos of the required documents to complete your Stripe verification.',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 13,
                  color: (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(
                    alpha: 0.5,
                  ),
                ),
              ),
            ),
            ..._buildDocumentWidgets(data, isDark, cardBg, borderClr),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _buildSubmitButton(isDark),
            ),
          ],

          const SizedBox(height: 56),
        ],
      ),
      ),
    );
  }

  // ── Status Banner ──────────────────────────────────────────────────────────

  Widget _buildStatusBanner(BusinessVerificationData data, bool isDark) {
    final (
      Color c1,
      Color c2,
      IconData icon,
      String title,
      String sub,
    ) = data.isVerified
        ? (
            CkColors.success600,
            CkColors.success500,
            HugeIcons.strokeRoundedCheckmarkBadge01,
            'Verified',
            'Your business is fully verified',
          )
        : data.isPending
        ? (
            CkColors.info700,
            CkColors.info500,
            HugeIcons.strokeRoundedHourglass,
            'Pending Review',
            'Verification is being processed',
          )
        : data.needsAction
        ? (
            CkColors.warning700,
            CkColors.warning500,
            HugeIcons.strokeRoundedAlert01,
            'Action Required',
            'Submit documents to complete verification',
          )
        : (
            CkColors.neutral600,
            CkColors.neutral400,
            HugeIcons.strokeRoundedShield01,
            'Not Verified',
            'Complete verification to accept payments',
          );

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            c1.withValues(alpha: isDark ? 0.22 : 0.10),
            c2.withValues(alpha: isDark ? 0.10 : 0.05),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c1.withValues(alpha: isDark ? 0.28 : 0.18)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: c1.withValues(alpha: 0.18),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: c2, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: c2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  sub,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13,
                    color: c2.withValues(alpha: 0.75),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _StatusChip(
                      label: data.isIndividual ? 'Individual' : 'Company',
                      icon: data.isIndividual
                          ? HugeIcons.strokeRoundedUser
                          : HugeIcons.strokeRoundedBuilding01,
                      color: CkColors.primary500,
                    ),
                    _StatusChip(
                      label: data.chargesEnabled
                          ? 'Charges enabled'
                          : 'Charges disabled',
                      icon: data.chargesEnabled
                          ? HugeIcons.strokeRoundedCheckmarkCircle01
                          : HugeIcons.strokeRoundedCancel01,
                      color: data.chargesEnabled
                          ? CkColors.success500
                          : CkColors.error500,
                    ),
                    _StatusChip(
                      label: data.payoutsEnabled
                          ? 'Payouts enabled'
                          : 'Payouts disabled',
                      icon: data.payoutsEnabled
                          ? HugeIcons.strokeRoundedCreditCard
                          : HugeIcons.strokeRoundedPauseCircle,
                      color: data.payoutsEnabled
                          ? CkColors.success500
                          : CkColors.warning500,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Capabilities ───────────────────────────────────────────────────────────

  Widget _buildCapabilitiesCard(
    BusinessVerificationData data,
    bool isDark,
    Color cardBg,
    Color borderClr,
  ) {
    return _Card(
      isDark: isDark,
      cardBg: cardBg,
      borderClr: borderClr,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(label: 'Payment Capabilities', isDark: isDark),
          const SizedBox(height: 14),
          ...data.capabilities.entries.map(
            (e) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _CapabilityRow(
                capKey: e.key,
                status: e.value,
                isDark: isDark,
              ),
            ),
          ),
          if (data.capabilities.isEmpty)
            Text(
              'No capability data available.',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                color: (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(
                  alpha: 0.4,
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── Requirements ───────────────────────────────────────────────────────────

  Widget _buildRequirementsCard(
    BusinessVerificationData data,
    bool isDark,
    Color cardBg,
    Color borderClr,
  ) {
    final due = {...data.currentlyDue, ...data.pastDue}.toList();

    return _Card(
      isDark: isDark,
      cardBg: cardBg,
      borderClr: const Color(
        0xFFF59E0B,
      ).withValues(alpha: isDark ? 0.30 : 0.22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(
            label: 'Requirements',
            isDark: isDark,
            color: CkColors.warning500,
          ),
          const SizedBox(height: 14),
          ...due.map(
            (req) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _RequirementItem(
                requirement: req,
                isPastDue: data.pastDue.contains(req),
                isDark: isDark,
              ),
            ),
          ),
          if (data.pendingVerification.isNotEmpty)
            ...data.pendingVerification.map(
              (req) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _RequirementItem(
                  requirement: req,
                  isPending: true,
                  isDark: isDark,
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── Errors ─────────────────────────────────────────────────────────────────

  Widget _buildErrorsCard(
    BusinessVerificationData data,
    bool isDark,
    Color cardBg,
    Color borderClr,
  ) {
    return _Card(
      isDark: isDark,
      cardBg: cardBg,
      borderClr: const Color(
        0xFFEF4444,
      ).withValues(alpha: isDark ? 0.30 : 0.22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(
            label: 'Verification Issues',
            isDark: isDark,
            color: CkColors.error500,
          ),
          const SizedBox(height: 14),
          ...data.errors.map(
            (err) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _ErrorItem(error: err, isDark: isDark),
            ),
          ),
        ],
      ),
    );
  }

  // ── Document Upload Widgets ────────────────────────────────────────────────

  List<Widget> _buildDocumentWidgets(
    BusinessVerificationData data,
    bool isDark,
    Color cardBg,
    Color borderClr,
  ) {
    final widgets = <Widget>[];

    if (data.isIndividual) {
      // ID Document
      widgets.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _DocumentUploadCard(
            title: 'Government-Issued ID',
            subtitle:
                'Passport, driver\'s license, or national ID. Must show full name and date of birth.',
            icon: HugeIcons.strokeRoundedIdentityCard,
            frontFile: _idFront,
            backFile: _idBack,
            frontLabel: 'Front side',
            backLabel: 'Back side',
            onPickFront: () => _pickImage((f) => _idFront = f),
            onPickBack: () => _pickImage((f) => _idBack = f),
            onClearFront: () => setState(() => _idFront = null),
            onClearBack: () => setState(() => _idBack = null),
            isHighlighted: data.needsIdDocument,
            isDark: isDark,
            cardBg: cardBg,
            borderClr: borderClr,
          ),
        ),
      );
      widgets.add(const SizedBox(height: 12));

      // Address Document
      widgets.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _DocumentUploadCard(
            title: 'Address Verification',
            subtitle:
                'Utility bill, bank statement, or official letter. Must be less than 3 months old.',
            icon: HugeIcons.strokeRoundedHome01,
            frontFile: _addressFront,
            backFile: _addressBack,
            frontLabel: 'Document front',
            backLabel: 'Back (optional)',
            onPickFront: () => _pickImage((f) => _addressFront = f),
            onPickBack: () => _pickImage((f) => _addressBack = f),
            onClearFront: () => setState(() => _addressFront = null),
            onClearBack: () => setState(() => _addressBack = null),
            isHighlighted: data.needsAddressDocument,
            isDark: isDark,
            cardBg: cardBg,
            borderClr: borderClr,
          ),
        ),
      );
      widgets.add(const SizedBox(height: 12));

      // Liveness check info
      if (data.needsLiveness) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _InfoCard(
              title: 'Identity Liveness Check',
              body:
                  'A quick selfie verification will be prompted after your documents are reviewed. This step is handled automatically by Stripe.',
              icon: HugeIcons.strokeRoundedUser,
              color: CkColors.info500,
              isDark: isDark,
              cardBg: cardBg,
              borderClr: borderClr,
            ),
          ),
        );
        widgets.add(const SizedBox(height: 12));
      }
    } else {
      // Company document
      widgets.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _DocumentUploadCard(
            title: 'Company Verification Document',
            subtitle:
                'Official document showing your company name and registered address.',
            icon: HugeIcons.strokeRoundedBuilding03,
            frontFile: _companyFront,
            backFile: null,
            frontLabel: 'Document',
            backLabel: '',
            onPickFront: () => _pickImage((f) => _companyFront = f),
            onPickBack: null,
            onClearFront: () => setState(() => _companyFront = null),
            onClearBack: null,
            isHighlighted: data.needsCompanyDocument,
            isDark: isDark,
            cardBg: cardBg,
            borderClr: borderClr,
          ),
        ),
      );
      widgets.add(const SizedBox(height: 12));

      if (data.needsCompanyRegistration) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _DocumentUploadCard(
              title: 'Company Registration',
              subtitle:
                  'Certificate of incorporation or official company registration document.',
              icon: HugeIcons.strokeRoundedFile01,
              frontFile: _companyRegistration,
              backFile: null,
              frontLabel: 'Registration document',
              backLabel: '',
              onPickFront: () => _pickImage((f) => _companyRegistration = f),
              onPickBack: null,
              onClearFront: () => setState(() => _companyRegistration = null),
              onClearBack: null,
              isHighlighted: true,
              isDark: isDark,
              cardBg: cardBg,
              borderClr: borderClr,
            ),
          ),
        );
        widgets.add(const SizedBox(height: 12));
      }
    }

    // External account info
    if (data.needsExternalAccount) {
      widgets.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _InfoCard(
            title: 'Bank Account Required',
            body:
                'Add a bank account to receive payouts. Go to Business Settings → Payments to link your account.',
            icon: HugeIcons.strokeRoundedBank,
            color: CkColors.secondary500,
            isDark: isDark,
            cardBg: cardBg,
            borderClr: borderClr,
          ),
        ),
      );
      widgets.add(const SizedBox(height: 12));
    }

    return widgets;
  }

  // ── Submit Button ──────────────────────────────────────────────────────────

  Widget _buildSubmitButton(bool isDark) {
    final canSubmit = _hasAnyFile && !_isSubmitting;
    return GestureDetector(
      onTap: canSubmit ? _submit : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 52,
        decoration: BoxDecoration(
          gradient: canSubmit
              ? const LinearGradient(
                  colors: [CkColors.primary500, CkColors.primary700],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                )
              : null,
          color: canSubmit
              ? null
              : (isDark
                    ? CkColors.neutral0.withValues(alpha: 0.07)
                    : CkColors.neutral1000.withValues(alpha: 0.06)),
          borderRadius: BorderRadius.circular(16),
        ),
        alignment: Alignment.center,
        child: _isSubmitting
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: CkColors.neutral0,
                ),
              )
            : Text(
                'Submit Documents',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: canSubmit
                      ? CkColors.neutral0
                      : (isDark
                            ? CkColors.neutral0.withValues(alpha: 0.28)
                            : CkColors.neutral1000.withValues(alpha: 0.28)),
                ),
              ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Helper Widgets
// ---------------------------------------------------------------------------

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
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderClr),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String label;
  final bool isDark;
  final Color? color;

  const _SectionTitle({required this.label, required this.isDark, this.color});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(fontFamily: 'GoogleSansFlex', 
        fontSize: 15,
        fontWeight: FontWeight.bold,
        color: color ?? (isDark ? CkColors.neutral0 : CkColors.neutral1000),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;

  const _StatusChip({
    required this.label,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _CapabilityRow extends StatelessWidget {
  final String capKey;
  final String status;
  final bool isDark;

  const _CapabilityRow({
    required this.capKey,
    required this.status,
    required this.isDark,
  });

  String get _label {
    switch (capKey) {
      case 'card_payments':
        return 'Card Payments';
      case 'transfers':
        return 'Transfers';
      case 'sepa_debit_payments':
        return 'SEPA Debit';
      case 'ideal_payments':
        return 'iDEAL';
      default:
        return capKey
            .split('_')
            .map(
              (w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1)}',
            )
            .join(' ');
    }
  }

  @override
  Widget build(BuildContext context) {
    final (Color color, IconData icon) = status == 'active'
        ? (CkColors.success500, HugeIcons.strokeRoundedCheckmarkCircle01)
        : status == 'pending'
        ? (CkColors.info500, HugeIcons.strokeRoundedHourglass)
        : (CkColors.error500, HugeIcons.strokeRoundedCancel01);

    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            _label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            status[0].toUpperCase() + status.substring(1),
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

class _RequirementItem extends StatelessWidget {
  final String requirement;
  final bool isPastDue;
  final bool isPending;
  final bool isDark;

  const _RequirementItem({
    required this.requirement,
    this.isPastDue = false,
    this.isPending = false,
    required this.isDark,
  });

  String get _label {
    switch (requirement) {
      case 'external_account':
        return 'Bank account';
      case 'individual.verification.document':
        return 'Government-issued ID';
      case 'individual.verification.additional_document':
        return 'Address verification document';
      case 'individual.verification.proof_of_liveness':
        return 'Identity liveness check';
      case 'company.verification.document':
        return 'Company verification document';
      case 'company.verification.proof_of_registration':
        return 'Company registration document';
      case 'tos_acceptance.date':
        return 'Terms of service acceptance';
      default:
        final parts = requirement.split('.');
        final last = parts.last.replaceAll('_', ' ');
        return last.isEmpty
            ? requirement
            : '${last[0].toUpperCase()}${last.substring(1)}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final (Color color, IconData icon) = isPending
        ? (CkColors.info500, HugeIcons.strokeRoundedHourglass)
        : isPastDue
        ? (CkColors.error500, HugeIcons.strokeRoundedAlert01)
        : (CkColors.warning500, HugeIcons.strokeRoundedAlert01);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 16, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            _label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14,
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.85)
                  : CkColors.neutral1000.withValues(alpha: 0.75),
            ),
          ),
        ),
        if (isPastDue)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: CkColors.error500.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'Past due',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: CkColors.error500,
              ),
            ),
          ),
        if (isPending)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: CkColors.info500.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'Pending',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: CkColors.info500,
              ),
            ),
          ),
      ],
    );
  }
}

class _ErrorItem extends StatelessWidget {
  final StripeError error;
  final bool isDark;

  const _ErrorItem({required this.error, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: CkColors.error500.withValues(alpha: isDark ? 0.10 : 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: CkColors.error500.withValues(alpha: 0.20),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            error.reason,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.9)
                  : CkColors.neutral1000.withValues(alpha: 0.8),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            error.code.replaceAll('_', ' '),
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 11,
              color: CkColors.error500.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final String title;
  final String body;
  final IconData icon;
  final Color color;
  final bool isDark;
  final Color cardBg;
  final Color borderClr;

  const _InfoCard({
    required this.title,
    required this.body,
    required this.icon,
    required this.color,
    required this.isDark,
    required this.cardBg,
    required this.borderClr,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: color.withValues(alpha: isDark ? 0.25 : 0.18),
        ),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    color: (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(
                      alpha: 0.55,
                    ),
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

// ---------------------------------------------------------------------------
// Document Upload Card
// ---------------------------------------------------------------------------

class _DocumentUploadCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final XFile? frontFile;
  final XFile? backFile;
  final String frontLabel;
  final String backLabel;
  final VoidCallback onPickFront;
  final VoidCallback? onPickBack;
  final VoidCallback onClearFront;
  final VoidCallback? onClearBack;
  final bool isHighlighted;
  final bool isDark;
  final Color cardBg;
  final Color borderClr;

  const _DocumentUploadCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.frontFile,
    required this.backFile,
    required this.frontLabel,
    required this.backLabel,
    required this.onPickFront,
    required this.onPickBack,
    required this.onClearFront,
    required this.onClearBack,
    required this.isHighlighted,
    required this.isDark,
    required this.cardBg,
    required this.borderClr,
  });

  @override
  Widget build(BuildContext context) {
    final accentColor = isHighlighted
        ? CkColors.warning500
        : CkColors.primary500;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isHighlighted
              ? CkColors.warning500.withValues(alpha: isDark ? 0.35 : 0.25)
              : borderClr,
        ),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 18, color: accentColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 11,
                        color: (isDark ? CkColors.neutral0 : CkColors.neutral1000)
                            .withValues(alpha: 0.45),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // Upload slots
          Row(
            children: [
              Expanded(
                child: _UploadSlot(
                  label: frontLabel,
                  file: frontFile,
                  onPick: onPickFront,
                  onClear: onClearFront,
                  isDark: isDark,
                ),
              ),
              if (onPickBack != null && backLabel.isNotEmpty) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: _UploadSlot(
                    label: backLabel,
                    file: backFile,
                    onPick: onPickBack!,
                    onClear: onClearBack,
                    isDark: isDark,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _UploadSlot extends StatelessWidget {
  final String label;
  final XFile? file;
  final VoidCallback onPick;
  final VoidCallback? onClear;
  final bool isDark;

  const _UploadSlot({
    required this.label,
    required this.file,
    required this.onPick,
    required this.onClear,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = isDark
        ? CkColors.white12
        : CkColors.neutral1000.withValues(alpha: 0.10);
    final muted = (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(alpha: 0.4);

    if (file != null) {
      return Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.file(
              File(file!.path),
              height: 100,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, err, stack) => Container(
                height: 100,
                decoration: BoxDecoration(
                  color: CkColors.primary500.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  HugeIcons.strokeRoundedImage01,
                  color: CkColors.primary500,
                  size: 28,
                ),
              ),
            ),
          ),
          // Clear button
          if (onClear != null)
            Positioned(
              top: 6,
              right: 6,
              child: GestureDetector(
                onTap: onClear,
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: CkColors.neutral1000.withValues(alpha: 0.6),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    HugeIcons.strokeRoundedCancel01,
                    color: CkColors.neutral0,
                    size: 14,
                  ),
                ),
              ),
            ),
          // Label overlay
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    CkColors.neutral1000.withValues(alpha: 0.55),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(10),
                ),
              ),
              child: Text(
                label,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: CkColors.neutral0,
                ),
              ),
            ),
          ),
        ],
      );
    }

    return GestureDetector(
      onTap: onPick,
      child: Container(
        height: 100,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: borderColor, width: 1.5),
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.03)
              : CkColors.neutral1000.withValues(alpha: 0.02),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(HugeIcons.strokeRoundedImageAdd01, size: 26, color: muted),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Source Sheet (gallery / camera picker)
// ---------------------------------------------------------------------------

class _SourceSheet extends StatelessWidget {
  final bool isDark;

  const _SourceSheet({required this.isDark});

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 4,
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(
              color: CkColors.neutral500.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          _SheetTile(
            icon: HugeIcons.strokeRoundedImageAdd01,
            label: 'Photo Library',
            isDark: isDark,
            onTap: () => Navigator.pop(context, ImageSource.gallery),
          ),
          const SizedBox(height: 8),
          _SheetTile(
            icon: HugeIcons.strokeRoundedCamera01,
            label: 'Take Photo',
            isDark: isDark,
            onTap: () => Navigator.pop(context, ImageSource.camera),
          ),
        ],
      ),
    );
  }
}

class _SheetTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isDark;
  final VoidCallback onTap;

  const _SheetTile({
    required this.icon,
    required this.label,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.06)
              : CkColors.neutral1000.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(icon, size: 22, color: isDark ? CkColors.neutral0 : CkColors.neutral1000),
            const SizedBox(width: 14),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
