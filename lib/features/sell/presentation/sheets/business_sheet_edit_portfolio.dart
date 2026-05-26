import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:connek_frontend/core/models/portfolio_project.dart';
import '../providers/business_provider.dart';
import 'package:connek_frontend/features/buy/pages/business_profile/providers.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';
import 'package:connek_frontend/core/ui/animations/animations.dart';

class _NewImage {
  final XFile file;
  final Uint8List bytes;
  const _NewImage({required this.file, required this.bytes});
}

class BusinessSheetEditPortfolio extends ConsumerStatefulWidget {
  final PortfolioProject project;
  final int businessId;

  const BusinessSheetEditPortfolio({
    super.key,
    required this.project,
    required this.businessId,
  });

  @override
  ConsumerState<BusinessSheetEditPortfolio> createState() =>
      _BusinessSheetEditPortfolioState();
}

class _BusinessSheetEditPortfolioState
    extends ConsumerState<BusinessSheetEditPortfolio> {
  final ImagePicker _picker = ImagePicker();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late List<String> _existingMedia;
  final List<String> _removedMedia = [];
  final List<_NewImage> _newImages = [];
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.project.title ?? '');
    _descCtrl = TextEditingController(text: widget.project.description ?? '');
    _existingMedia = List.from(widget.project.media);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  String _resolveUrl(String path) {
    if (path.startsWith('http')) return path;
    return Supabase.instance.client.storage
        .from('business')
        .getPublicUrl(path);
  }

  String _sanitizeFileName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return 'image_${DateTime.now().millisecondsSinceEpoch}.jpg';
    }
    return trimmed
        .replaceAll(RegExp(r'[\\/]+'), '_')
        .replaceAll(RegExp(r'\s+'), '_');
  }

  String _guessContentType(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.jpeg') || lower.endsWith('.jpg')) return 'image/jpeg';
    if (lower.endsWith('.heic')) return 'image/heic';
    return 'application/octet-stream';
  }

  Future<void> _pickImages() async {
    try {
      final List<XFile> images = await _picker.pickMultiImage();
      if (images.isNotEmpty) {
        final picked = await Future.wait(
          images.map((x) async {
            final bytes = await x.readAsBytes();
            return _NewImage(file: x, bytes: bytes);
          }),
        );
        setState(() {
          _newImages.addAll(picked);
          _error = null;
        });
      }
    } catch (e) {
      setState(() => _error = 'Error seleccionando imágenes: $e');
    }
  }

  Future<void> _save() async {
    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final supabase = Supabase.instance.client;

      // Upload new images
      final List<String> uploadedPaths = [];
      for (final img in _newImages) {
        final originalName = img.file.name.trim().isNotEmpty
            ? img.file.name
            : img.file.path.split(RegExp(r'[\\/]+')).last;
        final safeName = _sanitizeFileName(
          originalName.isNotEmpty
              ? originalName
              : 'image_${DateTime.now().millisecondsSinceEpoch}.jpg',
        );
        final path =
            '${widget.businessId}/portfolio/${DateTime.now().millisecondsSinceEpoch}_$safeName';

        await supabase.storage.from('business').uploadBinary(
              path,
              img.bytes,
              fileOptions: FileOptions(
                cacheControl: '3600',
                upsert: true,
                contentType: _guessContentType(safeName),
              ),
            );
        uploadedPaths.add(path);
      }

      // Delete removed media from storage
      if (_removedMedia.isNotEmpty) {
        try {
          await supabase.storage.from('business').remove(_removedMedia);
        } catch (_) {}
      }

      // Build updated project
      final updatedProject = PortfolioProject(
        id: widget.project.id,
        title: _titleCtrl.text.trim().isEmpty ? null : _titleCtrl.text.trim(),
        description:
            _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
        media: [..._existingMedia, ...uploadedPaths],
      );

      // Read full projects list fresh
      final freshRow = await supabase
          .from('business')
          .select('images')
          .eq('id', widget.businessId)
          .single();

      final allProjects = PortfolioProject.parseList(freshRow['images']);
      final updated = allProjects
          .map((p) => p.id == widget.project.id ? updatedProject : p)
          .map((p) => p.toJson())
          .toList();

      final success = await ref
          .read(businessProvider.notifier)
          .updateBusinessProfile({'images': updated});

      if (!success) throw Exception('No se pudo guardar');

      ref.invalidate(publicBusinessProvider(widget.businessId));

      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Proyecto actualizado')),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      setState(() {
        _error =
            'Error: ${e is StorageException ? e.message : e.toString()}';
        _isSaving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: CkColors.neutral600),
    );
    final totalItems = _existingMedia.length + _newImages.length;

    return Scaffold(
      backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: CkPressable(
          onTap: () => Navigator.pop(context),
          pressedScale: 0.85,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Icon(HugeIcons.strokeRoundedCancel01,
                color: isDark ? CkColors.neutral0 : CkColors.neutral1000),
          ),
        ),
        title: Text(
          'Editar Proyecto',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          TextButton(
            onPressed: _isSaving ? null : _save,
            child: _isSaving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    'Guardar',
                    style: TextStyle(
                      color: _isSaving ? CkColors.neutral500 : CkColors.info500,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
        ],
      ),
      body: SafeArea(
        child: CkPageEntry(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                children: [
                  TextField(
                    controller: _titleCtrl,
                    style:
                        TextStyle(color: isDark ? CkColors.neutral0 : CkColors.neutral1000),
                    decoration: InputDecoration(
                      hintText: 'Título (opcional)',
                      hintStyle: TextStyle(color: CkColors.neutral500),
                      enabledBorder: inputBorder,
                      focusedBorder: inputBorder.copyWith(
                        borderSide:
                            const BorderSide(color: CkColors.info500),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _descCtrl,
                    maxLines: 3,
                    style:
                        TextStyle(color: isDark ? CkColors.neutral0 : CkColors.neutral1000),
                    decoration: InputDecoration(
                      hintText: 'Descripción (opcional)',
                      hintStyle: TextStyle(color: CkColors.neutral500),
                      enabledBorder: inputBorder,
                      focusedBorder: inputBorder.copyWith(
                        borderSide:
                            const BorderSide(color: CkColors.info500),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: totalItems == 0
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(HugeIcons.strokeRoundedImageAdd01,
                              size: 48, color: CkColors.neutral500),
                          const SizedBox(height: 12),
                          TextButton.icon(
                            onPressed: _pickImages,
                            icon: const Icon(HugeIcons.strokeRoundedAdd01),
                            label: const Text('Agregar fotos'),
                          ),
                        ],
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        const gap = 2.0;
                        final w = constraints.maxWidth;
                        final cellW = (w - gap * 2) / 3;
                        final cellH = cellW / 0.68;

                        // All cells: existing + new + add button
                        final allCount = totalItems + 1;

                        Widget cell(int index) {
                          // Add button
                          if (index == totalItems) {
                            return GestureDetector(
                              onTap: _pickImages,
                              child: Container(
                                width: cellW,
                                height: cellH,
                                decoration: BoxDecoration(
                                  border: Border.all(color: CkColors.neutral500),
                                ),
                                child: const Icon(
                                    HugeIcons.strokeRoundedAdd01,
                                    color: CkColors.neutral500),
                              ),
                            );
                          }
                          // Existing media
                          if (index < _existingMedia.length) {
                            final path = _existingMedia[index];
                            return Stack(
                              children: [
                                SizedBox(
                                  width: cellW,
                                  height: cellH,
                                  child: CachedNetworkImage(
                                    imageUrl: _resolveUrl(path),
                                    fit: BoxFit.cover,
                                    placeholder: (_, _) => Container(
                                        color: CkColors.neutral300),
                                    errorWidget: (_, _, _) => Container(
                                        color: CkColors.neutral300),
                                  ),
                                ),
                                Positioned(
                                  top: 4,
                                  right: 4,
                                  child: GestureDetector(
                                    onTap: () => setState(() {
                                      _removedMedia.add(path);
                                      _existingMedia.removeAt(index);
                                    }),
                                    child: Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: const BoxDecoration(
                                        color: CkColors.black54,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        HugeIcons.strokeRoundedCancel01,
                                        size: 14,
                                        color: CkColors.neutral0,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          }
                          // New images
                          final newIndex = index - _existingMedia.length;
                          return Stack(
                            children: [
                              SizedBox(
                                width: cellW,
                                height: cellH,
                                child: Image.memory(
                                  _newImages[newIndex].bytes,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              Positioned(
                                top: 4,
                                right: 4,
                                child: GestureDetector(
                                  onTap: () => setState(
                                      () => _newImages.removeAt(newIndex)),
                                  child: Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: const BoxDecoration(
                                      color: CkColors.black54,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      HugeIcons.strokeRoundedCancel01,
                                      size: 14,
                                      color: CkColors.neutral0,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        }

                        // Build rows of 3
                        final rows = <Widget>[];
                        for (int i = 0; i < allCount; i += 3) {
                          final count = (allCount - i).clamp(0, 3);
                          rows.add(Row(
                            children: [
                              for (int j = 0; j < count; j++) ...[
                                if (j > 0) const SizedBox(width: gap),
                                cell(i + j),
                              ],
                            ],
                          ));
                        }

                        return ListView.separated(
                          physics: const ClampingScrollPhysics(),
                          padding: EdgeInsets.zero,
                          itemCount: rows.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: gap),
                          itemBuilder: (_, idx) => rows[idx],
                        );
                      },
                    ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child:
                    Text(_error!, style: const TextStyle(color: CkColors.error500)),
              ),
          ],
        ),
        ),
      ),
    );
  }
}
