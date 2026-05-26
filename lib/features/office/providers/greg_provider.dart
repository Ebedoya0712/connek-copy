import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/models/greg_model.dart';
import '../../../features/auth/providers/accounts_provider.dart';
import '../../../core/network/api_client.dart';
import '../services/greg_service.dart';

// Model — single row in the `messages_test` table. Mirrors `ChatMessage`
// from chat_provider but for the Greg test sandbox. `id < 0` flags an
// optimistic message that hasn't yet been persisted by the backend; the
// stream merger reconciles by content+sender once the real INSERT lands
// via Supabase Realtime.
class GregTestMessage {
  final int id;
  final String sessionId;
  final String content;
  final String contentType;
  final bool senderBusiness;
  final DateTime createdAt;

  GregTestMessage({
    required this.id,
    required this.sessionId,
    required this.content,
    required this.contentType,
    required this.senderBusiness,
    required this.createdAt,
  });

  bool get isOptimistic => id < 0;

  factory GregTestMessage.fromJson(Map<String, dynamic> json) {
    return GregTestMessage(
      id: (json['id'] as num).toInt(),
      sessionId: json['session_id'] as String,
      content: (json['content'] ?? '') as String,
      contentType: (json['content_type'] ?? 'text') as String,
      senderBusiness: json['sender_business'] == true,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

// Service Provider
final gregServiceProvider = Provider<GregService>((ref) {
  final apiService = ref.watch(apiClientProvider);
  return GregService(apiService);
});

// State definitions
abstract class GregState {}

class GregInitial extends GregState {}

class GregLoading extends GregState {}

class GregLoaded extends GregState {
  final GregModel greg;
  GregLoaded(this.greg);
}

class GregError extends GregState {
  final String message;
  GregError(this.message);
}

// Notifier
class GregNotifier extends Notifier<GregState> {
  static const _debug = true;

  // Per-session message streams + caches for the Greg test sandbox. Mirrors
  // `chat_provider`'s `_messagesControllers` / `_localMessagesCache`. Keyed by
  // session_id (the string we generate in `greg_test_chat_page`).
  final Map<String, StreamController<List<GregTestMessage>>>
      _testMessagesControllers = {};
  final Map<String, List<GregTestMessage>> _localTestMessagesCache = {};
  final Map<String, StreamSubscription> _testMessagesSubs = {};

  SupabaseClient get _supabase => Supabase.instance.client;

  void _log(String msg) {
    if (_debug) debugPrint('[GregProvider] $msg');
  }

  /// Returns a broadcast stream of the messages for [sessionId], ordered
  /// newest → oldest. Mirrors `chat_provider.getMessagesStream`:
  /// - Subscribes to Supabase Realtime on `messages_test` filtered by
  ///   `session_id`.
  /// - Merges remote rows with any optimistic local entries (id < 0) that
  ///   haven't been confirmed yet (matched by content + sender_business).
  /// - Caches the latest combined list so the UI can re-open the page
  ///   without losing optimistic state.
  Stream<List<GregTestMessage>> getTestMessagesStream(String sessionId) {
    if (_testMessagesControllers.containsKey(sessionId)) {
      return _testMessagesControllers[sessionId]!.stream;
    }

    final controller = StreamController<List<GregTestMessage>>.broadcast();
    _testMessagesControllers[sessionId] = controller;

    final supabaseStream = _supabase
        .from('messages_test')
        .stream(primaryKey: ['id'])
        .eq('session_id', sessionId)
        .order('created_at', ascending: false)
        .map((rows) =>
            rows.map((e) => GregTestMessage.fromJson(e)).toList());

    final sub = supabaseStream.listen((remoteMessages) {
      _log('messages_test stream($sessionId): ${remoteMessages.length} rows');
      final localMsgs = _localTestMessagesCache[sessionId] ?? [];

      final stillOptimistic = localMsgs.where((m) =>
          m.isOptimistic &&
          !remoteMessages.any((rm) =>
              rm.content == m.content &&
              rm.senderBusiness == m.senderBusiness)).toList();

      final combined = [...stillOptimistic, ...remoteMessages];
      combined.sort((a, b) => b.createdAt.compareTo(a.createdAt));

      _localTestMessagesCache[sessionId] = combined;
      if (!controller.isClosed) controller.add(combined);
    }, onError: (e) {
      _log('messages_test stream error for $sessionId: $e');
    });

    _testMessagesSubs[sessionId] = sub;

    controller.onCancel = () {
      sub.cancel();
      _testMessagesSubs.remove(sessionId);
      _testMessagesControllers.remove(sessionId);
      // keep cache so reopen-after-cancel is instant.
    };

    return controller.stream;
  }

  /// Optimistically add a message to the local cache for [sessionId]. The
  /// caller passes a [GregTestMessage] with a negative `id` (e.g.
  /// `-DateTime.now().millisecondsSinceEpoch`). When the backend INSERTs
  /// the real row to `messages_test`, Realtime delivers it and the stream
  /// merger drops the optimistic copy.
  void addOptimisticTestMessage(String sessionId, GregTestMessage msg) {
    final cur = _localTestMessagesCache[sessionId] ?? [];
    final combined = [msg, ...cur];
    combined.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    _localTestMessagesCache[sessionId] = combined;
    final controller = _testMessagesControllers[sessionId];
    if (controller != null && !controller.isClosed) {
      controller.add(combined);
    }
  }

  @override
  GregState build() {
    final biz = ref.watch(activeBusinessProvider);
    if (biz != null) {
      Future.microtask(() => _autoLoad(biz.id));
    }
    return GregInitial();
  }

  Future<void> _autoLoad(int businessId) async {
    if (state is GregLoaded || state is GregLoading) return;
    await loadGreg(businessId);
  }

  Future<void> loadGreg(int businessId) async {
    state = GregLoading();
    _log('Loading Greg for business $businessId...');
    try {
      final service = ref.read(gregServiceProvider);
      final greg = await service.getGregByBusinessId(businessId);
      if (greg != null) {
        _log('Greg loaded for business $businessId');
        state = GregLoaded(greg);
      } else {
        _log('No Greg found for business $businessId');
        state = GregError("Greg configuration not found for this business.");
      }
    } catch (e) {
      _log('Error loading Greg: $e');
      state = GregError(e.toString());
    }
  }

  Future<bool> pollGregUntil(
    int businessId,
    bool Function(GregModel) condition,
  ) async {
    const maxAttempts = 5;
    const interval = Duration(seconds: 3);

    for (int i = 0; i < maxAttempts; i++) {
      _log('Poll attempt ${i + 1}/$maxAttempts for business $businessId');
      final service = ref.read(gregServiceProvider);
      final greg = await service.getGregByBusinessId(businessId);
      if (greg != null && condition(greg)) {
        _log('Poll condition met');
        state = GregLoaded(greg);
        return true;
      }
      if (i < maxAttempts - 1) await Future.delayed(interval);
    }
    _log('Poll timed out, loading latest state');
    await loadGreg(businessId);
    return false;
  }

  Future<void> updateGreg(GregModel updatedGreg) async {
    try {
      final service = ref.read(gregServiceProvider);
      await service.updateGreg(updatedGreg);
      state = GregLoaded(updatedGreg); // Optimistic update
    } catch (e) {
      _log('updateGreg failed: $e');
      rethrow;
    }
  }
}

// State Provider
final gregProvider = NotifierProvider<GregNotifier, GregState>(
  GregNotifier.new,
);
