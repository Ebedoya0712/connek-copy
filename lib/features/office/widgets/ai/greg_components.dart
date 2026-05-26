import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:video_player/video_player.dart';

import 'greg_page.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─── GregCard — dark-themed card wrapper ──────────────────────────────────────

class GregCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color? iconColor;
  final String? subtitle;
  final List<Widget> children;

  const GregCard({
    super.key,
    required this.title,
    required this.icon,
    required this.children,
    this.iconColor,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: CkBnk.bnk1,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  gradient: LinearGradient(
                    colors: [
                      (iconColor ?? kGregBlue).withValues(alpha: 0.3),
                      (iconColor ?? kGregCyan).withValues(alpha: 0.2),
                    ],
                  ),
                ),
                child: Icon(icon, size: 16, color: iconColor ?? kGregCyan),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            color: CkColors.neutral0, fontWeight: FontWeight.w700, fontSize: 15)),
                    if (subtitle != null)
                      Text(subtitle!,
                          style: TextStyle(
                              color: CkColors.neutral0.withValues(alpha: 0.4), fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(color: CkColors.white10, height: 1),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }
}

// ─── GregSegmented — gradient segmented control ───────────────────────────────

class GregSegmented<T> extends StatelessWidget {
  final List<T> options;
  final List<String> labels;
  final T selected;
  final ValueChanged<T> onChanged;

  const GregSegmented({
    super.key,
    required this.options,
    required this.labels,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: List.generate(options.length, (i) {
        final isSelected = options[i] == selected;
        return GestureDetector(
          onTap: () => onChanged(options[i]),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            decoration: BoxDecoration(
              gradient: isSelected ? kGregGradient : null,
              color: isSelected ? null : CkColors.neutral0.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSelected ? kGregCyan.withValues(alpha: 0.6) : CkColors.white12,
              ),
              boxShadow: isSelected
                  ? [BoxShadow(color: kGregCyan.withValues(alpha: 0.3), blurRadius: 8)]
                  : null,
            ),
            child: Text(
              labels[i],
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isSelected ? CkColors.neutral0 : CkColors.white54,
              ),
            ),
          ),
        );
      }),
    );
  }
}

// ─── GregInput — dark-themed text field ───────────────────────────────────────

class GregInput extends StatelessWidget {
  final TextEditingController controller;
  final String hint;

  const GregInput({super.key, required this.controller, required this.hint});

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      style: const TextStyle(color: CkColors.neutral0),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: CkColors.neutral0.withValues(alpha: 0.3)),
        filled: true,
        fillColor: CkColors.neutral0.withValues(alpha: 0.06),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: CkColors.white12),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: CkColors.white12),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: kGregCyan, width: 1.5),
        ),
      ),
    );
  }
}

// ─── GregBlacklistChip ────────────────────────────────────────────────────────

class GregBlacklistChip extends StatelessWidget {
  final String label;
  final VoidCallback onDelete;

  const GregBlacklistChip({super.key, required this.label, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kGregBlue.withValues(alpha: 0.4)),
        color: kGregBlue.withValues(alpha: 0.08),
      ),
      child: Row(
        children: [
          Icon(HugeIcons.strokeRoundedCancel01,
              size: 15, color: kGregBlue.withValues(alpha: 0.7)),
          const SizedBox(width: 8),
          Expanded(
              child: Text(label, style: const TextStyle(color: CkColors.neutral0, fontSize: 13))),
          GestureDetector(
            onTap: onDelete,
            child: Icon(HugeIcons.strokeRoundedCancel01,
                size: 16, color: CkColors.error500.withValues(alpha: 0.7)),
          ),
        ],
      ),
    );
  }
}

// ─── GregSwitchRow ────────────────────────────────────────────────────────────

class GregSwitchRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final bool loading;
  final ValueChanged<bool> onChanged;

  const GregSwitchRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.loading,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        color: CkColors.neutral0, fontWeight: FontWeight.w600, fontSize: 14)),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: TextStyle(
                        color: CkColors.neutral0.withValues(alpha: 0.45), fontSize: 12)),
              ],
            ),
          ),
          if (loading)
            const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2, color: kGregCyan))
          else
            Switch(
              value: value,
              onChanged: onChanged,
              activeColor: kGregCyan,
              activeTrackColor: kGregCyan.withValues(alpha: 0.35),
              inactiveThumbColor: CkColors.neutral500,
              inactiveTrackColor: CkColors.white12,
            ),
        ],
      ),
    );
  }
}

