import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:connek_frontend/core/models/portfolio_project.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/portfolio_viewer.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/details/profile_hero.dart';
import 'package:connek_frontend/features/sell/presentation/sheets/business_sheet_create_portfolio_page.dart';
import 'package:connek_frontend/features/sell/presentation/sheets/business_sheet_edit_portfolio.dart';
import 'business_header_carousel.dart';

// Shared public-profile widgets & providers
import 'package:connek_frontend/features/buy/pages/business_profile/shared_widgets.dart';
// providers.dart is used transitively via the tab widgets
import 'package:connek_frontend/core/theme/locale_provider.dart'
    show translationProvider;
import 'package:connek_frontend/features/buy/pages/business_profile/reviews_tab.dart';
import 'package:connek_frontend/features/buy/pages/business_profile/providers.dart';

// Business-owner-specific
import '../../providers/business_provider.dart';

import '../../../../../core/constants/connek_icons.dart';
import '../../../../../core/ui/componentes/widgets/layout.dart' show GlassContainer, AppLayoutMetrics;
import 'business_settings_page.dart';
import '../../sheets/business_availability_sheet.dart';
import '../../sheets/business_service_sheet.dart';
import '../../sheets/business_sheet_create_portfolio_page.dart';
import '../sales/create_event_dialog.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessProfileWidget extends ConsumerStatefulWidget {
  const BusinessProfileWidget({super.key});

  @override
  ConsumerState<BusinessProfileWidget> createState() =>
      _BusinessProfileWidgetState();
}

