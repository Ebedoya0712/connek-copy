import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:image_picker/image_picker.dart';

import '../providers/profile_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Sheet de edición de perfil de cliente.
/// Se abre desde profile_page.dart con `showModalBottomSheet`.
class EditClientProfileSheet extends ConsumerStatefulWidget {
  const EditClientProfileSheet({super.key});

  @override
  ConsumerState<EditClientProfileSheet> createState() =>
      _EditClientProfileSheetState();
}

class _EditClientProfileSheetState
    extends ConsumerState<EditClientProfileSheet> {
  final _firstNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _aboutCtrl = TextEditingController();
  final _dobCtrl = TextEditingController();

  final _picker = ImagePicker();
  bool _saving = false;
  bool _uploadingAvatar = false;
  bool _uploadingBanner = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(profileProvider).value;
    if (profile != null) {
      _firstNameCtrl.text = profile.firstName;
      _lastNameCtrl.text = profile.lastName;
      _phoneCtrl.text = profile.phone ?? '';
      _aboutCtrl.text = profile.aboutMe ?? '';
      _dobCtrl.text = profile.dob ?? '';
    }
  }

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _phoneCtrl.dispose();
    _aboutCtrl.dispose();
    _dobCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    final x = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1024,
    );
    if (x == null) return;
    setState(() => _uploadingAvatar = true);
    try {
      await ref.read(profileProvider.notifier).uploadAvatar(x);
    } catch (e) {
      if (mounted) setState(() => _error = 'No se pudo subir la foto: $e');
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<void> _pickBanner() async {
    final x = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
      maxWidth: 1920,
    );
    if (x == null) return;
    setState(() => _uploadingBanner = true);
    try {
      await ref.read(profileProvider.notifier).uploadBanner(x);
    } catch (e) {
      if (mounted) setState(() => _error = 'No se pudo subir el banner: $e');
    } finally {
      if (mounted) setState(() => _uploadingBanner = false);
    }
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final initial = DateTime.tryParse(_dobCtrl.text) ??
        DateTime(now.year - 25, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1920),
      lastDate: DateTime(now.year - 13, now.month, now.day),
      helpText: 'Selecciona tu fecha de nacimiento',
    );
    if (picked != null) {
      setState(() {
        _dobCtrl.text =
            '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      });
    }
  }

  Future<void> _save() async {
    final first = _firstNameCtrl.text.trim();
    if (first.isEmpty) {
      setState(() => _error = 'El nombre no puede estar vacío.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await ref.read(profileProvider.notifier).updateProfile(
            firstName: first,
            lastName: _lastNameCtrl.text.trim(),
            phone: _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
            aboutMe: _aboutCtrl.text.trim().isEmpty ? null : _aboutCtrl.text.trim(),
            dob: _dobCtrl.text.trim().isEmpty ? null : _dobCtrl.text.trim(),
          );

      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Perfil actualizado'),
          backgroundColor: CkColors.success500,
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'No se pudo guardar el perfil: $e');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final profile = ref.watch(profileProvider).value;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Drag handle
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark
                          ? CkColors.neutral0.withValues(alpha: 0.2)
                          : CkColors.black12,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Editar perfil',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: isDark
                              ? CkColors.white10
                              : CkColors.neutral1000.withValues(alpha: 0.07),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          HugeIcons.strokeRoundedCancel01,
                          size: 16,
                          color: isDark
                              ? CkColors.neutral0.withValues(alpha: 0.6)
                              : CkColors.neutral1000.withValues(alpha: 0.5),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),

                // Banner + Avatar
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    GestureDetector(
                      onTap: _uploadingBanner ? null : _pickBanner,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          height: 120,
                          width: double.infinity,
                          color: isDark
                              ? CkColors.neutral0.withValues(alpha: 0.05)
                              : CkColors.neutral1000.withValues(alpha: 0.04),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (profile?.bannerUrl != null)
                                CachedNetworkImage(
                                  imageUrl: profile!.bannerUrl!,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, __, ___) =>
                                      const SizedBox.shrink(),
                                ),
                              Container(
                                color: CkColors.neutral1000.withValues(alpha: 0.25),
                              ),
                              Center(
                                child: _uploadingBanner
                                    ? const CircularProgressIndicator(
                                        color: CkColors.neutral0,
                                        strokeWidth: 2.2,
                                      )
                                    : const Icon(
                                        HugeIcons.strokeRoundedCamera01,
                                        color: CkColors.neutral0,
                                        size: 26,
                                      ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 20,
                      bottom: -32,
                      child: GestureDetector(
                        onTap: _uploadingAvatar ? null : _pickAvatar,
                        child: Container(
                          width: 76,
                          height: 76,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isDark
                                  ? CkBnk.bnk1
                                  : CkColors.neutral0,
                              width: 4,
                            ),
                            color: isDark
                                ? CkColors.neutral0.withValues(alpha: 0.06)
                                : CkColors.neutral1000.withValues(alpha: 0.05),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (profile?.photoId != null)
                                CachedNetworkImage(
                                  imageUrl: profile!.photoId!,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, __, ___) =>
                                      const SizedBox.shrink(),
                                ),
                              Container(
                                color: CkColors.neutral1000.withValues(alpha: 0.3),
                              ),
                              Center(
                                child: _uploadingAvatar
                                    ? const CircularProgressIndicator(
                                        color: CkColors.neutral0,
                                        strokeWidth: 2,
                                      )
                                    : const Icon(
                                        HugeIcons.strokeRoundedCamera01,
                                        color: CkColors.neutral0,
                                        size: 22,
                                      ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 48),

                // First name
                _LabeledField(
                  label: 'NOMBRE',
                  controller: _firstNameCtrl,
                  hint: 'Tu nombre',
                  isDark: isDark,
                ),
                const SizedBox(height: 14),

                // Last name
                _LabeledField(
                  label: 'APELLIDO',
                  controller: _lastNameCtrl,
                  hint: 'Tu apellido',
                  isDark: isDark,
                ),
                const SizedBox(height: 14),

                // Phone
                _LabeledField(
                  label: 'TELÉFONO',
                  controller: _phoneCtrl,
                  hint: '+1 555 123 4567',
                  keyboardType: TextInputType.phone,
                  isDark: isDark,
                ),
                const SizedBox(height: 14),

                // DOB
                GestureDetector(
                  onTap: _pickDob,
                  child: AbsorbPointer(
                    child: _LabeledField(
                      label: 'FECHA DE NACIMIENTO',
                      controller: _dobCtrl,
                      hint: 'YYYY-MM-DD',
                      isDark: isDark,
                      suffix: HugeIcons.strokeRoundedCalendar01,
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // About
                _LabeledField(
                  label: 'SOBRE MÍ',
                  controller: _aboutCtrl,
                  hint: 'Cuéntale al mundo quién eres...',
                  maxLines: 4,
                  maxLength: 280,
                  isDark: isDark,
                ),

                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: CkColors.error500.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: CkColors.error500.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline,
                            color: CkColors.error500, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _error!,
                            style: const TextStyle(
                                color: CkColors.error500, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _saving ? null : _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: CkColors.primary500,
                      foregroundColor: CkColors.neutral0,
                      disabledBackgroundColor:
                          CkColors.primary500.withValues(alpha: 0.5),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 0,
                    ),
                    child: _saving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: CkColors.neutral0,
                            ),
                          )
                        : Text(
                            'Guardar cambios',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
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

class _LabeledField extends StatelessWidget {
  final String label;
  final String hint;
  final TextEditingController controller;
  final bool isDark;
  final TextInputType? keyboardType;
  final int maxLines;
  final int? maxLength;
  final IconData? suffix;

  const _LabeledField({
    required this.label,
    required this.hint,
    required this.controller,
    required this.isDark,
    this.keyboardType,
    this.maxLines = 1,
    this.maxLength,
    this.suffix,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.9,
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.45)
                : CkColors.neutral1000.withValues(alpha: 0.4),
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          maxLines: maxLines,
          maxLength: maxLength,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 14,
            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14,
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.32)
                  : CkColors.neutral1000.withValues(alpha: 0.3),
            ),
            filled: true,
            fillColor: isDark
                ? CkColors.neutral0.withValues(alpha: 0.05)
                : CkColors.neutral1000.withValues(alpha: 0.03),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
            suffixIcon: suffix == null
                ? null
                : Icon(
                    suffix,
                    size: 18,
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.5)
                        : CkColors.black45,
                  ),
            counterText: '',
          ),
        ),
      ],
    );
  }
}