// ─── GregGradientIconButton ───────────────────────────────────────────────────

class GregGradientIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const GregGradientIconButton({super.key, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [kGregDeep, kGregCyan]),
          borderRadius: BorderRadius.circular(12),
          boxShadow: [BoxShadow(color: kGregCyan.withValues(alpha: 0.3), blurRadius: 8)],
        ),
        child: Icon(icon, color: CkColors.neutral0, size: 20),
      ),
    );
  }
}

// ─── Helper widgets ───────────────────────────────────────────────────────────

class GregDarkLabel extends StatelessWidget {
  final String text;
  const GregDarkLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
          color: CkColors.neutral0.withValues(alpha: 0.7), fontSize: 13, fontWeight: FontWeight.w600),
    );
  }
}

// ─── Video helper ─────────────────────────────────────────────────────────────

void showGregVideoDialog(BuildContext context, {String assetPath = 'assets/videos/greg-bot.mp4'}) {
  showDialog(
    context: context,
    builder: (_) => GregVideoPlayerDialog(assetPath: assetPath),
  );
}

class GregVideoPlayerDialog extends StatefulWidget {
  final String assetPath;
  const GregVideoPlayerDialog({super.key, required this.assetPath});

  @override
  State<GregVideoPlayerDialog> createState() => _GregVideoPlayerDialogState();
}

class _GregVideoPlayerDialogState extends State<GregVideoPlayerDialog> {
  late VideoPlayerController _controller;
  bool _initialized = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.asset(widget.assetPath);
    _controller.initialize().then((_) {
      if (mounted) {
        setState(() => _initialized = true);
        _controller.play();
        _controller.setLooping(true);
      }
    }).catchError((e) {
      if (mounted) setState(() => _error = e.toString());
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: CkColors.neutral1000,
      insetPadding: const EdgeInsets.all(10),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text('Error al cargar video: $_error',
                  style: const TextStyle(color: CkColors.neutral0),
                  textAlign: TextAlign.center),
            )
          else if (_initialized)
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: AspectRatio(
                    aspectRatio: _controller.value.aspectRatio,
                    child: VideoPlayer(_controller),
                  ),
                ),
                VideoProgressIndicator(
                  _controller,
                  allowScrubbing: true,
                  colors: const VideoProgressColors(
                    playedColor: kGregBlue,
                    bufferedColor: CkColors.white24,
                    backgroundColor: CkColors.white10,
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      icon: Icon(
                        _controller.value.isPlaying
                            ? HugeIcons.strokeRoundedPause
                            : HugeIcons.strokeRoundedPlay,
                        color: CkColors.neutral0,
                      ),
                      onPressed: () {
                        setState(() {
                          _controller.value.isPlaying
                              ? _controller.pause()
                              : _controller.play();
                        });
                      },
                    ),
                  ],
                ),
              ],
            )
          else
            const CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(kGregBlue)),
          Positioned(
            top: 10,
            right: 10,
            child: Container(
              decoration:
                  const BoxDecoration(color: CkColors.black54, shape: BoxShape.circle),
              child: IconButton(
                icon: const Icon(HugeIcons.strokeRoundedCancel01,
                    color: CkColors.neutral0, size: 20),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Helper widgets ───────────────────────────────────────────────────────────

class GregDarkInfoRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final IconData? icon;

  const GregDarkInfoRow({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: CkColors.white54, fontSize: 13)),
        Row(children: [
          if (icon != null) ...[
            Icon(icon, color: valueColor ?? CkColors.neutral0, size: 14),
            const SizedBox(width: 4),
          ],
          Text(value,
              style: TextStyle(
                  color: valueColor ?? CkColors.neutral0,
                  fontSize: 13,
                  fontWeight: FontWeight.w600)),
        ]),
      ],
    );
  }
}
