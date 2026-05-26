import 'package:flutter/material.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # ContactBadge
///
/// Badge pequeño tipo "NEW LEAD", "REGISTERED", "VIP" para diferenciar
/// items en una lista uniforme (en vez de partirla en secciones).
///
/// Estilo: pill chico con color de tint del status (verde para NEW,
/// azul para REGISTERED, gris para INACTIVE, etc.). Uppercase con
/// tracking.
///
/// ## Uso
///
/// ```dart
/// ContactBadge(label: 'NEW LEAD', color: CkColors.success500);
/// ContactBadge(label: 'REGISTERED', color: CkColors.info500);
/// ```
class ContactBadge extends StatelessWidget {
  final String label;
  final Color color;

  /// Tamaño del texto. Default 10.
  final double fontSize;

  const ContactBadge({
    super.key,
    required this.label,
    required this.color,
    this.fontSize = 10,
  });

  /// Variante built-in para leads no vistos.
  factory ContactBadge.newLead({String label = 'NEW'}) =>
      ContactBadge(label: label, color: CkColors.success500);

  /// Variante built-in para clientes registrados en la app.
  factory ContactBadge.registered({String label = 'REGISTRADO'}) =>
      ContactBadge(label: label, color: CkColors.info500);

  /// Variante built-in para items con proposal abierta.
  factory ContactBadge.proposalSent({String label = 'PROPUESTA'}) =>
      ContactBadge(label: label, color: CkColors.secondary500);

  /// Variante built-in para clientes VIP.
  factory ContactBadge.vip({String label = 'VIP'}) =>
      ContactBadge(label: label, color: CkColors.warning500);

  /// Tipo: este contacto es un **LEAD** (potencial cliente que aún
  /// no se confirmó). Color purple (`#8B5CF6`).
  factory ContactBadge.lead({String label = 'LEAD'}) =>
      ContactBadge(label: label, color: CkColors.secondary500);

  /// Tipo: este contacto es un **CLIENT** (cliente confirmado del
  /// negocio). Color indigo (`#6366F1`).
  factory ContactBadge.client({String label = 'CLIENT'}) =>
      ContactBadge(label: label, color: CkColors.primary500);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: color.withValues(alpha: 0.30),
          width: 0.5,
        ),
      ),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          height: 1.0,
        ),
      ),
    );
  }
}
