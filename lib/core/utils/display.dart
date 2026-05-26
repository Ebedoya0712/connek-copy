import 'package:intl/intl.dart';

/// Formats a [DateTime] as a localized long date.
/// e.g. "March 24, 2026" (en), "24 de marzo de 2026" (es).
///
/// Pass a [locale] string like 'en', 'es', 'fr', 'ru'.
/// Defaults to 'en' if omitted.
String formatDisplayDate(DateTime date, {String locale = 'en'}) {
  return DateFormat.yMMMMd(locale).format(date);
}

/// Formats a duration given in [minutes] as a compact human string.
///
/// * `< 60`  → `"30m"`
/// * `≥ 60`  → `"1h30m"`  (hours + remaining minutes)
/// * `≥ 1440` (24h) → `"1d2h"` (days + remaining hours, hours rounded down)
///
/// Returns `"0m"` for zero or negative values.
String formatDisplayDuration(int minutes) {
  if (minutes <= 0) return '0m';

  final days = minutes ~/ (60 * 24);
  final remainingAfterDays = minutes % (60 * 24);
  final hours = remainingAfterDays ~/ 60;
  final mins = remainingAfterDays % 60;

  if (days > 0) {
    return hours > 0 ? '${days}d${hours}h' : '${days}d';
  }
  if (hours > 0) {
    return mins > 0 ? '${hours}h${mins}m' : '${hours}h';
  }
  return '${mins}m';
}

/// Formats an amount in cents as a dollar string with two decimals.
/// e.g. `12345` → `"$123.45"`, `0` → `"$0.00"`.
String formatCentsToDollars(int cents) {
  final dollars = cents / 100.0;
  return '\$${dollars.toStringAsFixed(2)}';
}

/// Formats a Canadian address from its parts into a pretty display string.
///
/// e.g. "3440 Rue Jean-Talon Est, Montréal, QC H2A 1W9"
///
/// [line1] is the street address (required).
/// [line2] is an optional second line (apt, suite, etc.).
/// [city], [state], [postalCode] are the remaining parts.
String formatDisplayAddress({
  required String line1,
  String? line2,
  String? city,
}) {
  final parts = <String>[line1];
  if (line2 != null && line2.trim().isNotEmpty) {
    parts.add(line2.trim());
  }
  if (city != null && city.trim().isNotEmpty) {
    parts.add(city.trim());
  }
  return parts.join(', ');
}
