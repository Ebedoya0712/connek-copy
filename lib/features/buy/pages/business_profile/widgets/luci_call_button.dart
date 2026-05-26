part of '../../business_public_profile_page.dart';

// ── Luci call button ──────────────────────────────────────────────────────────
class _LuciCallButton extends StatelessWidget {
  final VoidCallback? onTap;
  const _LuciCallButton({this.onTap});

  @override
  Widget build(BuildContext context) {
    const kLuciMagenta = CkColors.secondary500;
    const kLuciPurple  = CkColors.secondary500;
    const kLuciDeep    = CkColors.primary600;
    const gradient  = LinearGradient(
      colors: [kLuciDeep, kLuciPurple, kLuciMagenta],
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
    );

    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 48,
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: kLuciPurple.withValues(alpha: 0.35),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(HugeIcons.strokeRoundedRobot01, color: CkColors.neutral0, size: 18),
            const SizedBox(width: 8),
            Text(
              'Llamar al asistente',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: CkColors.neutral0,
                fontWeight: FontWeight.w600,
                fontSize: 14,
                letterSpacing: 0.2,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: CkColors.neutral0.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'IA',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: CkColors.neutral0,
                  fontWeight: FontWeight.w700,
                  fontSize: 10,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

