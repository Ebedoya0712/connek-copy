import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/app_dialog.dart';

import '../providers/office_provider.dart';
import '../providers/office_staff_provider.dart';
import '../services/office_staff_service.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class AddStaffSheet extends ConsumerStatefulWidget {
  const AddStaffSheet({super.key});

  @override
  ConsumerState<AddStaffSheet> createState() => _AddStaffSheetState();
}

class _AddStaffSheetState extends ConsumerState<AddStaffSheet> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _roleCtrl = TextEditingController();
  bool _submitting = false;
  String? _emailError;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _roleCtrl.dispose();
    super.dispose();
  }

  bool _isValidEmail(String email) {
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim();

    if (name.isEmpty) return;

    if (email.isEmpty || !_isValidEmail(email)) {
      setState(() => _emailError = 'Enter a valid email address');
      return;
    }
    setState(() => _emailError = null);

    final businessId = ref.read(officeBusinessIdProvider);
    if (businessId == null) return;

    setState(() => _submitting = true);

    final res = await ref.read(officeStaffServiceProvider).createStaff(
          businessId: businessId,
          name: name,
          email: email,
          role: _roleCtrl.text.trim().isEmpty ? null : _roleCtrl.text.trim(),
        );

    if (!mounted) return;
    setState(() => _submitting = false);

    final success = res['success'] == true;

    if (success) {
      ref.invalidate(officeStaffProvider);
      Navigator.of(context).pop();
      showAppDialog(
        context: context,
        title: 'Staff Added',
        description: '$name has been added to your team.',
        icon: HugeIcons.strokeRoundedUserAdd01,
      );
    } else {
      final error = res['error']?.toString() ?? 'Something went wrong.';
      showAppDialog(
        context: context,
        title: 'Error',
        description: error,
        icon: HugeIcons.strokeRoundedAlert01,
        destructive: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = AppColors.scaffold(context);
    final textColor = AppColors.primary(context);
    final mutedColor = AppColors.muted(context);

    return Scaffold(
      backgroundColor: bgColor,
      body: Column(
        children: [
          // ── Header ──
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: isDark
                          ? CkColors.neutral0.withValues(alpha: 0.06)
                          : CkColors.neutral1000.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      HugeIcons.strokeRoundedCancel01,
                      size: 20,
                      color: mutedColor,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Text(
                  'Add Staff',
                  style: TextStyle(
                    fontSize: AppTypography.textLg,
                    fontWeight: AppTypography.semibold,
                    color: textColor,
                  ),
                ),
              ],
            ),
          ),

          // ── Form ──
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Name
                  _FieldLabel(label: 'Name *', isDark: isDark),
                  const SizedBox(height: 8),
                  _StyledTextField(
                    controller: _nameCtrl,
                    hint: 'Full name',
                    isDark: isDark,
                  ),

                  const SizedBox(height: 20),

                  // Email
                  _FieldLabel(label: 'Email *', isDark: isDark),
                  const SizedBox(height: 8),
                  _StyledTextField(
                    controller: _emailCtrl,
                    hint: 'staff@example.com',
                    isDark: isDark,
                    keyboardType: TextInputType.emailAddress,
                    errorText: _emailError,
                  ),

                  const SizedBox(height: 20),

                  // Role (optional)
                  _FieldLabel(label: 'Role', isDark: isDark),
                  const SizedBox(height: 8),
                  _StyledTextField(
                    controller: _roleCtrl,
                    hint: 'e.g. Technician (optional)',
                    isDark: isDark,
                  ),

                  const SizedBox(height: 32),

                  // ── Submit ──
                  GestureDetector(
                    onTap: _submitting ? null : _submit,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: double.infinity,
                      height: 52,
                      decoration: BoxDecoration(
                        gradient: _submitting
                            ? null
                            : const LinearGradient(
                                colors: [CkColors.primary500, CkColors.primary700],
                              ),
                        color: _submitting
                            ? (isDark
                                ? CkColors.neutral0.withValues(alpha: 0.1)
                                : CkColors.neutral1000.withValues(alpha: 0.08))
                            : null,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: _submitting
                            ? []
                            : [
                                BoxShadow(
                                  color: CkColors.primary500
                                      .withValues(alpha: 0.3),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (_submitting)
                            SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: mutedColor,
                              ),
                            )
                          else ...[
                            const Icon(
                              HugeIcons.strokeRoundedUserAdd01,
                              size: 18,
                              color: CkColors.neutral0,
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              'Add Staff',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: CkColors.neutral0,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── HELPERS ────────────────────────────────────────────────────────────────

class _FieldLabel extends StatelessWidget {
  final String label;
  final bool isDark;
  const _FieldLabel({required this.label, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: isDark ? CkColors.white70 : CkColors.black87,
      ),
    );
  }
}

class _StyledTextField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final bool isDark;
  final TextInputType keyboardType;
  final String? errorText;

  const _StyledTextField({
    required this.controller,
    required this.hint,
    required this.isDark,
    this.keyboardType = TextInputType.text,
    this.errorText,
  });

  @override
  Widget build(BuildContext context) {
    final hasError = errorText != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: BoxDecoration(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.06)
                : CkColors.neutral1000.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: hasError
                  ? CkColors.error500
                  : isDark
                      ? CkColors.neutral0.withValues(alpha: 0.08)
                      : CkColors.neutral1000.withValues(alpha: 0.07),
            ),
          ),
          child: TextField(
            controller: controller,
            keyboardType: keyboardType,
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(fontSize: 13, color: CkColors.neutral500),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 13,
              ),
            ),
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: 4),
          Text(
            errorText!,
            style: const TextStyle(fontSize: 11, color: CkColors.error500),
          ),
        ],
      ],
    );
  }
}
