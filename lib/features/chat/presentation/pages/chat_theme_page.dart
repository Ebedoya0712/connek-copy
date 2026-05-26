import 'dart:io';

import 'package:flutter/material.dart';

import 'package:image_picker/image_picker.dart';

import '../../data/chat_theme.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// WhatsApp-style "Tema del chat" picker.
///
/// Stack of three sections in a single page:
///   - Themes  → preset bubble + background combinations
///   - Color del chat → bubble color (your outgoing bubble)
///   - Fondo   → solid color or gallery image background
///
/// Changes are persisted as soon as they're applied and the page returns the
/// final theme to the caller via Navigator.pop so the open chat can refresh
/// without a full rebuild round-trip.
class ChatThemePage extends StatefulWidget {
  final int conversationId;
  final ChatTheme initial;

  const ChatThemePage({
    super.key,
    required this.conversationId,
    required this.initial,
  });

  @override
  State<ChatThemePage> createState() => _ChatThemePageState();
}

class _ChatThemePageState extends State<ChatThemePage> {
  late ChatTheme _theme = widget.initial;

  Future<void> _persist() async {
    await ChatThemeStore.save(widget.conversationId, _theme);
  }

  void _setTheme(ChatTheme next) {
    setState(() => _theme = next);
    _persist();
    // Warm the image cache so the chat repaints instantly when we pop back.
    final p = next.backgroundImagePath;
    if (p != null && p != widget.initial.backgroundImagePath) {
      final ImageProvider provider = p.startsWith('http')
          ? NetworkImage(p)
          : (p.startsWith('assets/')
              ? AssetImage(p) as ImageProvider
              : FileImage(File(p)));
      precacheImage(provider, context).catchError((_) {});
    }
  }

  Future<void> _pickGalleryBackground() async {
    try {
      final picker = ImagePicker();
      final file = await picker.pickImage(source: ImageSource.gallery);
      if (file == null) return;
      _setTheme(_theme.copyWith(backgroundImagePath: file.path));
    } catch (_) {/* user cancelled or denied */}
  }

