import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Provider that manages the typing state for a specific conversation
final typingIndicatorProvider =
    NotifierProviderFamily<TypingIndicatorNotifier, bool, int>(
  TypingIndicatorNotifier.new,
);

class TypingIndicatorNotifier extends FamilyNotifier<bool, int> {
  RealtimeChannel? _channel;
  Timer? _typingTimer;

  @override
  bool build(int arg) {
    // arg is conversationId
    _initChannel();
    ref.onDispose(() {
      _channel?.unsubscribe();
      _typingTimer?.cancel();
    });
    return false;
  }

  void _initChannel() {
    final supabase = Supabase.instance.client;
    _channel = supabase.channel('typing:conv_$arg');

    _channel!
        .onBroadcast(
          event: 'typing',
          callback: (payload) {
            // Ignore my own typing events if possible (could pass sender_id in payload)
            final isTyping = payload['is_typing'] == true;
            
            // Only update if changed
            if (state != isTyping) {
              state = isTyping;
            }

            // Auto turn off after 3 seconds if no more events
            if (isTyping) {
              _typingTimer?.cancel();
              _typingTimer = Timer(const Duration(seconds: 3), () {
                state = false;
              });
            } else {
              _typingTimer?.cancel();
            }
          },
        )
        .subscribe();
  }

  void sendTypingEvent(bool isTyping) {
    _channel?.sendBroadcastMessage(
      event: 'typing',
      payload: {'is_typing': isTyping},
    );
  }
}
