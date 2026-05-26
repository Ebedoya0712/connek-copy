import 'package:intl/date_symbol_data_local.dart';

/// Carga datos de locale para `DateFormat` en los idiomas soportados.
///
/// Sin esto, cualquier `DateFormat('dd MMM', 'fr')` (o 'ru') tira
/// `Locale data has not been initialized` en runtime al primer
/// formateo. Se ejecuta en paralelo (Future.wait) porque cada locale
/// es independiente.
class LocaleBootstrap {
  static Future<void> init() async {
    await Future.wait([
      initializeDateFormatting('es', null),
      initializeDateFormatting('en', null),
      initializeDateFormatting('fr', null),
      initializeDateFormatting('ru', null),
    ]);
  }
}
