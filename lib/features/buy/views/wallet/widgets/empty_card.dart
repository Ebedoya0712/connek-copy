part of '../client_wallet_page.dart';

class _EmptyCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isDark;
  final Color cardBg;
  final Color borderClr;

  const _EmptyCard({
    required this.icon,
    required this.label,
    required this.isDark,
    required this.cardBg,
    required this.borderClr,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 28),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderClr),
      ),
      child: Column(
        children: [
          Icon(
            icon,
            size: 32,
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.18)
                : CkColors.neutral1000.withValues(alpha: 0.15),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 13,
              color: isDark
                  ? CkColors.white38
                  : CkColors.black38,
            ),
          ),
        ],
      ),
    );
  }
}

