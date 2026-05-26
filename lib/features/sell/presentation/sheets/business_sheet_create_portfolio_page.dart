import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:uuid/uuid.dart';
import 'package:connek_frontend/core/models/portfolio_project.dart';
import '../providers/business_provider.dart';
import 'package:connek_frontend/features/buy/pages/business_profile/providers.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';
import 'package:connek_frontend/core/ui/animations/animations.dart';

class _PickedImage {
  final XFile file;
  final Uint8List bytes;
  const _PickedImage({required this.file, required this.bytes});
}

class BusinessSheetCreatePortfolio extends ConsumerStatefulWidget {
  const BusinessSheetCreatePortfolio({super.key});

  @override
  ConsumerState<BusinessSheetCreatePortfolio> createState() =>
      _BusinessSheetCreatePortfolioState();
}

class _BusinessSheetCreatePortfolioState
    extends ConsumerState<BusinessSheetCreatePortfolio> {
  final ImagePicker _picker = ImagePicker();
  final List<_PickedImage> _selectedImages = [];
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  bool _isUploading = false;
  String? _error;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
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
            return _PickedImage(file: x, bytes: bytes);
          }),
        );
        setState(() {
          _selectedImages.addAll(picked);
          _error = null;
        });
      }
    } catch (e) {
      setState(() => _error = 'Error selecting images: $e');
    }
  }

  Future<void> _uploadImages() async {
    if (_selectedImages.isEmpty) return;

    setState(() {
      _isUploading = true;
      _error = null;
    });

    try {
      final businessData = ref.read(businessProvider).value;
      if (businessData == null || businessData.businessProfile == null) {
        throw Exception('Business profile not loaded');
      }

      final businessId = (businessData.businessProfile!['id'] as num).toInt();
      final supabase = Supabase.instance.client;

      final user = supabase.auth.currentUser;
      if (user == null) throw Exception('No autenticado');
      final ownerCheck = await supabase
          .from('business')
          .select('id')
          .eq('id', businessId)
          .eq('owner_user', user.id)
          .limit(1);
      if ((ownerCheck as List).isEmpty) {
        throw Exception('No tienes permiso para editar este negocio');
      }

      final List<String> uploadedPaths = [];

      for (final picked in _selectedImages) {
        final xfile = picked.file;
        final originalName = (xfile.name.trim().isNotEmpty)
            ? xfile.name
            : xfile.path.split(RegExp(r'[\\/]+')).last;
        final safeName = _sanitizeFileName(
          originalName.trim().isNotEmpty
              ? originalName
              : 'image_${DateTime.now().millisecondsSinceEpoch}.jpg',
        );
        final fileName =
            'portfolio/${DateTime.now().millisecondsSinceEpoch}_$safeName';
        final path = '$businessId/$fileName';

        await supabase.storage.from('business').uploadBinary(
              path,
              picked.bytes,
              fileOptions: FileOptions(
                cacheControl: '3600',
                upsert: true,
                contentType: _guessContentType(safeName),
              ),
            );

        uploadedPaths.add(path);
      }

      // Build the new project
      final newProject = PortfolioProject(
        id: const Uuid().v4(),
        title: _titleCtrl.text.trim().isEmpty ? null : _titleCtrl.text.trim(),
        description:
            _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
        media: uploadedPaths,
      );

      // Read existing projects fresh from DB
      final freshRow = await supabase
          .from('business')
          .select('images')
          .eq('id', businessId)
          .single();

      final existingProjects =
          PortfolioProject.parseList(freshRow['images']);

      final updatedProjects = [
        ...existingProjects,
        newProject,
      ].map((p) => p.toJson()).toList();

      final success = await ref
          .read(businessProvider.notifier)
          .updateBusinessProfile({'images': updatedProjects});

      if (!success) {
        throw Exception('Failed to update business profile in database.');
      }

      ref.invalidate(publicBusinessProvider(businessId));

      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Proyecto agregado al portfolio')),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      setState(() {
        _error =
            'Upload failed: ${e is StorageException ? e.message : e.toString()}';
        _isUploading = false;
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
          'Nuevo Proyecto',
          style: TextStyle(fontFamily: 'GoogleSansFlex',
            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: CkPageEntry(
        child: Column(
          children: [
            // Title + description fields
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                children: [
                  TextField(
                    controller: _titleCtrl,
                    style: TextStyle(
                        color: isDark ? CkColors.neutral0 : CkColors.neutral1000),
                    decoration: InputDecoration(
                      hintText: 'Título (opcional)',
                      hintStyle: TextStyle(color: CkColors.neutral500),
                      enabledBorder: inputBorder,
                      focusedBorder: inputBorder.copyWith(
                        borderSide: const BorderSide(color: CkColors.info500),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _descCtrl,
                    maxLines: 3,
                    style: TextStyle(
                        color: isDark ? CkColors.neutral0 : CkColors.neutral1000),
                    decoration: InputDecoration(
                      hintText: 'Descripción (opcional)',
                      hintStyle: TextStyle(color: CkColors.neutral500),
                      enabledBorder: inputBorder,
                      focusedBorder: inputBorder.copyWith(
                        borderSide: const BorderSide(color: CkColors.info500),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _selectedImages.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(HugeIcons.strokeRoundedImageAdd01,
                              size: 64, color: CkColors.neutral500),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            onPressed: _pickImages,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: CkBnk.bnk1,
                              foregroundColor: CkColors.neutral0,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 24, vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                            child: const Text('Seleccionar Fotos'),
                          ),
                        ],
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        const gap = 2.0;
                        final w = constraints.maxWidth;
                        final col3W = (w - gap * 2) / 3;
                        final tallH = col3W / 0.68;
                        final bigW = (w - gap) * 2 / 3;
                        final smallW = (w - gap) / 3;
                        final mixH = bigW * 0.95;
                        final totalItems = _selectedImages.length + 1;

                        Widget cell(int index, double width, double height) {
                          if (index == _selectedImages.length) {
                            return GestureDetector(
                              onTap: _pickImages,
                              child: Container(
                                width: width,
                                height: height,
                                decoration: BoxDecoration(
                                  border: Border.all(color: CkColors.neutral500),
                                ),
                                child: const Icon(HugeIcons.strokeRoundedAdd01,
                                    color: CkColors.neutral500),
                              ),
                            );
                          }
                          return Stack(
                            children: [
                              SizedBox(
                                width: width,
                                height: height,
                                child: Image.memory(
                                  _selectedImages[index].bytes,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              Positioned(
                                top: 4,
                                right: 4,
                                child: GestureDetector(
                                  onTap: () => setState(
                                      () => _selectedImages.removeAt(index)),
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

                        final rowWidgets = <Widget>[];
                        int i = 0;
                        int p = 0;

                        while (i < totalItems) {
                          final rem = totalItems - i;
                          if (p % 4 == 1) {
                            if (rem >= 2) {
                              rowWidgets.add(Row(children: [
                                cell(i, bigW, mixH),
                                SizedBox(width: gap),
                                cell(i + 1, smallW, mixH),
                              ]));
                              i += 2;
                            } else {
                              rowWidgets.add(cell(i, w, mixH));
                              i++;
                            }
                          } else if (p % 4 == 3) {
                            if (rem >= 2) {
                              rowWidgets.add(Row(children: [
                                cell(i, smallW, mixH),
                                SizedBox(width: gap),
                                cell(i + 1, bigW, mixH),
                              ]));
                              i += 2;
                            } else {
                              rowWidgets.add(cell(i, w, mixH));
                              i++;
                            }
                          } else {
                            final count = rem.clamp(0, 3);
                            rowWidgets.add(Row(children: [
                              for (int j = 0; j < count; j++) ...[
                                if (j > 0) SizedBox(width: gap),
                                cell(i + j, col3W, tallH),
                              ],
                            ]));
                            i += count;
                          }
                          p++;
                        }

                        return ListView.separated(
                          physics: const ClampingScrollPhysics(),
                          padding: EdgeInsets.zero,
                          itemCount: rowWidgets.length,
                          separatorBuilder: (_, __) => SizedBox(height: gap),
                          itemBuilder: (_, idx) => rowWidgets[idx],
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
            Container(
              padding: const EdgeInsets.all(16),
              width: double.infinity,
              child: ElevatedButton(
                onPressed:
                    (_selectedImages.isEmpty || _isUploading) ? null : _uploadImages,
                style: ElevatedButton.styleFrom(
                  backgroundColor: CkColors.info500,
                  foregroundColor: CkColors.neutral0,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _isUploading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: CkColors.neutral0),
                      )
                    : Text(
                        'Subir proyecto (${_selectedImages.length} foto${_selectedImages.length == 1 ? '' : 's'})'),
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }
}
