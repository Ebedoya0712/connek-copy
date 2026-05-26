/// Enmascara PII (información personal identificable) antes de que un
/// log llegue a cualquier destino — consola, Sentry breadcrumbs,
/// Sentry events.
///
/// Última línea de defensa contra leaks accidentales. Si una clave
/// nueva de PII aparece en el repo (ej. nuevo identificador fiscal),
/// añadirla acá.
class LogFilter {
  /// Patrones de detección. Cada uno es `(matcher, replacement)`.
  /// Se aplican en orden — los más específicos primero.
  static final List<(RegExp, String Function(Match))> _patterns = [
    // JWT tokens (Authorization headers, Supabase tokens)
    (
      RegExp(r'eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}'),
      (_) => '<jwt:redacted>',
    ),
    // Bearer tokens en headers
    (
      RegExp(r'Bearer\s+[A-Za-z0-9_\-.~+/=]{20,}', caseSensitive: false),
      (_) => 'Bearer <redacted>',
    ),
    // Emails: m@d.tld -> m***@***.tld
    (
      RegExp(r'\b([a-zA-Z0-9._%+-])[a-zA-Z0-9._%+-]*@[a-zA-Z0-9.-]+\.([a-zA-Z]{2,})\b'),
      (m) => '${m.group(1)}***@***.${m.group(2)}',
    ),
    // Tarjetas de crédito (16 dígitos con o sin espacios/guiones)
    (
      RegExp(r'\b\d{4}[\s-]?\d{4}[\s-]?\d{4}[\s-]?(\d{4})\b'),
      (m) => '****-****-****-${m.group(1)}',
    ),
    // Teléfonos internacionales (+1 514 555 1234, +52 55 1234 5678, etc.)
    (
      RegExp(r'(\+?\d{1,3}[\s-]?)?\(?\d{3}\)?[\s-]?\d{3,4}[\s-]?\d{4}'),
      (_) => '<phone:redacted>',
    ),
  ];

  /// Aplica todos los patrones a `input` y devuelve el string limpio.
  /// Idempotente — aplicar dos veces no rompe los reemplazos.
  static String redact(String input) {
    var out = input;
    for (final (pattern, replace) in _patterns) {
      out = out.replaceAllMapped(pattern, replace);
    }
    return out;
  }

  /// Aplica `redact` a cada valor de un `Map<String, Object?>` que se
  /// vaya a usar como contexto/breadcrumb. Las claves no se tocan.
  static Map<String, Object?> redactMap(Map<String, Object?> input) {
    return input.map((k, v) {
      if (v is String) return MapEntry(k, redact(v));
      if (v is Map<String, Object?>) return MapEntry(k, redactMap(v));
      return MapEntry(k, v);
    });
  }
}
