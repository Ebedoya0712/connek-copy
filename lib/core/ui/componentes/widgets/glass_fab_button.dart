import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';


class GlassFabButton extends StatelessWidget {
  final VoidCallback onPressed;
  final IconData icon;

  const GlassFabButton({
    super.key,
    required this.onPressed,
    this.icon = HugeIcons.strokeRoundedAdd01,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 60, // Slightly larger than standard 56
      height: 60,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: 0.1),
            blurRadius: 15,
            spreadRadius: 2,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipOval(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  CkColors.neutral0.withValues(alpha: 0.85),
                  CkColors.neutral0.withValues(alpha: 0.45),
                ],
              ),
              border: Border.all(
                color: CkColors.neutral0.withValues(alpha: 0.6),
                width: 1.5,
              ),
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onPressed,
                customBorder: const CircleBorder(),
                child: Center(
                  child: Icon(
                    icon,
                    color: CkColors.primary900, // Deep Navy Blue
                    size: 32,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
