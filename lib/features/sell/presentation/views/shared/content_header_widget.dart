import 'package:flutter/material.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';

class ContentHeaderWidget extends StatelessWidget {
  final String title;
  final String subtitle;
  const ContentHeaderWidget({
    super.key,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(0, 0, 0, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: isDark ? CkColors.neutral0 : CkColors.neutral800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: CkColors.neutral500),
          ),
        ],
      ),
    );
  }
}
