import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/ui/componentes/widgets/side_menu.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class TestPage extends StatelessWidget {
  const TestPage({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral50,
      body: SafeArea(
        child: Stack(
          children: [
            const SideMenu(),
            Positioned(
              bottom: 24,
              right: 24,
              child: FloatingActionButton(
                onPressed: () => context.go('/'),
                backgroundColor: Colors.redAccent,
                child: const Icon(Icons.home, color: CkColors.neutral0),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
