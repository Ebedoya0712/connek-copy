import 'package:flutter/material.dart';

class LegalTermsPage extends StatelessWidget {
  const LegalTermsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text('Términos de Servicio'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Text(
            'Términos de Servicio\n\n'
            'Al usar Connek, aceptas estas condiciones de uso.\n\n'
            '1) Uso de la plataforma\n'
            '- Debes usar la app de forma legal y conforme a estos términos.\n\n'
            '2) Cuenta y seguridad\n'
            '- Eres responsable de mantener la seguridad de tus credenciales y dispositivo.\n\n'
            '3) Reservas y pagos\n'
            '- Las reservas, precios y pagos pueden depender de cada negocio y sus políticas.\n\n'
            '4) Cancelaciones y reembolsos\n'
            '- Se aplican según las condiciones del servicio contratado y reglas vigentes.\n\n'
            '5) Limitación de responsabilidad\n'
            '- Connek actúa como plataforma de conexión entre clientes y negocios.\n\n'
            '6) Cambios en los términos\n'
            '- Podemos actualizar estos términos y notificaremos cambios relevantes en la app.\n\n'
            'Última actualización: 2026-03-01',
            style: theme.textTheme.bodyMedium,
          ),
        ),
      ),
    );
  }
}
