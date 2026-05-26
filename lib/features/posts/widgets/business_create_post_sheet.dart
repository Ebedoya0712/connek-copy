import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:image_picker/image_picker.dart';

import '../models/post_model.dart';
import '../providers/posts_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Sheet de creación / edición de un post para el negocio actual.
/// - Si [existing] es null → crea uno nuevo
/// - Si [existing] viene → edita ese post (sólo caption, tipo, media)
class BusinessCreatePostSheet extends ConsumerStatefulWidget {
  final Post? existing;
  const BusinessCreatePostSheet({super.key, this.existing});

  @override
  ConsumerState<BusinessCreatePostSheet> createState() =>
      _BusinessCreatePostSheetState();
}

class _BusinessCreatePostSheetState
    extends ConsumerState<BusinessCreatePostSheet> {
  final _picker = ImagePicker();
  final _captionCtrl = TextEditingController();

  PostType _type = PostType.post;
  Uint8List? _imageBytes;
  String? _imageName;
  Uint8List? _videoBytes;
  String? _videoName;
  String? _existingImageUrl;
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _captionCtrl.text = e.caption;
      _type = e.postType;
      _existingImageUrl = e.imageUrl;
    }
  }

  @override
  void dispose() {
    _captionCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final x = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1920,
    );
    if (x == null) return;
    final bytes = await x.readAsBytes();
    if (!mounted) return;
    setState(() {
      _imageBytes = bytes;
      _imageName = x.name;
      _videoBytes = null;
      _videoName = null;
    });
  }

  Future<void> _pickVideo() async {
    final x = await _picker.pickVideo(
      source: ImageSource.gallery,
      maxDuration: const Duration(minutes: 3),
    );
    if (x == null) return;
    final bytes = await x.readAsBytes();
    if (!mounted) return;
    setState(() {
      _videoBytes = bytes;
      _videoName = x.name;
      _imageBytes = null;
      _imageName = null;
      _existingImageUrl = null;
    });
  }

  Future<void> _save() async {
    final caption = _captionCtrl.text.trim();
    if (caption.isEmpty) {
      setState(() => _error = 'Escribe una descripción para tu publicación.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final notifier = ref.read(myBusinessPostsProvider.notifier);

    bool ok = false;
    if (_isEdit) {
      ok = await notifier.updatePost(
        widget.existing!.id,
        caption: caption,
        postType: _type,
      );
    } else {
      final post = await notifier.createPost(
        caption: caption,
        postType: _type,
        imageBytes: _imageBytes,
        imageFileName: _imageName,
        videoBytes: _videoBytes,
        videoFileName: _videoName,
      );
      ok = post != null;
    }

    if (!mounted) return;
    setState(() => _saving = false);

    if (ok) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isEdit ? 'Publicación actualizada' : 'Publicación creada'),
          backgroundColor: CkColors.success500,
        ),
      );
    } else {
      setState(() => _error = 'No se pudo guardar la publicación. Intenta de nuevo.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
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

                // Header
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _isEdit ? 'Editar publicación' : 'Nueva publicación',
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

                // Tipo
                Text(
                  'TIPO',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.45)
                        : CkColors.neutral1000.withValues(alpha: 0.4),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: PostType.values.map((t) {
                    final selected = _type == t;
                    return GestureDetector(
                      onTap: () => setState(() => _type = t),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 9),
                        decoration: BoxDecoration(
                          gradient: selected
                              ? const LinearGradient(
                                  colors: [CkColors.primary500, CkColors.primary700])
                              : null,
                          color: selected
                              ? null
                              : isDark
                                  ? CkColors.neutral0.withValues(alpha: 0.06)
                                  : CkColors.neutral1000.withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: selected
                                ? Colors.transparent
                                : isDark
                                    ? CkColors.white10
                                    : CkColors.neutral1000.withValues(alpha: 0.08),
                            width: 0.8,
                          ),
                        ),
                        child: Text(
                          t.label,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: selected
                                ? CkColors.neutral0
                                : isDark
                                    ? CkColors.neutral0.withValues(alpha: 0.78)
                                    : CkColors.neutral1000.withValues(alpha: 0.7),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 22),

                // Caption
                Text(
                  'DESCRIPCIÓN',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.45)
                        : CkColors.neutral1000.withValues(alpha: 0.4),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _captionCtrl,
                  maxLines: 5,
                  maxLength: 500,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 14,
                    color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Cuenta algo interesante sobre tu negocio...',
                    hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 14,
                      color: isDark
                          ? CkColors.neutral0.withValues(alpha: 0.35)
                          : CkColors.neutral1000.withValues(alpha: 0.32),
                    ),
                    filled: true,
                    fillColor: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.05)
                        : CkColors.neutral1000.withValues(alpha: 0.03),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Media (sólo en creación)
                if (!_isEdit) ...[
                  Text(
                    'MEDIA',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.9,
                      color: isDark
                          ? CkColors.neutral0.withValues(alpha: 0.45)
                          : CkColors.neutral1000.withValues(alpha: 0.4),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _MediaPickerButton(
                        icon: HugeIcons.strokeRoundedImage01,
                        label: 'Imagen',
                        active: _imageBytes != null,
                        onTap: _pickImage,
                        isDark: isDark,
                      ),
                      const SizedBox(width: 10),
                      _MediaPickerButton(
                        icon: HugeIcons.strokeRoundedVideo01,
                        label: 'Video',
                        active: _videoBytes != null,
                        onTap: _pickVideo,
                        isDark: isDark,
                      ),
                    ],
                  ),
                  if (_imageBytes != null) ...[
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.memory(
                        _imageBytes!,
                        height: 180,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ],
                  if (_videoBytes != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      height: 90,
                      decoration: BoxDecoration(
                        color: CkColors.neutral1000.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(HugeIcons.strokeRoundedVideo01,
                                color: CkColors.neutral0, size: 24),
                            const SizedBox(width: 10),
                            Text(
                              _videoName ?? 'video',
                              style: const TextStyle(
                                color: CkColors.neutral0,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],

                // Preview de media existente (modo edición)
                if (_isEdit && _existingImageUrl != null) ...[
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.network(
                      _existingImageUrl!,
                      height: 180,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        height: 180,
                        color: CkColors.neutral1000.withValues(alpha: 0.1),
                        child: const Icon(Icons.broken_image, size: 32),
                      ),
                    ),
                  ),
                ],

                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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

                // Submit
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
                            _isEdit ? 'Guardar cambios' : 'Publicar',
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

class _MediaPickerButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final bool isDark;

  const _MediaPickerButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: active
                ? CkColors.primary500.withValues(alpha: 0.12)
                : isDark
                    ? CkColors.neutral0.withValues(alpha: 0.05)
                    : CkColors.neutral1000.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: active
                  ? CkColors.primary500.withValues(alpha: 0.4)
                  : Colors.transparent,
              width: 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 22,
                color: active
                    ? CkColors.primary500
                    : isDark
                        ? CkColors.neutral0.withValues(alpha: 0.7)
                        : CkColors.neutral1000.withValues(alpha: 0.6),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: active
                      ? CkColors.primary500
                      : isDark
                          ? CkColors.neutral0.withValues(alpha: 0.78)
                          : CkColors.neutral1000.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
