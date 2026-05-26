import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Two visual modes for collections of search results.
enum ViewMode { list, grid }

/// Stable identifier for a view-mode preference. Each [ViewModeContext] is a
/// distinct slot in [SharedPreferences].
class ViewModeContext {
  final String storageKey;
  final ViewMode defaultMode;

  const ViewModeContext._(this.storageKey, this.defaultMode);

  /// Service cards in `/search`. The 'grid' mode renders the IG-style
  /// feed (one post per row, full-width); list is the compact fallback.
  /// Default = grid because the feed is the primary discovery surface.
  static const services =
      ViewModeContext._('search.services', ViewMode.grid);

  /// Business cards in `/search`. Grid showcases logos & previews better.
  static const businesses =
      ViewModeContext._('search.businesses', ViewMode.grid);

  @override
  bool operator ==(Object other) =>
      other is ViewModeContext && other.storageKey == storageKey;

  @override
  int get hashCode => storageKey.hashCode;
}

class ViewModeNotifier
    extends FamilyNotifier<ViewMode, ViewModeContext> {
  @override
  ViewMode build(ViewModeContext arg) {
    _load(arg);
    return arg.defaultMode;
  }

  Future<void> _load(ViewModeContext ctx) async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(ctx.storageKey);
    if (stored == null) return;
    final restored = ViewMode.values.firstWhere(
      (m) => m.name == stored,
      orElse: () => ctx.defaultMode,
    );
    if (restored != state) state = restored;
  }

  Future<void> set(ViewMode mode) async {
    if (mode == state) return;
    state = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(arg.storageKey, mode.name);
  }

  void toggle() => set(state == ViewMode.list ? ViewMode.grid : ViewMode.list);
}

final viewModeProvider = NotifierProvider.family<ViewModeNotifier, ViewMode,
    ViewModeContext>(ViewModeNotifier.new);