  Future<void> _resetTheme() async {
    final defaults = ChatTheme.defaultFor(Theme.of(context).brightness);
    setState(() => _theme = defaults);
    await ChatThemeStore.clear(widget.conversationId);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final subFg = isDark ? CkColors.white60 : CkColors.black54;
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final scaffoldBg = isDark ? CkBnk.bnk1 : CkColors.neutral100;

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: AppBar(
        backgroundColor: scaffoldBg,
        elevation: 0,
        title: Text(
          'Tema del chat',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            color: fg,
            fontWeight: FontWeight.w600,
          ),
        ),
        iconTheme: IconThemeData(color: fg),
        actions: [
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert, color: fg),
            onSelected: (v) {
              if (v == 'reset') _resetTheme();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'reset', child: Text('Restablecer tema')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          // ── Themes ──────────────────────────────────────────────────────
          _SectionHeader(label: 'Temas', color: subFg),
          SizedBox(
            height: 168,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: kThemePresets.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final preset = kThemePresets[i];
                final isSelected =
                    _theme.myBubbleColor == preset.myBubbleColor &&
                        _theme.partnerBubbleColor == preset.partnerBubbleColor &&
                        _theme.backgroundColor == preset.backgroundColor &&
                        _theme.backgroundImagePath == null;
                return _ThemePresetCard(
                  preset: preset,
                  selected: isSelected,
                  onTap: () => _setTheme(preset),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              'El color del chat y el fondo cambiarán.',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: subFg),
            ),
          ),
          const SizedBox(height: 24),
          // ── Personalizar ────────────────────────────────────────────────
          _SectionHeader(label: 'Personalizar', color: subFg),
          _RowItem(
            icon: Icons.chat_bubble_outline,
            label: 'Color del chat',
            iconColor: fg,
            cardBg: cardBg,
            fg: fg,
            trailing: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: _theme.myBubble,
                shape: BoxShape.circle,
                border: Border.all(color: fg.withValues(alpha: 0.2)),
              ),
            ),
            onTap: () async {
              final picked = await _showColorPicker(
                context: context,
                title: 'Color del chat',
                colors: kBubbleColors,
                selected: _theme.myBubbleColor,
              );
              if (picked != null) {
                _setTheme(_theme.copyWith(myBubbleColor: picked));
              }
            },
          ),
          _RowItem(
            icon: Icons.image_outlined,
            label: 'Fondo',
            iconColor: fg,
            cardBg: cardBg,
            fg: fg,
            trailing: _theme.backgroundImagePath != null
                ? const Icon(Icons.image, size: 20)
                : (_theme.backgroundColor != null
                    ? Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: Color(_theme.backgroundColor!),
                          shape: BoxShape.circle,
                          border: Border.all(color: fg.withValues(alpha: 0.2)),
                        ),
                      )
                    : Icon(Icons.chevron_right, color: subFg)),
            onTap: _openBackgroundSheet,
          ),
        ],
      ),
    );
  }

  Future<void> _openBackgroundSheet() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final subFg = isDark ? CkColors.white60 : CkColors.black54;
    final sheetBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: sheetBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: CkColors.neutral500.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 14),
              ListTile(
                leading: Icon(Icons.photo_library_outlined, color: fg),
                title: Text(
                  'Selecciona de la galería',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', color: fg),
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _pickGalleryBackground();
                },
              ),
              ListTile(
                leading: Icon(Icons.colorize_outlined, color: fg),
                title: Text(
                  'Selecciona un color',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', color: fg),
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  final picked = await _showColorPicker(
                    context: context,
                    title: 'Colores sólidos',
                    colors: kBackgroundSolidColors,
                    selected: _theme.backgroundColor,
                  );
                  if (picked != null) {
                    _setTheme(_theme.copyWith(
                      backgroundColor: picked,
                      backgroundImagePath: null,
                    ));
                  }
                },
              ),
              if (_theme.backgroundColor != null ||
                  _theme.backgroundImagePath != null)
                ListTile(
                  leading: Icon(Icons.refresh, color: fg),
                  title: Text(
                    'Quitar fondo',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', color: fg),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _setTheme(_theme.copyWith(
                      backgroundColor: null,
                      backgroundImagePath: null,
                    ));
                  },
                ),
              if (kBackgroundPresetImages.isNotEmpty) ...[
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Fondos',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: subFg,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 132,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: kBackgroundPresetImages.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (_, i) {
                      final asset = kBackgroundPresetImages[i];
                      final selected = _theme.backgroundImagePath == asset;
                      return GestureDetector(
                        onTap: () {
                          Navigator.pop(ctx);
                          _setTheme(_theme.copyWith(
                            backgroundImagePath: asset,
                            backgroundColor: null,
                          ));
                        },
                        child: Container(
                          width: 86,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: selected ? fg : CkColors.white24,
                              width: selected ? 2.5 : 1,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.asset(asset, fit: BoxFit.cover),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  'Solo tú ves el tema de los chats.',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: subFg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<int?> _showColorPicker({
    required BuildContext context,
    required String title,
    required List<int> colors,
    required int? selected,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final sheetBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    return showModalBottomSheet<int>(
      context: context,
      backgroundColor: sheetBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: CkColors.neutral500.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  title,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 4,
                mainAxisSpacing: 16,
                crossAxisSpacing: 16,
                children: [
                  for (final c in colors)
                    GestureDetector(
                      onTap: () => Navigator.pop(ctx, c),
                      child: Container(
                        decoration: BoxDecoration(
                          color: Color(c),
                          shape: BoxShape.circle,
                          border: c == selected
                              ? Border.all(color: fg, width: 3)
                              : null,
                        ),
                        child: c == selected
                            ? const Icon(Icons.check,
                                color: CkColors.neutral0, size: 24)
                            : null,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String label;
  final Color color;
  const _SectionHeader({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Text(
        label,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 13,
          color: color,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _RowItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color iconColor;
  final Color cardBg;
  final Color fg;
  final Widget trailing;
  final VoidCallback onTap;

  const _RowItem({
    required this.icon,
    required this.label,
    required this.iconColor,
    required this.cardBg,
    required this.fg,
    required this.trailing,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: iconColor, size: 22),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                label,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 15,
                  color: fg,
                ),
              ),
            ),
            trailing,
          ],
        ),
      ),
    );
  }
}

class _ThemePresetCard extends StatelessWidget {
  final ChatTheme preset;
  final bool selected;
  final VoidCallback onTap;

  const _ThemePresetCard({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor =
        preset.background ?? CkColors.neutral800;
    final imagePath = preset.backgroundImagePath;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 110,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? CkColors.neutral0 : CkColors.white24,
            width: selected ? 2.5 : 1,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            children: [
              // Background fill — image if present, else solid color
              Positioned.fill(
                child: imagePath != null
                    ? (imagePath.startsWith('http')
                        ? Image.network(imagePath, fit: BoxFit.cover)
                        : (imagePath.startsWith('assets/')
                            ? Image.asset(imagePath, fit: BoxFit.cover)
                            : Image.file(File(imagePath), fit: BoxFit.cover)))
                    : Container(color: bgColor),
              ),
              // Mini preview bubbles
              Positioned(
                left: 12,
                top: 22,
                child: _PreviewBubble(
                  color: preset.partnerBubble,
                  width: 60,
                ),
              ),
              Positioned(
                right: 12,
                top: 70,
                child: _PreviewBubble(
                  color: preset.myBubble,
                  width: 60,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PreviewBubble extends StatelessWidget {
  final Color color;
  final double width;
  const _PreviewBubble({required this.color, required this.width});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: 22,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(11),
      ),
    );
  }
}
