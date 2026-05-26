import 'package:flutter/material.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/layout.dart';

class CheckoutResume extends StatelessWidget {
  const CheckoutResume({super.key});

  @override
  Widget build(BuildContext context) {
    final inShell = context.findAncestorWidgetOfExactType<AppLayout>() != null;
    return Scaffold(
      appBar: inShell ? null : AppBar(title: const Text('Checkout Summary')),
      body: const SafeArea(child: Center(child: Text('Checkout Details'))),
    );
  }
}
