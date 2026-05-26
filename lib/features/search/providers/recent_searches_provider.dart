import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kStorageKey = 'connek.search.recent_v1';
const _kMaxRecent = 6;

class RecentSearchesNotifier extends Notifier<List<String>> {
  @override
  List<String> build() {
    _load();
    return const [];
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getStringList(_kStorageKey) ?? const [];
    if (stored.isEmpty) return;
    state = stored;
  }

  Future<void> add(String raw) async {
    final query = raw.trim();
    if (query.length < 2) return;

    final lowered = query.toLowerCase();
    final next = [
      query,
      ...state.where((q) => q.toLowerCase() != lowered),
    ].take(_kMaxRecent).toList(growable: false);

    if (_listEquals(next, state)) return;
    state = next;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kStorageKey, next);
  }

  Future<void> remove(String query) async {
    final lowered = query.toLowerCase();
    final next = state
        .where((q) => q.toLowerCase() != lowered)
        .toList(growable: false);
    if (_listEquals(next, state)) return;
    state = next;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kStorageKey, next);
  }

  Future<void> clear() async {
    if (state.isEmpty) return;
    state = const [];
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kStorageKey);
  }
}

bool _listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

final recentSearchesProvider =
    NotifierProvider<RecentSearchesNotifier, List<String>>(
        RecentSearchesNotifier.new);
