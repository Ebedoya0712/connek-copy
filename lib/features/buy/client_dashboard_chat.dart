import 'package:flutter/material.dart';
import '../../core/ui/componentes/widgets/layout.dart';

class ClientDashboardChat extends StatelessWidget {
  const ClientDashboardChat({super.key});

  @override
  Widget build(BuildContext context) {
    final inShell = context.findAncestorWidgetOfExactType<AppLayout>() != null;
    return Scaffold(
      appBar: inShell ? null : AppBar(title: const Text('Support Chat')),
      body: const SafeArea(child: Center(child: Text('Chat with Support/Business'))),
    );
  }
}
