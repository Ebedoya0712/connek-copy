import 'package:flutter/material.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';

class HeaderText extends StatelessWidget {
  final String text;
  const HeaderText(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(fontFamily: 'GoogleSansFlex', 
        fontSize: AppTypography.text2xl,
        fontWeight: AppTypography.bold,
        color: Theme.of(context).colorScheme.onSurface,
      ),
    );
  }
}
