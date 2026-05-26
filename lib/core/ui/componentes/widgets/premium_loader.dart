import 'package:flutter/material.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class PremiumLoadingScreen extends StatelessWidget {
  const PremiumLoadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CkColors.neutral0,
      body: Center(
        child: Image.asset(
          'assets/images/conneck_logo_dark.png',
          width: 120,
        ),
      ),
    );
  }
}
