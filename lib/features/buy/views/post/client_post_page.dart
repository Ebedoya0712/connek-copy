import 'package:flutter/material.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/layout.dart';

class ClientDashboardPost extends StatelessWidget {
  const ClientDashboardPost({super.key});

  @override
  Widget build(BuildContext context) {
    final inShell = context.findAncestorWidgetOfExactType<AppLayout>() != null;
    return Scaffold(
      appBar: inShell ? null : AppBar(title: const Text('New Post')),
      body: const SafeArea(child: Center(child: Text('Create a Post'))),
    );
  }
}
