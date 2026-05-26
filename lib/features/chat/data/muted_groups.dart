import 'package:shared_preferences/shared_preferences.dart';

/// Local-only store for "Silenciar notificaciones" toggles on group chats.
///
/// Mute is a client-side preference: persisted via SharedPreferences and read
/// synchronously after [load] is called on app start. The chat provider checks
/// [isMuted] before firing the local notification + chime for incoming group
/// messages, and the in-chat menu uses [setMuted] to flip the flag.
class MutedGroups {
  static const _key = 'chat.muted_group_ids.v1';
  static final Set<int> _ids = <int>{};
  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_key) ?? const <String>[];
    _ids
      ..clear()
      ..addAll(raw.map(int.tryParse).whereType<int>());
    _loaded = true;
  }

  static bool isMuted(int conversationId) => _ids.contains(conversationId);

  static Future<void> setMuted(int conversationId, bool muted) async {
    if (muted) {
      _ids.add(conversationId);
    } else {
      _ids.remove(conversationId);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _key,
      _ids.map((e) => e.toString()).toList(),
    );
  }
}
