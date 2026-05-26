import 'package:shared_preferences/shared_preferences.dart';

/// Local-only "cleared chat" timestamps. WhatsApp's "Vaciar chat" hides every
/// message older than the moment you tap it — but only for the device that
/// invoked it. Other group members keep seeing the full history.
///
/// We store a UTC ISO timestamp per conversationId; the chat page filters
/// out any message with `created_at <= cleared_at`. Sending a new message
/// after clearing is unaffected because the new row has `created_at > now`.
class ClearedChatsStore {
  static const _key = 'chat.cleared_at.v1'; // map<convId, isoTimestamp>
  static final Map<int, DateTime> _cache = <int, DateTime>{};
  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_key) ?? const <String>[];
    _cache.clear();
    for (final entry in raw) {
      final ix = entry.indexOf('|');
      if (ix <= 0) continue;
      final id = int.tryParse(entry.substring(0, ix));
      final ts = DateTime.tryParse(entry.substring(ix + 1));
      if (id != null && ts != null) _cache[id] = ts;
    }
    _loaded = true;
  }

  static DateTime? get(int conversationId) => _cache[conversationId];

  static Future<void> clearAt(int conversationId, [DateTime? at]) async {
    final ts = at ?? DateTime.now().toUtc();
    _cache[conversationId] = ts;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _key,
      _cache.entries
          .map((e) => '${e.key}|${e.value.toIso8601String()}')
          .toList(),
    );
  }

  static Future<void> reset(int conversationId) async {
    _cache.remove(conversationId);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _key,
      _cache.entries
          .map((e) => '${e.key}|${e.value.toIso8601String()}')
          .toList(),
    );
  }
}
