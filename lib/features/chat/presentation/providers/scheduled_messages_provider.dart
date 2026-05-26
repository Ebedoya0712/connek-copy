import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../features/auth/providers/accounts_provider.dart';

class ScheduledMessage {
  final int id;
  final int conversationId;
  final int sender;
  final int receiver;
  final bool senderClient;
  final String content;
  final String contentType;
  final DateTime runAt;
  final DateTime? sentAt;
  final DateTime? cancelledAt;
  final DateTime createdAt;

  const ScheduledMessage({
    required this.id,
    required this.conversationId,
    required this.sender,
    required this.receiver,
    required this.senderClient,
    required this.content,
    required this.contentType,
    required this.runAt,
    required this.createdAt,
    this.sentAt,
    this.cancelledAt,
  });

  bool get isPending => sentAt == null && cancelledAt == null;

  factory ScheduledMessage.fromJson(Map<String, dynamic> json) {
    DateTime? tryParse(dynamic v) =>
        v == null ? null : DateTime.tryParse(v.toString());
    return ScheduledMessage(
      id: (json['id'] as num).toInt(),
      conversationId: (json['conversation_id'] as num).toInt(),
      sender: (json['sender'] as num).toInt(),
      receiver: (json['receiver'] as num).toInt(),
      senderClient: json['sender_client'] == true,
      content: (json['content'] ?? '').toString(),
      contentType: (json['content_type'] ?? 'text').toString(),
      runAt: tryParse(json['run_at']) ?? DateTime.now(),
      sentAt: tryParse(json['sent_at']),
      cancelledAt: tryParse(json['cancelled_at']),
      createdAt: tryParse(json['created_at']) ?? DateTime.now(),
    );
  }
}

/// Pending scheduled messages for the current user (as sender).
final pendingScheduledMessagesProvider =
    FutureProvider.autoDispose<List<ScheduledMessage>>((ref) async {
  final clientId = ref.watch(clientIdProvider);
  if (clientId == null) return const [];

  final res = await Supabase.instance.client
      .from('scheduled_messages')
      .select()
      .eq('sender', clientId)
      .isFilter('sent_at', null)
      .isFilter('cancelled_at', null)
      .order('run_at', ascending: true);

  return (res as List)
      .map((e) => ScheduledMessage.fromJson(e as Map<String, dynamic>))
      .toList();
});

class ScheduledMessagesRepository {
  ScheduledMessagesRepository(this._ref);
  final Ref _ref;

  SupabaseClient get _sb => Supabase.instance.client;

  Future<ScheduledMessage> schedule({
    required int conversationId,
    required int receiver,
    required String content,
    required DateTime runAt,
    String contentType = 'text',
  }) async {
    final senderId = _ref.read(clientIdProvider);
    if (senderId == null) {
      throw StateError('No client_id available to schedule message');
    }
    final now = DateTime.now();
    final scheduledFor = runAt.isBefore(now.add(const Duration(seconds: 30)))
        ? now.add(const Duration(seconds: 30))
        : runAt;

    final inserted = await _sb
        .from('scheduled_messages')
        .insert({
          'conversation_id': conversationId,
          'sender': senderId,
          'receiver': receiver,
          'sender_client': true,
          'content': content,
          'content_type': contentType,
          'run_at': scheduledFor.toUtc().toIso8601String(),
        })
        .select()
        .single();

    _ref.invalidate(pendingScheduledMessagesProvider);
    return ScheduledMessage.fromJson(inserted);
  }

  Future<void> cancel(int id) async {
    await _sb
        .from('scheduled_messages')
        .update({'cancelled_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', id);
    _ref.invalidate(pendingScheduledMessagesProvider);
  }

  Future<void> reschedule(int id, DateTime newRunAt) async {
    await _sb
        .from('scheduled_messages')
        .update({'run_at': newRunAt.toUtc().toIso8601String()})
        .eq('id', id);
    _ref.invalidate(pendingScheduledMessagesProvider);
  }
}

final scheduledMessagesRepositoryProvider =
    Provider<ScheduledMessagesRepository>((ref) {
  return ScheduledMessagesRepository(ref);
});

/// Debug helper so we can surface errors from the sheet.
void debugScheduled(String msg) {
  if (kDebugMode) debugPrint('[scheduled_messages] $msg');
}
