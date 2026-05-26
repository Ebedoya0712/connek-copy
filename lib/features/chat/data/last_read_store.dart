import 'package:shared_preferences/shared_preferences.dart';

/// Local-only "last seen" timestamp per conversation, used to compute the
/// unread badge count on the chat list. This is per-device since the schema
/// doesn't track per-user read receipts on group messages — each device
/// remembers when its user last opened a given chat.
class LastReadStore {
  static const _key = 'chat.last_read_at.v1'; // map<convId, isoTimestamp>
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

  static Future<void> markRead(int conversationId, [DateTime? at]) async {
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
}
