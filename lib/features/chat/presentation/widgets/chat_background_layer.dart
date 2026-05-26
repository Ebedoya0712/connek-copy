import 'dart:io' show File;

import 'package:flutter/material.dart';

/// Background image layer for the chat. Lives in its own RepaintBoundary so
/// the heavy decode work (some preset wallpapers are 1–4 MB JPEGs) doesn't
/// block the message StreamBuilder from painting on first frame, and uses
/// `cacheWidth` to downscale the bitmap to roughly the device width — which
/// is all the screen needs and saves memory.
class ChatBackgroundLayer extends StatelessWidget {
  final String path;
  const ChatBackgroundLayer({super.key, required this.path});

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final cacheWidth =
        (mq.size.width * mq.devicePixelRatio).clamp(360, 1440).round();

    final ImageProvider provider = path.startsWith('http')
        ? NetworkImage(path)
        : (path.startsWith('assets/')
            ? AssetImage(path) as ImageProvider
            : FileImage(File(path)));

    return RepaintBoundary(
      child: Image(
        image: ResizeImage(provider, width: cacheWidth),
        fit: BoxFit.cover,
        gaplessPlayback: true,
        // Show nothing (transparent) while the bitmap is decoding instead
        // of a flash of black — the chat content is already visible above.
        loadingBuilder: (_, child, progress) =>
            progress == null ? child : const SizedBox.expand(),
        errorBuilder: (_, __, ___) => const SizedBox.expand(),
      ),
    );
  }
}
