/// IDs de canales de notificaciones FCM (Android) y categorias APNs
/// (iOS). **Una sola fuente de verdad** para que crear y consumir el
/// canal usen exactamente el mismo string — evita el bug donde un
/// canal se crea con `'connek_chat'` y el push referencia
/// `'connek_chats'` y la notificación no se ve.
class NotificationChannels {
  NotificationChannels._();

  // ── Android channel IDs ─────────────────────────────────────────
  /// Canal por defecto para notificaciones genéricas del sistema.
  static const String defaultChannel = 'default';

  /// Mensajes de chat 1:1 y grupales.
  static const String chat = 'chat';

  /// Reservas: confirmaciones, cambios, cancelaciones.
  static const String bookings = 'bookings';

  /// Llamadas entrantes (full-screen).
  static const String calls = 'calls';

  /// Pagos / facturas / wallet.
  static const String payments = 'payments';

  /// Marketing / engagement (low priority).
  static const String marketing = 'marketing';

  /// Sistema: errores, mantenimiento, anuncios oficiales.
  static const String system = 'system';

  /// Tareas asignadas / actualizaciones de tareas (employee).
  static const String tasks = 'tasks';
}
