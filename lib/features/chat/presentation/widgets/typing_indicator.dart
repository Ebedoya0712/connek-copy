import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';

class TypingIndicator extends StatefulWidget {
  final bool isDark;
  final String? partnerName;
  final String? partnerPhoto;
  const TypingIndicator({
    super.key,
    required this.isDark,
    this.partnerName,
    this.partnerPhoto,
  });

  @override
  State<TypingIndicator> createState() => TypingIndicatorState();
}

class TypingIndicatorState extends State<TypingIndicator>
    with TickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.partnerPhoto != null && widget.partnerPhoto!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: CircleAvatar(
              radius: 10,
              backgroundImage: CachedNetworkImageProvider(widget.partnerPhoto!),
            ),
          ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: widget.isDark
                ? CkBnk.bnk2
                : CkColors.neutral100,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(2),
              topRight: Radius.circular(16),
              bottomRight: Radius.circular(16),
              bottomLeft: Radius.circular(16),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${widget.partnerName ?? "Escribiendo"} ',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: widget.isDark ? CkColors.white70 : CkColors.black54,
                ),
              ),
              const SizedBox(width: 2),
              ...List.generate(3, (index) {
                return AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) {
                    final val =
                        (math.sin(
                              (_controller.value * 2 * math.pi) - (index * 1.0),
                            ) +
                            1) /
                        2;
                    return Transform.translate(
                      offset: Offset(0, -val * 3),
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        height: 4,
                        width: 4,
                        decoration: BoxDecoration(
                          color:
                              (widget.isDark ? CkColors.white70 : CkColors.black45)
                                  .withValues(alpha: 0.4 + (val * 0.6)),
                          shape: BoxShape.circle,
                        ),
                      ),
                    );
                  },
                );
              }),
            ],
          ),
        ),
      ],
    );
  }
}