class _BusinessProfileWidgetState extends ConsumerState<BusinessProfileWidget>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  /// Returns a usable image URL or an empty string when there's no image.
  /// The caller is responsible for showing a placeholder when this returns ''.
  String _getImageUrl(String? path, int id) {
    if (path == null || path.trim().isEmpty) return '';
    final trimmed = path.trim();
    if (trimmed.toLowerCase().contains('dummyprofile')) return '';
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    var p = trimmed;
    if (p.startsWith('/')) p = p.substring(1);
    if (!p.contains('/') && id > 0) p = '$id/$p';
    try {
      final url = Supabase.instance.client.storage.from('business').getPublicUrl(p);
      debugPrint('🖼️ _getImageUrl(path=$path, id=$id) → $url');
      return url;
    } catch (e) {
      debugPrint('❌ _getImageUrl error for path=$path id=$id: $e');
      return '';
    }
  }

  /// Returns a list of resolved URLs for the header media.
  /// Supports:
  ///   - banner_image as JSON array: `["a.jpg","b.mp4"]`
  ///   - banner_image as single path: `"a.jpg"` → `["a.jpg"]`
  ///   - fallback to business.images first entry
  List<String> _resolveHeaderMedia(Map<String, dynamic> business, int id) {
    final raw = business['banner_image'];
    final List<String> paths = [];
    if (raw is List) {
      paths.addAll(raw.whereType<String>().where((e) => e.trim().isNotEmpty));
    } else if (raw is String && raw.trim().isNotEmpty) {
      final s = raw.trim();
      if (s.startsWith('[')) {
        try {
          final decoded = jsonDecode(s);
          if (decoded is List) {
            paths.addAll(decoded.whereType<String>().where((e) => e.trim().isNotEmpty));
          }
        } catch (_) {
          paths.add(s);
        }
      } else {
        paths.add(s);
      }
    }
    return paths.map((p) => _getImageUrl(p, id)).where((u) => u.isNotEmpty).toList();
  }

  String? _resolveBanner(Map<String, dynamic> business) {
    // banner_image can be: List, JSON-encoded list string, or plain string
    final banner = business['banner_image'];
    if (banner is List && banner.isNotEmpty) {
      for (final item in banner) {
        if (item is String && item.trim().isNotEmpty) return item;
      }
    }
    if (banner is String && banner.trim().isNotEmpty) {
      final s = banner.trim();
      if (s.startsWith('[')) {
        try {
          final decoded = jsonDecode(s);
          if (decoded is List && decoded.isNotEmpty) {
            for (final item in decoded) {
              if (item is String && item.trim().isNotEmpty) return item;
            }
          }
        } catch (_) {}
      } else {
        return s;
      }
    }
    final imagesData = business['images'];
    if (imagesData is List && imagesData.isNotEmpty) {
      return imagesData.first.toString();
    }
    if (imagesData is String && imagesData.isNotEmpty) {
      try {
        if (imagesData.startsWith('[') && imagesData.endsWith(']')) {
          final parsed = jsonDecode(imagesData);
          if (parsed is List && parsed.isNotEmpty) {
            return parsed.first.toString();
          }
        }
      } catch (_) {}
    }
    return null;
  }

  Widget _buildTabBody(Widget child) {
    // The child tab already contains a scroll view (ListView) — we just
    // give it a ColoredBox wrapper so the background matches. No extra
    // CustomScrollView nesting (which was causing multiple scrollbars).
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral100;
    return Builder(
      builder: (context) => ColoredBox(color: bg, child: child),
    );
  }

  // ── Pick + upload image (avatar or banner) ──────────────────────────────────

  /// Sheet to manage the header media list (multiple photos + videos).
  /// Adding new media appends to the existing list instead of replacing.
  void _showHeaderMediaSheet({
    required int businessId,
    required List<String> current,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.paddingOf(ctx).bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40, height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: isDark ? CkColors.white24 : CkColors.black26,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Text(
                'Header del negocio',
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 20, fontWeight: FontWeight.w700, color: isDark ? CkColors.neutral0 : CkColors.neutral1000),
              ),
              const SizedBox(height: 4),
              Text(
                '${current.length} elemento${current.length == 1 ? "" : "s"} · fotos y videos',
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500),
              ),
              const SizedBox(height: 14),
              _ImgPickRow(
                icon: HugeIcons.strokeRoundedImage01,
                label: 'Agregar foto',
                onTap: () {
                  Navigator.pop(ctx);
                  _addHeaderMedia(businessId: businessId, isVideo: false);
                },
                isDark: isDark,
              ),
              _ImgPickRow(
                icon: HugeIcons.strokeRoundedVideo01,
                label: 'Agregar video',
                onTap: () {
                  Navigator.pop(ctx);
                  _addHeaderMedia(businessId: businessId, isVideo: true);
                },
                isDark: isDark,
              ),
              if (current.isNotEmpty)
                _ImgPickRow(
                  icon: HugeIcons.strokeRoundedDelete02,
                  label: 'Eliminar todo',
                  onTap: () {
                    Navigator.pop(ctx);
                    _clearHeaderMedia();
                  },
                  isDark: isDark,
                  danger: true,
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _addHeaderMedia({required int businessId, required bool isVideo}) async {
    try {
      final picker = ImagePicker();
      final xfile = isVideo
          ? await picker.pickVideo(source: ImageSource.gallery)
          : await picker.pickImage(
              source: ImageSource.gallery,
              maxWidth: 1920,
              maxHeight: 1080,
              imageQuality: 85,
            );
      if (xfile == null || !mounted) return;

      final bytes = await xfile.readAsBytes();
      final lowerName = xfile.name.toLowerCase();
      String ext = lowerName.contains('.') ? lowerName.split('.').last : '';
      if (ext == 'jpeg') ext = 'jpg';
      if (ext.isEmpty) ext = isVideo ? 'mp4' : 'jpg';
      final contentType = isVideo ? 'video/$ext' : (ext == 'jpg' ? 'image/jpeg' : 'image/$ext');
      final prefix = isVideo ? 'header_video' : 'header_img';
      final fileName = '${prefix}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final path = '$businessId/$fileName';

      debugPrint('📤 Adding header media: $path ($contentType, ${bytes.length} bytes)');

      await Supabase.instance.client.storage.from('business').uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: contentType, upsert: true),
          );

      // Read current banner_image list, append, save back as JSON.
      final currentProfile = ref.read(businessProvider).value?.businessProfile ?? {};
      final raw = currentProfile['banner_image'];
      final List<String> list = [];
      if (raw is List) {
        list.addAll(raw.whereType<String>());
      } else if (raw is String && raw.trim().isNotEmpty) {
        final s = raw.trim();
        if (s.startsWith('[')) {
          try {
            final decoded = jsonDecode(s);
            if (decoded is List) list.addAll(decoded.whereType<String>());
          } catch (_) {
            list.add(s);
          }
        } else {
          list.add(s);
        }
      }
      list.add(path);

      final ok = await ref
          .read(businessProvider.notifier)
          .updateBusinessProfile({'banner_image': jsonEncode(list)});

      if (!mounted) return;
      if (ok) {
        ref.invalidate(businessProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isVideo ? 'Video agregado' : 'Foto agregada'),
            backgroundColor: CkColors.success500,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      debugPrint('❌ _addHeaderMedia error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: CkColors.error500,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _clearHeaderMedia() async {
    final ok = await ref.read(businessProvider.notifier).updateBusinessProfile({'banner_image': ''});
    if (!mounted) return;
    if (ok) {
      ref.invalidate(businessProvider);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Header eliminado'),
        backgroundColor: CkColors.success500,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  /// Unified sheet — opens when tapping the avatar. Offers:
  ///  - Change profile photo
  ///  - Change / add header media (photo or video)
  ///  - Remove profile photo
  void _showAvatarOptionsSheet({
    required int businessId,
    required List<String> headerMedia,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.paddingOf(ctx).bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40, height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: isDark ? CkColors.white24 : CkColors.black26,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Text(
                'Editar imagen del negocio',
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 20, fontWeight: FontWeight.w700, color: isDark ? CkColors.neutral0 : CkColors.neutral1000),
              ),
              const SizedBox(height: 14),
              // ── Profile photo section ───────────────────────────────
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Text(
                    'Foto de perfil',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                      color: CkColors.neutral500,
                    ),
                  ),
                ),
              ),
              _ImgPickRow(
                icon: HugeIcons.strokeRoundedImage01,
                label: 'Cambiar foto de perfil',
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndUploadBusinessImage(
                    businessId: businessId,
                    isBanner: false,
                    source: ImageSource.gallery,
                  );
                },
                isDark: isDark,
              ),
              _ImgPickRow(
                icon: HugeIcons.strokeRoundedCamera01,
                label: 'Tomar foto (perfil)',
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndUploadBusinessImage(
                    businessId: businessId,
                    isBanner: false,
                    source: ImageSource.camera,
                  );
                },
                isDark: isDark,
              ),
              const SizedBox(height: 10),
              // ── Header section ──────────────────────────────────────
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Text(
                    'Header (${headerMedia.length} ${headerMedia.length == 1 ? "elemento" : "elementos"})',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                      color: CkColors.neutral500,
                    ),
                  ),
                ),
              ),
              _ImgPickRow(
                icon: HugeIcons.strokeRoundedImage01,
                label: 'Agregar foto al header',
                onTap: () {
                  Navigator.pop(ctx);
                  _addHeaderMedia(businessId: businessId, isVideo: false);
                },
                isDark: isDark,
              ),
              _ImgPickRow(
                icon: HugeIcons.strokeRoundedVideo01,
                label: 'Agregar video al header',
                onTap: () {
                  Navigator.pop(ctx);
                  _addHeaderMedia(businessId: businessId, isVideo: true);
                },
                isDark: isDark,
              ),
              if (headerMedia.isNotEmpty)
                _ImgPickRow(
                  icon: HugeIcons.strokeRoundedDelete02,
                  label: 'Eliminar header completo',
                  onTap: () {
                    Navigator.pop(ctx);
                    _clearHeaderMedia();
                  },
                  isDark: isDark,
                  danger: true,
                ),
            ],
          ),
        );
      },
    );
  }

  /// Open a bottom sheet giving the user options to change / remove the image.
  void _showImagePickerSheet({
    required int businessId,
    required bool isBanner,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.paddingOf(ctx).bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40, height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: isDark ? CkColors.white24 : CkColors.black26,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Text(
                isBanner ? 'Banner del negocio' : 'Foto de perfil',
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 20, fontWeight: FontWeight.w700, color: isDark ? CkColors.neutral0 : CkColors.neutral1000),
              ),
              const SizedBox(height: 16),
              _ImgPickRow(
                icon: HugeIcons.strokeRoundedImage01,
                label: 'Elegir de galería',
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndUploadBusinessImage(
                    businessId: businessId,
                    isBanner: isBanner,
                    source: ImageSource.gallery,
                  );
                },
                isDark: isDark,
              ),
              _ImgPickRow(
                icon: HugeIcons.strokeRoundedCamera01,
                label: 'Tomar foto',
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndUploadBusinessImage(
                    businessId: businessId,
                    isBanner: isBanner,
                    source: ImageSource.camera,
                  );
                },
                isDark: isDark,
              ),
              _ImgPickRow(
                icon: HugeIcons.strokeRoundedDelete02,
                label: 'Eliminar',
                onTap: () {
                  Navigator.pop(ctx);
                  _removeBusinessImage(isBanner: isBanner);
                },
                isDark: isDark,
                danger: true,
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _removeBusinessImage({required bool isBanner}) async {
    final field = isBanner ? 'banner_image' : 'profile_image';
    final ok = await ref.read(businessProvider.notifier).updateBusinessProfile({field: ''});
    if (!mounted) return;
    if (ok) {
      ref.invalidate(businessProvider);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Imagen eliminada'),
        backgroundColor: CkColors.success500,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  /// Preview dialog — shows the image before uploading and lets the user
  /// confirm or pick a different one.
  Future<bool?> _showImagePreviewDialog(Uint8List bytes, bool isBanner) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return Dialog(
          backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isBanner ? 'Previsualización del banner' : 'Previsualización de la foto',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                  ),
                ),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: isBanner
                      ? AspectRatio(
                          aspectRatio: 16 / 9,
                          child: Image.memory(bytes, fit: BoxFit.cover),
                        )
                      : AspectRatio(
                          aspectRatio: 1,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.memory(bytes, fit: BoxFit.cover),
                              // Circular overlay to show how the avatar will look
                              Center(
                                child: Container(
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: CkColors.neutral0.withValues(alpha: 0.7),
                                      width: 3,
                                    ),
                                  ),
                                  child: ClipOval(
                                    child: Image.memory(bytes, fit: BoxFit.cover),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Tamaño: ${(bytes.length / 1024).toStringAsFixed(1)} KB',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: Text(
                          'Cancelar',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontWeight: FontWeight.w600,
                            color: isDark ? CkColors.white70 : CkColors.black87,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        style: FilledButton.styleFrom(
                          backgroundColor: CkColors.primary500,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: Text(
                          'Usar esta foto',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickAndUploadBusinessImage({
    required int businessId,
    required bool isBanner,
    ImageSource source = ImageSource.gallery,
  }) async {
    try {
      final picker = ImagePicker();
      final xfile = await picker.pickImage(
        source: source,
        maxWidth: isBanner ? 1920 : 1024,
        maxHeight: isBanner ? 1080 : 1024,
        imageQuality: 85,
      );
      if (xfile == null || !mounted) return;

      final bytes = await xfile.readAsBytes();

      // Show preview dialog — user can confirm or cancel before uploading.
      final confirmed = await _showImagePreviewDialog(bytes, isBanner);
      if (confirmed != true || !mounted) return;

      // Detect proper extension from MIME or fallback
      String ext = xfile.name.contains('.')
          ? xfile.name.split('.').last.toLowerCase()
          : '';
      // Normalize common cases
      if (ext == 'jpeg') ext = 'jpg';
      if (ext.isEmpty || ext.length > 5 || !['jpg', 'png', 'webp', 'gif', 'heic'].contains(ext)) {
        ext = 'jpg';
      }
      final contentType = ext == 'jpg' ? 'image/jpeg' : 'image/$ext';
      final fileName = isBanner
          ? 'banner_${DateTime.now().millisecondsSinceEpoch}.$ext'
          : 'avatar_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final path = '$businessId/$fileName';

      debugPrint('📤 Uploading business image to: $path (${bytes.length} bytes, $contentType)');

      await Supabase.instance.client.storage.from('business').uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: contentType, upsert: true),
          );

      // Verify upload — get public URL and log it
      final publicUrl = Supabase.instance.client.storage.from('business').getPublicUrl(path);
      debugPrint('✅ Uploaded. Public URL: $publicUrl');

      final field = isBanner ? 'banner_image' : 'profile_image';
      final ok = await ref
          .read(businessProvider.notifier)
          .updateBusinessProfile({field: path});

      if (!mounted) return;
      if (ok) {
        // Force refresh — clear image cache for this URL and reload provider
        CachedNetworkImage.evictFromCache(publicUrl);
        ref.invalidate(businessProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isBanner ? 'Banner actualizado' : 'Foto de perfil actualizada'),
            backgroundColor: CkColors.success500,
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo actualizar la imagen'),
            backgroundColor: CkColors.error500,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      debugPrint('❌ _pickAndUploadBusinessImage error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: CkColors.error500,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  // ── Edit profile sheet ─────────────────────────────────────────────────────

  void _showEditProfileSheet(
    BuildContext context,
    Map<String, dynamic>? profile,
    Map<String, dynamic> t,
  ) {
    final nameController = TextEditingController(text: profile?['name'] ?? '');
    final descController = TextEditingController(
      text: profile?['description'] ?? '',
    );
    final addressController = TextEditingController(
      text: profile?['address'] ?? '',
    );
    final phoneController = TextEditingController(
      text: (profile?['phone'] ?? profile?['contact_phone'] ?? '').toString(),
    );
    final emailController = TextEditingController(
      text: profile?['email'] ?? profile?['contact_email'] ?? '',
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
        return Container(
          height: MediaQuery.of(ctx).size.height * 0.85,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: EdgeInsets.fromLTRB(
            24,
            20,
            24,
            MediaQuery.viewInsetsOf(ctx).bottom + 32,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Handle
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: isDark ? CkColors.white24 : CkColors.black26,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      t['business_profile_edit_title'] ?? 'Editar Perfil',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(HugeIcons.strokeRoundedCancel01),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                _buildField(
                  nameController,
                  t['business_profile_name_label'] ?? 'Nombre del Negocio',
                ),
                const SizedBox(height: 16),
                _buildField(
                  descController,
                  t['business_profile_desc_label'] ?? 'Descripción',
                  maxLines: 3,
                ),
                const SizedBox(height: 16),
                _buildField(
                  addressController,
                  'Dirección / Ubicación',
                  prefix: const Icon(ConnekIcons.location, size: 20),
                ),
                const SizedBox(height: 16),
                _buildField(
                  phoneController,
                  'Teléfono de contacto',
                  prefix: const Icon(HugeIcons.strokeRoundedCall, size: 20),
                  keyboard: TextInputType.phone,
                ),
                const SizedBox(height: 16),
                _buildField(
                  emailController,
                  'Email de contacto',
                  prefix: const Icon(ConnekIcons.email, size: 20),
                  keyboard: TextInputType.emailAddress,
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => showBusinessAvailabilitySheet(context),
                    icon: const Icon(HugeIcons.strokeRoundedTime01, size: 18),
                    label: const Text('Editar horarios de atención'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [kBpIndigo, kBpViolet],
                      ),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: kBpIndigo.withValues(alpha: 0.3),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ElevatedButton(
                      onPressed: () async {
                        final success = await ref
                            .read(businessProvider.notifier)
                            .updateBusinessProfile({
                              'name': nameController.text,
                              'description': descController.text,
                              'address': addressController.text,
                              'phone': phoneController.text,
                              'email': emailController.text,
                            });
                        if (success && ctx.mounted) Navigator.pop(ctx);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        t['business_invoices_save_changes'] ??
                            'Guardar Cambios',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: CkColors.neutral0,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildField(
    TextEditingController controller,
    String label, {
    int maxLines = 1,
    Widget? prefix,
    TextInputType? keyboard,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboard,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: prefix,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: kBpIndigo, width: 2),
        ),
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};
    final businessData = ref.watch(businessProvider);
    final data = businessData.value;
    final profile = data?.businessProfile;
    final reviews = data?.reviews ?? [];

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral100;
    final bottomNavHeight = AppLayoutMetrics.bottomNavOf(context);

    final businessId = (profile?['id'] as num?)?.toInt() ?? 0;
    final name =
        profile?['name'] ??
        (t['business_profile_default_name'] ?? 'Mi Negocio');
    final description =
        profile?['description'] ?? (t['business_profile_default_desc'] ?? '');
    debugPrint('🏢 Business profile keys: ${profile?.keys.toList()}');
    debugPrint('🏢 profile_image=${profile?['profile_image']} | banner_image=${profile?['banner_image']} | images=${profile?['images']}');
    final avatarUrl = _getImageUrl(profile?['profile_image'], businessId);
    // Header media — supports multiple photos/videos stored in banner_image
    // (JSON array) or legacy single path.
    final headerMedia = _resolveHeaderMedia(profile ?? {}, businessId);
    final bannerUrl = _getImageUrl(_resolveBanner(profile ?? {}), businessId);

    final ratingText = reviews.isEmpty
        ? '—'
        : (() {
            final sum = reviews
                .map((r) => (r['rating'] as num?)?.toDouble() ?? 0)
                .fold<double>(0, (a, b) => a + b);
            return (sum / reviews.length).toStringAsFixed(1);
          })();

    final tabBar = TabBar(
      controller: _tabController,
      indicatorColor: kBpIndigo,
      indicatorWeight: 2,
      indicatorSize: TabBarIndicatorSize.label,
      labelColor: kBpIndigo,
      unselectedLabelColor: isDark
          ? CkColors.neutral0.withValues(alpha: 0.45)
          : CkColors.neutral1000.withValues(alpha: 0.4),
      labelStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600, fontSize: 12),
      unselectedLabelStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
        fontWeight: FontWeight.w500,
        fontSize: 12,
      ),
      tabs: const [
        Tab(
          icon: Icon(HugeIcons.strokeRoundedGrid, size: 18),
          text: 'Services',
        ),
        Tab(
          icon: Icon(HugeIcons.strokeRoundedCamera01, size: 18),
          text: 'Portfolio',
        ),
        Tab(
          icon: Icon(HugeIcons.strokeRoundedCalendar01, size: 18),
          text: 'Events',
        ),
        Tab(
          icon: Icon(HugeIcons.strokeRoundedStarOff, size: 18),
          text: 'Reviews',
        ),
      ],
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        // ── Background ──────────────────────────────────────────────────────
        ColoredBox(color: bg),

        // ── NestedScrollView ─────────────────────────────────────────────
        NestedScrollView(
          headerSliverBuilder: (context, innerBoxIsScrolled) => [
            // ── Hero estilo Figma — banner + avatar + name + Editar ────
            // Reemplaza el BusinessHeaderCarousel + _OwnerProfileCard
            // viejos. Banner pegado al techo, avatar overlap, CTA Editar
            // arriba a la derecha del nombre.
            SliverToBoxAdapter(
              child: DsProfileHero(
                name: name,
                subtitle: profile?['category']?.toString(),
                avatarUrl: avatarUrl.isEmpty ? null : avatarUrl,
                bannerUrl:
                    headerMedia.isNotEmpty ? headerMedia.first : null,
                verified: profile?['is_verified'] == true,
                rating: double.tryParse(ratingText),
                primaryCta: DsProfileCta(
                  icon: HugeIcons.strokeRoundedEdit01,
                  label: 'Editar Perfil',
                  onTap: () => _showEditProfileSheet(context, profile, t),
                ),
                // bannerActions removidos — solo el back button flotante,
                // que vive en el AppHeader global.
              ),
            ),

            // ── Description + Verify badge debajo del hero ─────────────
            if (description.trim().isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Text(
                    description,
                    style: TextStyle(
                      fontFamily: 'GoogleSansFlex',
                      fontSize: 14,
                      height: 1.5,
                      color: isDark
                          ? CkColors.neutral0.withValues(alpha: 0.75)
                          : CkColors.neutral1000.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ),
            if (profile?['is_verified'] != true)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: GestureDetector(
                    onTap: () => _showVerificationSheet(
                      context,
                      t,
                      (profile?['verification_status'] ?? '') == 'rejected',
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isDark ? CkBnk.bnk2 : CkColors.neutral0,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: CkColors.info500.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: CkColors.info500.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              HugeIcons.strokeRoundedCheckmarkBadge01,
                              color: CkColors.info500,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Verifica tu Negocio',
                                  style: TextStyle(
                                    fontFamily: 'GoogleSansFlex',
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: isDark
                                        ? CkColors.neutral0
                                        : CkColors.neutral1000,
                                  ),
                                ),
                                Text(
                                  'Obtén el badge de confianza y más visibilidad.',
                                  style: TextStyle(
                                    fontFamily: 'GoogleSansFlex',
                                    fontSize: 12,
                                    color: isDark
                                        ? CkColors.neutral0
                                            .withValues(alpha: 0.55)
                                        : CkColors.neutral500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: CkColors.info500,
                              borderRadius: BorderRadius.circular(50),
                            ),
                            child: Text(
                              'Verificar',
                              style: TextStyle(
                                fontFamily: 'GoogleSansFlex',
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: CkColors.neutral0,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 16)),

            SliverOverlapAbsorber(
              handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
              sliver: SliverPersistentHeader(
                pinned: true,
                delegate: BpTabBarDelegate(tabBar),
              ),
            ),
          ],
          body: TabBarView(
            controller: _tabController,
            children: [
              _buildTabBody(
                _OwnerServicesTab(businessId: businessId, ref: ref),
              ),
              _buildTabBody(
                _OwnerPortfolioTab(businessId: businessId, ref: ref),
              ),
              _buildTabBody(_OwnerEventsTab(businessId: businessId, ref: ref)),
              _buildTabBody(BusinessReviewsTab(businessId: businessId)),
            ],
          ),
        ),

        // ── Owner create FAB ─────────────────────────────────────────────
        Positioned(
          bottom: MediaQuery.of(context).padding.bottom + 20 + bottomNavHeight,
          right: 20,
          child: _OwnerFabContainer(
            tabController: _tabController,
            businessId: businessId,
          ),
        ),

        // ── Top nav overlay ──────────────────────────────────────────────
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Row(
                children: [
                  // Back button
                  GlassContainer(
                    borderRadius: 999,
                    blur: 14,
                    opacity: 0.18,
                    border: false,
                    child: IconButton(
                      tooltip: 'Volver',
                      icon: const Icon(
                        HugeIcons.strokeRoundedArrowLeft01,
                        size: 18,
                        color: CkColors.neutral0,
                      ),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                  const Spacer(),
                  GlassContainer(
                    borderRadius: 999,
                    blur: 14,
                    opacity: 0.18,
                    border: false,
                    child: IconButton(
                      tooltip: 'Compartir enlace',
                      icon: const Icon(
                        HugeIcons.strokeRoundedShare01,
                        size: 18,
                        color: CkColors.neutral0,
                      ),
                      onPressed: () => _copyShareLink(context, businessId),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GlassContainer(
                    borderRadius: 999,
                    blur: 14,
                    opacity: 0.18,
                    border: false,
                    child: IconButton(
                      tooltip: 'Editar perfil',
                      icon: const Icon(
                        HugeIcons.strokeRoundedEdit01,
                        size: 18,
                        color: CkColors.neutral0,
                      ),
                      onPressed: () =>
                          _showEditProfileSheet(context, profile, t),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  Future<void> _copyShareLink(BuildContext context, int businessId) async {
    if (businessId == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo generar el enlace.')),
      );
      return;
    }
    final link = '/public/business/$businessId';
    await Clipboard.setData(ClipboardData(text: link));
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Enlace copiado.')));
  }

  void _showSettingsSheet(BuildContext context, bool isDark) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.92,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (_, controller) => Container(
          decoration: BoxDecoration(
            color: isDark ? CkBnk.bnk1 : CkColors.neutral50,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: CkColors.neutral500.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              const Expanded(child: BusinessSettingsWidget()),
            ],
          ),
        ),
      ),
    );
  }

  void _showVerificationSheet(
    BuildContext context,
    Map<String, dynamic> t,
    bool isRetry,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _VerificationSheet(
        t: t,
        isRetry: isRetry,
        onSubmit: () async {
          Navigator.pop(context);
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                t['profile_verification_sent'] ??
                    'Solicitud de verificación enviada.',
              ),
            ),
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Owner profile card — identical layout to _ProfileCard in the public profile,
// but with an "Edit" button instead of Book/Message/Call/Bookmark.
// ─────────────────────────────────────────────────────────────────────────────

class _OwnerProfileCard extends StatelessWidget {
  final Map<String, dynamic>? profile;
  final int businessId;
  final String avatarUrl;
  final String name;
  final String description;
  final String categoryName;
  final String ratingText;
  final String reviewCount;
  final String yearsActive;
  final bool isDark;
  final Map<String, dynamic> t;
  final VoidCallback onEdit;
  final VoidCallback onEditAvatar;
  final VoidCallback onSettings;
  final VoidCallback onShare;
  final VoidCallback onVerify;
  final bool isVerified;
  final String verificationStatus;

  const _OwnerProfileCard({
    required this.profile,
    required this.businessId,
    required this.avatarUrl,
    required this.name,
    required this.description,
    required this.categoryName,
    required this.ratingText,
    required this.reviewCount,
    required this.yearsActive,
    required this.isDark,
    required this.t,
    required this.onEdit,
    required this.onEditAvatar,
    required this.onSettings,
    required this.onShare,
    required this.onVerify,
    required this.isVerified,
    required this.verificationStatus,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: CkColors.black12,
            blurRadius: 24,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Avatar + Stats row (same layout as public profile)
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topLeft,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const SizedBox(width: 100),
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          BpStatItem(ratingText, 'Rating'),
                          BpStatItem(reviewCount, 'Reviews'),
                          BpStatItem(yearsActive, 'Years'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // Floating avatar
              Positioned(
                top: -46,
                left: 20,
                child: Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: theme.scaffoldBackgroundColor,
                      width: 4,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: kBpIndigo.withValues(alpha: 0.25),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Container(
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: kBpGradient,
                    ),
                    padding: const EdgeInsets.all(2.5),
                    child: GestureDetector(
                      onTap: onEditAvatar,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ClipOval(
                            child: avatarUrl.isEmpty
                                ? _BizInitialsAvatar(name: name)
                                : CachedNetworkImage(
                                    imageUrl: avatarUrl,
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    height: double.infinity,
                                    placeholder: (_, _) => _BizInitialsAvatar(name: name),
                                    errorWidget: (_, _, _) => _BizInitialsAvatar(name: name),
                                  ),
                          ),
                          // Edit camera badge
                          Positioned(
                            bottom: 0, right: 0,
                            child: Container(
                              width: 28, height: 28,
                              decoration: BoxDecoration(
                                color: CkColors.primary500,
                                shape: BoxShape.circle,
                                border: Border.all(color: CkColors.neutral1000, width: 2),
                              ),
                              child: const Icon(
                                HugeIcons.strokeRoundedCamera01,
                                size: 14, color: CkColors.neutral0,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),

          // Name, category, description, actions
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontWeight: FontWeight.bold,
                    fontSize: 22,
                    color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                  ),
                ),
                if (categoryName.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    categoryName,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: kBpIndigo,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    description,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 14,
                      height: 1.5,
                      color: isDark
                          ? CkColors.neutral0.withValues(alpha: 0.7)
                          : CkColors.neutral1000.withValues(alpha: 0.65),
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],

                const SizedBox(height: 20),

                // ── Owner action buttons ──────────────────────────────────
                BpGradientButton(
                  label: t['business_profile_edit_title'] ?? 'Editar Perfil',
                  onTap: onEdit,
                ),

                // ── Verification banner ───────────────────────────────────
                const SizedBox(height: 12),
                _verificationBanner(context),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _verificationBanner(BuildContext context) {
    final isPending = verificationStatus == 'pending';
    final isRejected = verificationStatus == 'rejected';

    // Verified
    if (isVerified) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: CkColors.success500.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: CkColors.success500.withValues(alpha: 0.22),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: const BoxDecoration(
                color: CkColors.success500,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                HugeIcons.strokeRoundedCheckmarkBadge01,
                color: CkColors.neutral0,
                size: 17,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t['profile_verified_title'] ?? 'Negocio Verificado',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: CkColors.success500,
                    ),
                  ),
                  Text(
                    t['profile_verified_sub'] ??
                        'Tu negocio es de confianza en Connek.',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 11,
                      color: CkColors.neutral500,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              HugeIcons.strokeRoundedCheckmarkCircle01,
              color: CkColors.success500,
              size: 20,
            ),
          ],
        ),
      );
    }

    // Pending
    if (isPending) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: CkColors.info500.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: CkColors.info500.withValues(alpha: 0.2),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: CkColors.info500.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                HugeIcons.strokeRoundedHourglass,
                color: CkColors.info500,
                size: 16,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t['profile_verification_pending_title'] ??
                        'Verificación en Revisión',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: CkColors.info500,
                    ),
                  ),
                  Text(
                    t['profile_verification_pending_sub'] ??
                        'Estamos revisando tu solicitud.',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 11,
                      color: CkColors.neutral500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // Not verified / rejected — tappable CTA
    return GestureDetector(
      onTap: onVerify,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [kBpIndigo, kBpViolet],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: kBpIndigo.withValues(alpha: 0.25),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: CkColors.neutral0.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(
                HugeIcons.strokeRoundedCheckmarkBadge01,
                color: CkColors.neutral0,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isRejected
                        ? (t['profile_verification_rejected_title'] ??
                              'Verificación Rechazada')
                        : (t['profile_verify_title'] ?? 'Verifica tu Negocio'),
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: CkColors.neutral0,
                    ),
                  ),
                  Text(
                    isRejected
                        ? (t['profile_verification_rejected_sub'] ??
                              'Toca para volver a enviar.')
                        : (t['profile_verify_sub'] ??
                              'Obtén el badge de confianza y más visibilidad.'),
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 11,
                      color: CkColors.neutral0.withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
              decoration: BoxDecoration(
                color: CkColors.neutral0,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                isRejected
                    ? (t['profile_verification_retry'] ?? 'Reintentar')
                    : (t['profile_verify_cta'] ?? 'Verificar'),
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: kBpIndigo,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Owner FAB (tracks tab changes & shows context-appropriate create action)
// Reused directly from BusinessPublicProfilePage logic.
// ─────────────────────────────────────────────────────────────────────────────

class _OwnerFabContainer extends StatefulWidget {
  final TabController tabController;
  final int businessId;
  const _OwnerFabContainer({
    required this.tabController,
    required this.businessId,
  });

  @override
  State<_OwnerFabContainer> createState() => _OwnerFabContainerState();
}

class _OwnerFabContainerState extends State<_OwnerFabContainer> {
  late int _tabIndex;

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.tabController.index;
    widget.tabController.addListener(_onTabChange);
  }

  void _onTabChange() {
    final i = widget.tabController.index;
    if (i != _tabIndex) setState(() => _tabIndex = i);
  }

  @override
  void dispose() {
    widget.tabController.removeListener(_onTabChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_tabIndex == 3) return const SizedBox.shrink();
    return _OwnerCreateFab(tabIndex: _tabIndex, businessId: widget.businessId);
  }
}

class _OwnerCreateFab extends ConsumerWidget {
  final int tabIndex;
  final int businessId;

  const _OwnerCreateFab({required this.tabIndex, required this.businessId});

  static const _labels = ['Crear Servicio', 'Agregar Fotos', 'Crear Evento'];
  static const _icons = [
    HugeIcons.strokeRoundedAdd01,
    HugeIcons.strokeRoundedImageAdd01,
    HugeIcons.strokeRoundedCalendar01,
  ];

  Future<void> _handleTap(BuildContext context, WidgetRef ref) async {
    switch (tabIndex) {
      case 0: // ── Crear Servicio ───────────────────────────────────────────
        await showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          useRootNavigator: true,
          backgroundColor: Colors.transparent,
          builder: (_) => SizedBox(
            height: MediaQuery.of(context).size.height * 0.92,
            child: const BusinessServiceSheet(),
          ),
        );
        ref.invalidate(publicServicesProvider(businessId));

      case 1: // ── Agregar Fotos ─────────────────────────────────────────────
        await showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          useRootNavigator: true,
          backgroundColor: Colors.transparent,
          builder: (_) => DraggableScrollableSheet(
            initialChildSize: 0.70,
            minChildSize: 0.4,
            maxChildSize: 0.92,
            expand: false,
            builder: (_, controller) => const BusinessSheetCreatePortfolio(),
          ),
        );
        ref.invalidate(publicBusinessProvider(businessId));

      case 2: // ── Crear Evento ──────────────────────────────────────────────
        await showCreateEventSheet(context);
        ref.invalidate(publicEventsProvider(businessId));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final label = _labels[tabIndex];
    final icon = _icons[tabIndex];

    return GestureDetector(
      onTap: () => _handleTap(context, ref),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [kBpIndigo, kBpViolet],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: BorderRadius.circular(50),
          boxShadow: [
            BoxShadow(
              color: kBpIndigo.withValues(alpha: 0.4),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: CkColors.neutral0, size: 18),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: CkColors.neutral0,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Owner editable tabs — same data as public tabs, add edit/delete per item
// ─────────────────────────────────────────────────────────────────────────────

// ── Services Tab ──────────────────────────────────────────────────────────────

/// Resuelve la URL pública de la imagen de un servicio probando todas las
/// shapes posibles que el backend devuelve:
///   - `profile_image` (preferida)
///   - `image` (legacy)
///   - `banner_image` (legacy)
///   - `images` lista (primer elemento)
///   - `images` string JSON (primer elemento parseado)
/// El path se construye como `$businessId/services/$serviceId/$filename` cuando
/// el valor original es un filename plano — alineado con el buy side y con
/// `BusinessServiceSheet`.
String? _resolveServiceImage(Map<String, dynamic> service, int businessId) {
  final serviceId = (service['id'] as num?)?.toInt();

  String? resolve(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
    var p = raw.trim();
    if (p.startsWith('/')) p = p.substring(1);
    if (!p.contains('/') && serviceId != null) {
      p = '$businessId/services/$serviceId/$p';
    } else if (!p.contains('/')) {
      p = '$businessId/$p';
    }
    try {
      return Supabase.instance.client.storage.from('business').getPublicUrl(p);
    } catch (_) {
      return null;
    }
  }

  final r1 = resolve(service['profile_image']?.toString());
  if (r1 != null) return r1;
  final r2 = resolve(service['image']?.toString());
  if (r2 != null) return r2;
  final r3 = resolve(service['banner_image']?.toString());
  if (r3 != null) return r3;

  final images = service['images'];
  if (images is List && images.isNotEmpty) {
    final r = resolve(images.first.toString());
    if (r != null) return r;
  } else if (images is String && images.isNotEmpty) {
    try {
      final parsed = jsonDecode(images);
      if (parsed is List && parsed.isNotEmpty) {
        final r = resolve(parsed.first.toString());
        if (r != null) return r;
      }
    } catch (_) {
      final r = resolve(images);
      if (r != null) return r;
    }
  }
  return null;
}

class _OwnerServicesTab extends ConsumerWidget {
  final int businessId;
  final WidgetRef ref;
  const _OwnerServicesTab({required this.businessId, required this.ref});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final t = ref.watch(translationProvider).valueOrNull ?? {};
    final servicesAsync = ref.watch(publicServicesProvider(businessId));
    // Business profile data — para mostrar logo + nombre en cada card.
    final bizData = ref.watch(businessProvider).valueOrNull;
    final bizName = (bizData?.businessProfile?['name'] ?? '').toString();
    final bizLogoRaw = (bizData?.businessProfile?['profile_image'] ?? '').toString();
    final bizLogoUrl = bizLogoRaw.isEmpty
        ? ''
        : (bizLogoRaw.startsWith('http')
            ? bizLogoRaw
            : Supabase.instance.client.storage.from('business').getPublicUrl(
                  bizLogoRaw.contains('/') ? bizLogoRaw : '$businessId/$bizLogoRaw',
                ));

    // Fallback bg cuando el servicio no tiene imagen — usa la paleta brand
    // neutral (CkBnk.bnk2 dark / neutral100 light) en lugar del gradient
    // indigo/violet que se sentía desconectado del resto.
    final fallbackBg = isDark ? CkBnk.bnk2 : CkColors.neutral100;

    return servicesAsync.when(
      data: (services) {
        if (services.isEmpty) {
          return BpEmptyState(
            icon: HugeIcons.strokeRoundedPenTool01,
            message:
                t['services_tab_empty'] ??
                'Sin servicios aún. Toca + para crear uno.',
          );
        }
        return ListView.builder(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 100, 16, 100),
          itemCount: services.length,
          itemBuilder: (context, index) {
            final service = services[index];
            final sName = service['name'] ?? 'Servicio';
            final rawPriceCents = service['price_cents'];
            final rawPrice = service['price'];
            final String price;
            if (rawPriceCents != null && rawPriceCents != 0) {
              price = '\$${(rawPriceCents / 100).toStringAsFixed(2)}';
            } else if (rawPrice != null && rawPrice != 0 && rawPrice != '0') {
              price = '\$$rawPrice';
            } else {
              price = t['services_tab_free'] ?? 'Gratis';
            }
            final desc = (service['description'] ?? '').toString();
            // Resolución de imagen — alineada con `services_tab.dart` del
            // buy side. Antes el owner construía `$businessId/$filename`
            // pero los assets reales viven en `$businessId/services/$serviceId/`,
            // lo que hacía que los archivos planos no se encontraran.
            final imgUrl = _resolveServiceImage(service, businessId) ?? '';
            final hasImage = imgUrl.isNotEmpty;

            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: GestureDetector(
                onTap: () => showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  useRootNavigator: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => SizedBox(
                    height: MediaQuery.of(context).size.height * 0.92,
                    child: BusinessServiceSheet(serviceToEdit: service),
                  ),
                ).then((_) => ref.invalidate(publicServicesProvider(businessId))),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: AspectRatio(
                    aspectRatio: 16 / 7,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // Background: image si hay, sino bg theme-aware.
                        hasImage
                            ? CachedNetworkImage(
                                imageUrl: imgUrl,
                                fit: BoxFit.cover,
                                placeholder: (_, _) =>
                                    ColoredBox(color: fallbackBg),
                                errorWidget: (_, _, _) =>
                                    ColoredBox(color: fallbackBg),
                              )
                            : ColoredBox(color: fallbackBg),
                        // Dark gradient overlay — sólo cuando hay imagen.
                        // Sin imagen el bg ya es theme-aware y el texto se
                        // pinta acorde (white en dark, black en light).
                        if (hasImage)
                          Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.bottomCenter,
                                end: Alignment.topCenter,
                                colors: [
                                  CkColors.neutral1000.withValues(alpha: 0.85),
                                  CkColors.neutral1000.withValues(alpha: 0.35),
                                  Colors.transparent,
                                ],
                                stops: const [0.0, 0.55, 1.0],
                              ),
                            ),
                          ),
                        // Text content — bottom-left
                        Positioned(
                          left: 16, right: 80, bottom: 14,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                sName,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'GoogleSansFlex',
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: hasImage
                                      ? CkColors.neutral0
                                      : (isDark
                                          ? CkColors.neutral0
                                          : CkColors.neutral1000),
                                  height: 1.1,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                desc.isEmpty
                                    ? 'Description:'
                                    : 'Description: $desc',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'GoogleSansFlex',
                                  fontSize: 11,
                                  color: (hasImage
                                          ? CkColors.neutral0
                                          : (isDark
                                              ? CkColors.neutral0
                                              : CkColors.neutral1000))
                                      .withValues(alpha: 0.75),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                price,
                                style: TextStyle(
                                  fontFamily: 'GoogleSansFlex',
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: hasImage
                                      ? CkColors.neutral0
                                      : (isDark
                                          ? CkColors.neutral0
                                          : CkColors.neutral1000),
                                ),
                              ),
                              // ── Business logo + nombre debajo del price.
                              if (bizName.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                _BizFooterChip(
                                  name: bizName,
                                  logoUrl: bizLogoUrl,
                                  onLight: !hasImage && !isDark,
                                ),
                              ],
                            ],
                          ),
                        ),
                        // Edit/Delete buttons — top-right overlay
                        Positioned(
                          top: 10, right: 10,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _OwnerActionButton(
                                icon: HugeIcons.strokeRoundedEdit01,
                                color: kBpIndigo,
                                onTap: () => showModalBottomSheet(
                                  context: context,
                                  isScrollControlled: true,
                                  useRootNavigator: true,
                                  backgroundColor: Colors.transparent,
                                  builder: (_) => SizedBox(
                                    height: MediaQuery.of(context).size.height * 0.92,
                                    child: BusinessServiceSheet(serviceToEdit: service),
                                  ),
                                ).then((_) => ref.invalidate(publicServicesProvider(businessId))),
                              ),
                              const SizedBox(width: 6),
                              _OwnerActionButton(
                                icon: HugeIcons.strokeRoundedDelete01,
                                color: CkColors.error500,
                                onTap: () => _confirmDelete(
                                  context,
                                  ref,
                                  'servicios',
                                  service['id'] as int?,
                                  () => ref.invalidate(publicServicesProvider(businessId)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
    );
  }
}

// ── Portfolio Tab ─────────────────────────────────────────────────────────────
class _OwnerPortfolioTab extends ConsumerWidget {
  final int businessId;
  final WidgetRef ref;
  const _OwnerPortfolioTab({required this.businessId, required this.ref});

  void _pickAndUpload(BuildContext context, WidgetRef ref) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => const BusinessSheetCreatePortfolio(),
    ));
  }

  Future<void> _deleteImage(
    BuildContext context,
    WidgetRef ref,
    String projectId,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Eliminar proyecto'),
        content: const Text(
            '¿Estás seguro de que quieres eliminar este proyecto y todas sus fotos?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(
              'Eliminar',
              style: TextStyle(color: CkColors.error500),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final supabase = Supabase.instance.client;

    final freshRow = await supabase
        .from('business')
        .select('images')
        .eq('id', businessId)
        .single();

    final projects = PortfolioProject.parseList(freshRow['images']);
    final toDelete = projects.where((p) => p.id == projectId).toList();

    // Remove all media files from storage
    for (final project in toDelete) {
      try {
        await supabase.storage.from('business').remove(project.media);
      } catch (_) {}
    }

    final updated = projects
        .where((p) => p.id != projectId)
        .map((p) => p.toJson())
        .toList();

    await supabase
        .from('business')
        .update({'images': jsonEncode(updated)}).eq('id', businessId);

    ref.invalidate(publicBusinessProvider(businessId));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final businessAsync = ref.watch(publicBusinessProvider(businessId));

    return businessAsync.when(
      data: (business) {
        final projects = PortfolioProject.parseList(business?['images']);

        String resolveUrl(String path) {
          if (path.startsWith('http')) return path;
          return Supabase.instance.client.storage
              .from('business')
              .getPublicUrl(path);
        }

        if (projects.isEmpty) {
          return Column(
            children: [
              _buildAddPhotosButton(context, ref),
              const Expanded(
                child: BpEmptyState(
                  icon: HugeIcons.strokeRoundedImageAdd01,
                  message: 'Sin proyectos aún. Toca "Agregar Fotos" para subir.',
                ),
              ),
            ],
          );
        }

        return Stack(
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                const gap = 2.0;
                final w = constraints.maxWidth;
                final col3W = (w - gap * 2) / 3;
                final tallH = col3W / 0.68;
                final bigW = (w - gap) * 2 / 3;
                final smallW = (w - gap) / 3;
                final mixH = bigW * 0.95;

                Widget projectCell(
                    PortfolioProject project, double width, double height, int index) {
                  final thumbUrl = resolveUrl(project.media.first);
                  return GestureDetector(
                    onTap: () => PortfolioViewer.show(
                      context,
                      projects: projects,
                      resolveUrl: resolveUrl,
                      initialIndex: index,
                    ),
                    onLongPress: () => _showPhotoActionsSheet(
                      context, ref, project.id, project: project),
                    child: Stack(
                      children: [
                        SizedBox(
                          width: width,
                          height: height,
                          child: CachedNetworkImage(
                            imageUrl: thumbUrl,
                            fit: BoxFit.cover,
                            placeholder: (_, __) =>
                                Container(color: CkColors.neutral900),
                            errorWidget: (_, _, _) =>
                                Container(color: CkColors.neutral900),
                          ),
                        ),
                        if (project.media.length > 1)
                          Positioned(
                            top: 6,
                            right: 6,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: CkColors.black54,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(HugeIcons.strokeRoundedImage01,
                                      color: CkColors.neutral0, size: 10),
                                  const SizedBox(width: 3),
                                  Text(
                                    '${project.media.length}',
                                    style: const TextStyle(
                                        color: CkColors.neutral0, fontSize: 10),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (project.title?.isNotEmpty ?? false)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 4),
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.bottomCenter,
                                  end: Alignment.topCenter,
                                  colors: [CkColors.black87, Colors.transparent],
                                ),
                              ),
                              child: Text(
                                project.title!,
                                style: const TextStyle(
                                  color: CkColors.neutral0,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        // Edit & delete buttons bottom-right
                        Positioned(
                          bottom: 4,
                          right: 4,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _iconBtn(
                                icon: HugeIcons.strokeRoundedPencilEdit01,
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => BusinessSheetEditPortfolio(
                                      project: project,
                                      businessId: businessId,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              _iconBtn(
                                icon: HugeIcons.strokeRoundedDelete01,
                                color: CkColors.error500,
                                onTap: () =>
                                    _deleteImage(context, ref, project.id),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }

                final rowWidgets = <Widget>[];
                int i = 0;
                int p = 0;

                while (i < projects.length) {
                  final rem = projects.length - i;

                  if (p % 4 == 1) {
                    if (rem >= 2) {
                      rowWidgets.add(Row(children: [
                        projectCell(projects[i], bigW, mixH, i),
                        SizedBox(width: gap),
                        projectCell(projects[i + 1], smallW, mixH, i + 1),
                      ]));
                      i += 2;
                    } else {
                      rowWidgets.add(projectCell(projects[i], w, mixH, i));
                      i++;
                    }
                  } else if (p % 4 == 3) {
                    if (rem >= 2) {
                      rowWidgets.add(Row(children: [
                        projectCell(projects[i], smallW, mixH, i),
                        SizedBox(width: gap),
                        projectCell(projects[i + 1], bigW, mixH, i + 1),
                      ]));
                      i += 2;
                    } else {
                      rowWidgets.add(projectCell(projects[i], w, mixH, i));
                      i++;
                    }
                  } else {
                    final count = rem.clamp(0, 3);
                    rowWidgets.add(Row(children: [
                      for (int j = 0; j < count; j++) ...[
                        if (j > 0) SizedBox(width: gap),
                        projectCell(projects[i + j], col3W, tallH, i + j),
                      ],
                    ]));
                    i += count;
                  }
                  p++;
                }

                return ListView.separated(
                  physics: const ClampingScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 140),
                  itemCount: rowWidgets.length,
                  separatorBuilder: (_, __) => SizedBox(height: gap),
                  itemBuilder: (_, idx) => rowWidgets[idx],
                );
              },
            ),
            Positioned(
              right: 20,
              bottom: 24,
              child: _buildAddPhotosFab(context, ref),
            ),
          ],
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
    );
  }

  // ── UI helpers ──────────────────────────────────────────────────────────

  Widget _iconBtn({
    required IconData icon,
    required VoidCallback onTap,
    Color color = CkColors.neutral0,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(5),
        decoration: const BoxDecoration(
          color: CkColors.black54,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: color, size: 13),
      ),
    );
  }

  Widget _buildAddPhotosButton(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: GestureDetector(
        onTap: () => _pickAndUpload(context, ref),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(
            gradient: kBpGradient,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: kBpIndigo.withValues(alpha: 0.3),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: const [
              Icon(HugeIcons.strokeRoundedImageAdd01, color: CkColors.neutral0, size: 18),
              SizedBox(width: 8),
              Text(
                'Nuevo Proyecto',
                style: TextStyle(
                  color: CkColors.neutral0,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAddPhotosFab(BuildContext context, WidgetRef ref) {
    return GestureDetector(
      onTap: () => _pickAndUpload(context, ref),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: BoxDecoration(
          gradient: kBpGradient,
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: kBpIndigo.withValues(alpha: 0.35),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(HugeIcons.strokeRoundedImageAdd01, color: CkColors.neutral0, size: 18),
            SizedBox(width: 8),
            Text(
              'Nuevo Proyecto',
              style: TextStyle(
                color: CkColors.neutral0,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Full-screen preview with swipe-to-dismiss + pinch-to-zoom.
  void _previewImage(BuildContext context, String url) {
    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: CkColors.neutral1000,
        transitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (_, __, ___) => _PhotoPreviewPage(url: url),
      ),
    );
  }

  void _showPhotoActionsSheet(
    BuildContext context,
    WidgetRef ref,
    String projectId, {
    PortfolioProject? project,
  }) {
    showModalBottomSheet(
      context: context,
      backgroundColor: CkBnk.bnk1,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 10),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: CkColors.neutral0.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 8),
            if (project != null)
              ListTile(
                leading: const Icon(
                  HugeIcons.strokeRoundedPencilEdit01,
                  color: CkColors.neutral0,
                ),
                title: const Text(
                  'Editar proyecto',
                  style: TextStyle(color: CkColors.neutral0, fontWeight: FontWeight.w600),
                ),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => BusinessSheetEditPortfolio(
                      project: project,
                      businessId: businessId,
                    ),
                  ));
                },
              ),
            ListTile(
              leading: const Icon(
                HugeIcons.strokeRoundedDelete01,
                color: CkColors.error500,
              ),
              title: const Text(
                'Eliminar proyecto',
                style: TextStyle(
                  color: CkColors.error500,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () {
                Navigator.pop(sheetCtx);
                _deleteImage(context, ref, projectId);
              },
            ),
            ListTile(
              leading: const Icon(
                HugeIcons.strokeRoundedCancel01,
                color: CkColors.white70,
              ),
              title: const Text(
                'Cancelar',
                style: TextStyle(color: CkColors.white70),
              ),
              onTap: () => Navigator.pop(sheetCtx),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full-screen photo preview with pinch-to-zoom.
class _PhotoPreviewPage extends StatelessWidget {
  final String url;
  const _PhotoPreviewPage({required this.url});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: Center(
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: CachedNetworkImage(
                  imageUrl: url,
                  fit: BoxFit.contain,
                  placeholder: (_, __) => const Center(
                    child: CircularProgressIndicator(color: CkColors.neutral0),
                  ),
                  errorWidget: (_, _, _) => const Icon(
                    Icons.broken_image,
                    color: CkColors.white38,
                    size: 64,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 12,
            right: 12,
            child: GestureDetector(
              onTap: () => Navigator.of(context).pop(),
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: CkColors.neutral1000.withValues(alpha: 0.5),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.close, color: CkColors.neutral0, size: 22),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Events Tab ────────────────────────────────────────────────────────────────
class _OwnerEventsTab extends ConsumerWidget {
  final int businessId;
  final WidgetRef ref;
  const _OwnerEventsTab({required this.businessId, required this.ref});

  String _formatDay(dynamic dateRaw) {
    if (dateRaw == null) return '—';
    try {
      return DateTime.parse(dateRaw.toString()).toLocal().day.toString();
    } catch (_) {
      return '—';
    }
  }

  String _formatMonth(dynamic dateRaw) {
    if (dateRaw == null) return '';
    try {
      const months = [
        'ENE',
        'FEB',
        'MAR',
        'ABR',
        'MAY',
        'JUN',
        'JUL',
        'AGO',
        'SEP',
        'OCT',
        'NOV',
        'DIC',
      ];
      return months[DateTime.parse(dateRaw.toString()).toLocal().month - 1];
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final eventsAsync = ref.watch(publicEventsProvider(businessId));

    return eventsAsync.when(
      data: (events) {
        if (events.isEmpty) {
          return const BpEmptyState(
            icon: HugeIcons.strokeRoundedCalendar01,
            message: 'Sin eventos aún. Toca + para crear uno.',
          );
        }
        return ListView.builder(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 100, 16, 100),
          itemCount: events.length,
          itemBuilder: (context, index) {
            final event = events[index];
            final title = event['title']?.toString() ?? 'Evento';
            final desc = event['description']?.toString() ?? '';
            final dateRaw =
                event['start_date'] ?? event['date'] ?? event['event_date'];
            final day = _formatDay(dateRaw);
            final month = _formatMonth(dateRaw);

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isDark
                      ? CkColors.neutral0.withValues(alpha: 0.06)
                      : CkColors.neutral1000.withValues(alpha: 0.06),
                ),
                boxShadow: [
                  BoxShadow(
                    color: CkColors.neutral1000.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                children: [
                  // Date badge
                  Container(
                    width: 52,
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: 4,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          kBpIndigo.withValues(alpha: 0.12),
                          kBpViolet.withValues(alpha: 0.08),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: kBpIndigo.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          day,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: kBpIndigo,
                          ),
                        ),
                        Text(
                          month,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: kBpViolet,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),

                  // Title + desc
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: isDark ? CkColors.neutral0 : CkColors.black87,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (desc.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            desc,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 12,
                              color: isDark
                                  ? CkColors.neutral0.withValues(alpha: 0.5)
                                  : CkColors.black45,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),

                  // Edit / Delete
                  Row(
                    children: [
                      _OwnerActionButton(
                        icon: HugeIcons.strokeRoundedEdit01,
                        color: kBpIndigo,
                        onTap: () =>
                            showModalBottomSheet(
                              context: context,
                              isScrollControlled: true,
                              useRootNavigator: true,
                              backgroundColor: Colors.transparent,
                              builder: (_) => SizedBox(
                                height:
                                    MediaQuery.of(context).size.height * 0.92,
                                child: BusinessServiceSheet(
                                  serviceToEdit: event,
                                  type: 'event',
                                ),
                              ),
                            ).then(
                              (_) => ref.invalidate(
                                publicEventsProvider(businessId),
                              ),
                            ),
                      ),
                      const SizedBox(width: 8),
                      _OwnerActionButton(
                        icon: HugeIcons.strokeRoundedDelete01,
                        color: CkColors.error500,
                        onTap: () => _confirmDelete(
                          context,
                          ref,
                          'events',
                          event['id'] as int?,
                          () =>
                              ref.invalidate(publicEventsProvider(businessId)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
    );
  }
}

// ── Shared owner action button ────────────────────────────────────────────────
class _OwnerActionButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _OwnerActionButton({
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: CkColors.neutral0.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(10),
          boxShadow: [
            BoxShadow(
              color: CkColors.neutral1000.withValues(alpha: 0.18),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Icon(icon, size: 16, color: color),
      ),
    );
  }
}

// ── Shared delete confirm ─────────────────────────────────────────────────────
Future<void> _confirmDelete(
  BuildContext context,
  WidgetRef ref,
  String tableName,
  int? id,
  VoidCallback onDeleted,
) async {
  if (id == null) return;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      title: const Text('Eliminar'),
      content: const Text('¿Estás seguro? Esta acción no se puede deshacer.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text(
            'Eliminar',
            style: TextStyle(color: CkColors.error500),
          ),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  await Supabase.instance.client.from(tableName).delete().eq('id', id);
  onDeleted();
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Eliminado ✓'),
        backgroundColor: CkColors.success500,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Verification Bottom Sheet
// ─────────────────────────────────────────────────────────────────────────────

class _VerificationSheet extends StatelessWidget {
  final Map<String, dynamic> t;
  final bool isRetry;
  final VoidCallback onSubmit;

  const _VerificationSheet({
    required this.t,
    required this.isRetry,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        24,
        20,
        24,
        MediaQuery.viewInsetsOf(context).bottom + 32,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: isDark
                    ? CkColors.white12
                    : CkColors.neutral1000.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),

          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [kBpIndigo, kBpViolet],
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  HugeIcons.strokeRoundedCheckmarkBadge01,
                  color: CkColors.neutral0,
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isRetry
                          ? (t['verification_sheet_retry_title'] ??
                                'Volver a Solicitar')
                          : (t['verification_sheet_title'] ??
                                'Verificación de Negocio'),
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                      ),
                    ),
                    Text(
                      t['verification_sheet_sub'] ??
                          'Proceso gratuito · 1-3 días hábiles',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 12,
                        color: CkColors.neutral500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),

          Text(
            t['verification_benefits_title'] ?? 'Beneficios de la verificación',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: isDark ? CkColors.white70 : CkColors.black54,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 12),
          _benefit(
            HugeIcons.strokeRoundedCheckmarkBadge01,
            CkColors.primary500,
            t['verification_benefit_1'] ?? 'Badge de confianza en tu perfil',
            isDark,
          ),
          _benefit(
            HugeIcons.strokeRoundedChartIncrease,
            CkColors.success500,
            t['verification_benefit_2'] ?? 'Mayor visibilidad en búsquedas',
            isDark,
          ),
          _benefit(
            HugeIcons.strokeRoundedUserGroup,
            CkColors.info500,
            t['verification_benefit_3'] ??
                'Más conversiones de leads a clientes',
            isDark,
          ),
          _benefit(
            HugeIcons.strokeRoundedShield01,
            CkColors.warning500,
            t['verification_benefit_4'] ?? 'Protección contra cuentas falsas',
            isDark,
          ),

          const SizedBox(height: 24),

          Text(
            t['verification_required_title'] ?? 'Qué necesitas',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: isDark ? CkColors.white70 : CkColors.black54,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 10),
          _requirement(
            '📋',
            t['verification_req_1'] ?? 'Registro legal del negocio',
            isDark,
          ),
          _requirement(
            '🪪',
            t['verification_req_2'] ?? 'Identificación oficial del dueño',
            isDark,
          ),
          _requirement(
            '📞',
            t['verification_req_3'] ??
                'Número de teléfono de negocio verificable',
            isDark,
          ),

          const SizedBox(height: 28),

          SizedBox(
            width: double.infinity,
            height: 50,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [kBpIndigo, kBpViolet]),
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: kBpIndigo.withValues(alpha: 0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ElevatedButton(
                onPressed: onSubmit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  t['verification_submit_btn'] ?? 'Enviar Solicitud',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: CkColors.neutral0,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _benefit(IconData icon, Color color, String text, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 15, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                color: isDark ? CkColors.white70 : CkColors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _requirement(String emoji, String text, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        children: [
          Text(emoji, style: const TextStyle(fontSize: 16)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                color: isDark ? CkColors.white60 : CkColors.black54,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Row option inside the image picker sheet.
class _ImgPickRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isDark;
  final bool danger;
  const _ImgPickRow({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.isDark,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = danger ? CkColors.error500 : (isDark ? CkColors.neutral0 : CkColors.neutral1000);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 14),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 15, fontWeight: FontWeight.w600, color: color),
            ),
          ],
        ),
      ),
    );
  }
}

/// Banner placeholder — gradient with the business name overlay.
/// Shown when no `banner_image` is available.
class _BannerNamePlaceholder extends StatelessWidget {
  final String name;
  const _BannerNamePlaceholder({required this.name});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [kBpIndigo, kBpViolet, CkColors.secondary600],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 40, 32, 90),
        child: Text(
          name,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 34,
            fontWeight: FontWeight.w900,
            color: CkColors.neutral0,
            letterSpacing: -0.5,
            height: 1.1,
            shadows: [
              Shadow(
                color: CkColors.neutral1000.withValues(alpha: 0.3),
                blurRadius: 14,
                offset: const Offset(0, 3),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Circular avatar with a gradient background and the business initials.
/// Shown when the business has no `profile_image` uploaded yet.
class _BizInitialsAvatar extends StatelessWidget {
  final String name;
  const _BizInitialsAvatar({required this.name});

  String get _initials {
    final cleaned = name.trim();
    if (cleaned.isEmpty) return '?';
    final parts = cleaned.split(RegExp(r'\s+')).take(2);
    return parts.map((p) => p.isEmpty ? '' : p[0]).join().toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [kBpIndigo, kBpViolet],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        _initials,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 36,
          fontWeight: FontWeight.w800,
          color: CkColors.neutral0,
          letterSpacing: -0.5,
        ),
      ),
    );
  }
}

/// Pequeño chip "logo redondo + nombre del negocio" que va al pie de
/// cada service card. Adapta el color del texto según el bg (light/dark
/// theme cuando no hay imagen; siempre blanco sobre imagen).
class _BizFooterChip extends StatelessWidget {
  final String name;
  final String logoUrl;
  final bool onLight;
  const _BizFooterChip({
    required this.name,
    required this.logoUrl,
    required this.onLight,
  });

  @override
  Widget build(BuildContext context) {
    final textColor =
        onLight ? CkColors.neutral1000 : CkColors.neutral0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: CkColors.neutral0.withValues(alpha: 0.15),
            border: Border.all(
              color: CkColors.neutral0.withValues(alpha: 0.30),
            ),
          ),
          child: ClipOval(
            child: logoUrl.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: logoUrl,
                    fit: BoxFit.cover,
                    errorWidget: (_, _, _) => _initial(),
                  )
                : _initial(),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'GoogleSansFlex',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
        ),
      ],
    );
  }

  Widget _initial() {
    final initial = name.trim().isEmpty
        ? '?'
        : name.trim().substring(0, 1).toUpperCase();
    return Container(
      color: CkColors.info500.withValues(alpha: 0.5),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          color: CkColors.neutral0,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
