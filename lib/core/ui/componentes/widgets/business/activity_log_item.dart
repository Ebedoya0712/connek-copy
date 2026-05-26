import 'package:flutter/material.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';

/// # ActivityLogItem
///
/// Item de feed "Actividad reciente": icon en cuadrado dark + título +
/// timestamp. Para dashboards business y client.
///
/// Layout: `[icon-square 36x36 dark] [title] ... [time]`
///
/// ## Uso
///
/// ```dart
/// ActivityLogItem(
///   icon: HugeIcons.strokeRoundedUserAdd01,
///   title: 'New lead from Alex Morgan',
///   time: '2m ago',
///   onTap: () => ...,
/// );
/// ```
class ActivityLogItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String time;
  final VoidCallback? onTap;

  /// Color del icon-square. Si null, usa `AppColors.primary(context)`
  /// — invierte segun tema (light: negro, dark: blanco).
  final Color? iconBackgroundColor;

  /// Color del icon. Si null, usa `AppColors.onPrimary(context)`
  /// — opuesto al iconBackground.
  final Color? iconColor;

  /// Padding interior del item. Default vertical 8.
  final EdgeInsetsGeometry padding;

  const ActivityLogItem({
    super.key,
    required this.icon,
    required this.title,
    required this.time,
    this.onTap,
    this.iconBackgroundColor,
    this.iconColor,
    this.padding = const EdgeInsets.symmetric(vertical: 8),
  });

  @override
  Widget build(BuildContext context) {
    final iconBg = iconBackgroundColor ?? AppColors.primary(context);
    final iconFg = iconColor ?? AppColors.onPrimary(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: padding,
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Icon(icon, color: iconFg, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: AppColors.primary(context),
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  height: 1.3,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              time,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: AppColors.muted(context),
                fontSize: 12,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
