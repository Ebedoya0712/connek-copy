import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';


import 'package:url_launcher/url_launcher.dart';

import 'shared_widgets.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class AboutSection extends StatefulWidget {
  final Map<String, dynamic> business;
  const AboutSection({super.key, required this.business});

  @override
  State<AboutSection> createState() => _AboutSectionState();
}

class _AboutSectionState extends State<AboutSection> {
  bool _expanded = false;

  String _formatPhone(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^\d+]'), '');
    if (digits.length == 10) {
      return '(${digits.substring(0, 3)}) ${digits.substring(3, 6)}-${digits.substring(6)}';
    }
    if (digits.length == 11 && digits.startsWith('1')) {
      return '+1 (${digits.substring(1, 4)}) ${digits.substring(4, 7)}-${digits.substring(7)}';
    }
    return raw;
  }

  Future<void> _launch(String url) async {
    try {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) await launchUrl(uri);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final items = <_AboutItem>[];

    if (widget.business['phone'] != null) {
      items.add(_AboutItem(
        icon: HugeIcons.strokeRoundedCall,
        label: 'Teléfono',
        value: _formatPhone(widget.business['phone'].toString()),
        onTap: () => _launch('tel:${widget.business['phone']}'),
      ));
    }
    if (widget.business['address'] != null) {
      items.add(_AboutItem(
        icon: HugeIcons.strokeRoundedLocation01,
        label: 'Dirección',
        value: widget.business['address'].toString(),
        onTap: () => _launch(
            'https://maps.google.com/?q=${Uri.encodeComponent(widget.business['address'].toString())}'),
      ));
    }
    if (widget.business['email'] != null) {
      items.add(_AboutItem(
        icon: HugeIcons.strokeRoundedMail01,
        label: 'Email',
        value: widget.business['email'].toString(),
        onTap: () => _launch('mailto:${widget.business['email']}'),
      ));
    }
    if (widget.business['website'] != null) {
      items.add(_AboutItem(
        icon: HugeIcons.strokeRoundedGlobe,
        label: 'Sitio web',
        value: widget.business['website'].toString(),
        onTap: () => _launch(widget.business['website'].toString()),
      ));
    }

    if (items.isEmpty) return const SizedBox.shrink();

    final dividerColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.06)
        : CkColors.neutral1000.withValues(alpha: 0.05);

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Column(
        children: [
          // ── Header row (always visible, tappable) ──────────────────
          GestureDetector(
            onTap: () => setState(() => _expanded = !_expanded),
            behavior: HitTestBehavior.opaque,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.05)
                    : CkColors.neutral1000.withValues(alpha: 0.03),
                borderRadius: _expanded
                    ? const BorderRadius.vertical(top: Radius.circular(14))
                    : BorderRadius.circular(14),
                border: Border.all(color: dividerColor),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: kBpIndigo.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      HugeIcons.strokeRoundedInformationCircle,
                      size: 13,
                      color: kBpIndigo,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'About',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isDark ? CkColors.white70 : CkColors.black87,
                    ),
                  ),
                  const Spacer(),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      HugeIcons.strokeRoundedArrowDown01,
                      size: 15,
                      color: isDark ? CkColors.white38 : CkColors.black38,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── Collapsible rows ───────────────────────────────────────
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 220),
            crossFadeState: _expanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: const SizedBox.shrink(),
            secondChild: Container(
              decoration: BoxDecoration(
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.03)
                    : CkColors.neutral1000.withValues(alpha: 0.02),
                borderRadius:
                    const BorderRadius.vertical(bottom: Radius.circular(14)),
                border: Border(
                  left: BorderSide(color: dividerColor),
                  right: BorderSide(color: dividerColor),
                  bottom: BorderSide(color: dividerColor),
                ),
              ),
              child: Column(
                children: [
                  for (int i = 0; i < items.length; i++) ...[
                    if (i > 0)
                      Divider(height: 1, indent: 14, color: dividerColor),
                    _AboutRow(item: items[i], isDark: isDark),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Data model ────────────────────────────────────────────────────────────────
class _AboutItem {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;
  const _AboutItem({
    required this.icon,
    required this.label,
    required this.value,
    this.onTap,
  });
}

// ── Single row ────────────────────────────────────────────────────────────────
class _AboutRow extends StatelessWidget {
  final _AboutItem item;
  final bool isDark;
  const _AboutRow({required this.item, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: item.onTap,
      child: Container(
      color: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(
              item.icon,
              size: 15,
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.4)
                  : CkColors.neutral1000.withValues(alpha: 0.35),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.label,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.3,
                      color: isDark
                          ? CkColors.neutral0.withValues(alpha: 0.35)
                          : CkColors.neutral1000.withValues(alpha: 0.35),
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    item.value,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: isDark ? CkColors.white70 : CkColors.black87,
                    ),
                  ),
                ],
              ),
            ),
            if (item.onTap != null)
              Icon(
                HugeIcons.strokeRoundedArrowRight01,
                size: 14,
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.2)
                    : CkColors.neutral1000.withValues(alpha: 0.2),
              ),
          ],
        ),
      ),
    ),
    );
  }
}
