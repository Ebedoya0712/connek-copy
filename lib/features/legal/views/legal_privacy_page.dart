import 'package:flutter/material.dart';

class LegalPrivacyPage extends StatelessWidget {
  const LegalPrivacyPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text('Política de Privacidad'),
      ),
      body: Padding(
        padding: const EdgeInsets.only(top: 20),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
          child: Text(
            'Política de Privacidad\n\n'
            'En Connek protegemos tus datos y usamos la información necesaria para operar la plataforma.\n\n'
            '1) Datos que recopilamos\n'
            '- Datos de cuenta (nombre, correo y perfil).\n'
            '- Datos de uso para mejorar funciones, seguridad y rendimiento.\n\n'
            '2) Cómo usamos tus datos\n'
            '- Gestionar autenticación, reservas, mensajes y notificaciones.\n'
            '- Cumplir obligaciones legales y prevenir fraude.\n\n'
            '3) Compartición de datos\n'
            '- Solo con proveedores técnicos necesarios para operar el servicio.\n'
            '- No vendemos tu información personal.\n\n'
            '4) Seguridad\n'
            '- Aplicamos controles de acceso y protección de datos en tránsito y almacenamiento.\n\n'
            '5) Tus derechos\n'
            '- Puedes solicitar acceso, corrección o eliminación de datos según la normativa aplicable.\n\n'
            'Última actualización: 2026-03-01',
            style: theme.textTheme.bodyMedium,
          ),
        ),
      ),
      ),
    );
  }
}
