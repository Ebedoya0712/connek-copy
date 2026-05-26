import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../features/auth/providers/accounts_provider.dart';

/// Set of client_ids currently online. Powered by Supabase Realtime Presence.
final onlineClientIdsProvider =
    NotifierProvider<_PresenceNotifier, Set<int>>(_PresenceNotifier.new);

class _PresenceNotifier extends Notifier<Set<int>> {
  RealtimeChannel? _channel;

  @override
  Set<int> build() {
    final clientId = ref.watch(clientIdProvider);

    ref.onDispose(() {
      _disposeChannel();
    });

    if (clientId != null) {
      _subscribe(clientId);
    } else {
      _disposeChannel();
    }

    return <int>{};
  }

  void _subscribe(int myClientId) {
    _disposeChannel();
    final supabase = Supabase.instance.client;
    final channel = supabase.channel(
      'clients:presence',
      opts: const RealtimeChannelConfig(key: ''),
    );

    channel
        .onPresenceSync((_) => _refreshFromPresence(channel))
        .onPresenceJoin((_) => _refreshFromPresence(channel))
        .onPresenceLeave((_) => _refreshFromPresence(channel))
        .subscribe((status, [error]) async {
      if (status == RealtimeSubscribeStatus.subscribed) {
        try {
          await channel.track({
            'client_id': myClientId,
            'online_at': DateTime.now().toIso8601String(),
          });
        } catch (e) {
          debugPrint('[Presence] track failed: $e');
        }
      }
    });

    _channel = channel;
  }

  void _refreshFromPresence(RealtimeChannel channel) {
    try {
      final presenceState = channel.presenceState();
      final ids = <int>{};
      for (final entry in presenceState) {
        for (final presence in entry.presences) {
          final payload = presence.payload;
          final raw = payload['client_id'];
          final id = raw is num ? raw.toInt() : int.tryParse('$raw');
          if (id != null) ids.add(id);
        }
      }
      state = ids;
    } catch (e) {
      debugPrint('[Presence] refresh error: $e');
    }
  }

  void _disposeChannel() {
    final ch = _channel;
    if (ch == null) return;
    try {
      Supabase.instance.client.removeChannel(ch);
    } catch (_) {}
    _channel = null;
  }
}
