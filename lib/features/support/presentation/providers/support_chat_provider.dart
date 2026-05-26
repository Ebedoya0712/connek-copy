import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/network/api_client.dart';
import '../../../chat/services/greg_ai_service.dart';
import '../../../chat/presentation/providers/greg_provider.dart'
    show currentClientIdProvider, currentBusinessIdProvider;

// ─────────────────────────────────────────────────────────────────────────────
// Support Chat State
// ─────────────────────────────────────────────────────────────────────────────

class SupportChatState {
  final List<Map<String, dynamic>> messages;
  final bool isLoading;
  final bool isStreaming;
  final String? streamingMessage;
  final String? error;

  const SupportChatState({
    this.messages = const [],
    this.isLoading = false,
    this.isStreaming = false,
    this.streamingMessage,
    this.error,
  });

  SupportChatState copyWith({
    List<Map<String, dynamic>>? messages,
    bool? isLoading,
    bool? isStreaming,
    String? streamingMessage,
    String? error,
    bool clearError = false,
    bool clearStreaming = false,
  }) {
    return SupportChatState(
      messages: messages ?? this.messages,
      isLoading: isLoading ?? this.isLoading,
      isStreaming: isStreaming ?? this.isStreaming,
      streamingMessage: clearStreaming ? null : (streamingMessage ?? this.streamingMessage),
      error: clearError ? null : (error ?? this.error),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Support Chat Notifier
// ─────────────────────────────────────────────────────────────────────────────

class SupportChatNotifier extends StateNotifier<SupportChatState> {
  final GregAIService _gregService;
  final Ref _ref;
  StreamSubscription? _streamSub;

  static const _prefsKey = 'support_chat_history';

  /// System prompt injected before each support conversation to give Greg
  /// the context that this is a support channel.
  static const _supportContext =
      'You are a helpful support assistant for the Connek platform. '
      'Your role is to help users with questions about using the app, '
      'troubleshoot problems, explain features, guide them through processes, '
      'and resolve any issues they encounter. '
      'Be concise, friendly, and solution-oriented. '
      'If you cannot resolve something, suggest contacting support@connek.com. '
      'Always respond in the same language the user writes in.';

  SupportChatNotifier(this._gregService, this._ref)
      : super(const SupportChatState()) {
    _loadMessages();
  }

  Future<void> _loadMessages() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null) {
        final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
        state = state.copyWith(messages: list);
      }
    } catch (e) {
      debugPrint('⚠️ Support: Error loading messages: $e');
    }
  }

  Future<void> _saveMessages() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(state.messages));
    } catch (e) {
      debugPrint('⚠️ Support: Error saving messages: $e');
    }
  }

  Future<void> sendMessage(String content) async {
    if (content.trim().isEmpty) return;
    if (state.isStreaming) return;

    // Add user message
    final userMsg = {
      'role': 'user',
      'content': content.trim(),
      'timestamp': DateTime.now().toIso8601String(),
    };

    state = state.copyWith(
      messages: [...state.messages, userMsg],
      isLoading: true,
      isStreaming: true,
      clearError: true,
      clearStreaming: true,
    );
    _saveMessages();

    try {
      final clientId = await _ref.read(currentClientIdProvider.future);
      final businessId = await _ref.read(currentBusinessIdProvider.future);

      if (clientId == null) {
        state = state.copyWith(
          isLoading: false,
          isStreaming: false,
          error: 'No se pudo identificar tu cuenta.',
        );
        return;
      }

      // Build conversation history with support context
      final history = <Map<String, String>>[
        {'role': 'system', 'content': _supportContext},
        ...state.messages.map((m) => {
              'role': m['role'] as String,
              'content': m['content'] as String,
            }),
      ];

      // Use the same Greg AI service but with support context
      final stream = _gregService.sendMessageStream(
        '$_supportContext\n\nUser message: ${content.trim()}',
        clientId,
        clientId, // Self-chat for support
        businessId: businessId,
        conversationHistory: history,
      );

      _streamSub?.cancel();
      _streamSub = stream.listen(
        (chunk) {
          state = state.copyWith(
            streamingMessage: chunk,
            isLoading: false,
          );
        },
        onDone: () {
          final finalMsg = state.streamingMessage;
          if (finalMsg != null && finalMsg.isNotEmpty) {
            final assistantMsg = {
              'role': 'assistant',
              'content': finalMsg,
              'timestamp': DateTime.now().toIso8601String(),
            };
            state = state.copyWith(
              messages: [...state.messages, assistantMsg],
              isStreaming: false,
              clearStreaming: true,
            );
            _saveMessages();
          } else {
            state = state.copyWith(isStreaming: false, clearStreaming: true);
          }
        },
        onError: (e) {
          state = state.copyWith(
            isLoading: false,
            isStreaming: false,
            error: 'Error: $e',
            clearStreaming: true,
          );
        },
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        isStreaming: false,
        error: 'Error de conexión: $e',
      );
    }
  }

  void clearConversation() {
    state = const SupportChatState();
    _saveMessages();
  }

  void clearError() {
    state = state.copyWith(clearError: true);
  }

  void stopStreaming() {
    _streamSub?.cancel();
    final partial = state.streamingMessage;
    if (partial != null && partial.isNotEmpty) {
      final msg = {
        'role': 'assistant',
        'content': partial,
        'timestamp': DateTime.now().toIso8601String(),
      };
      state = state.copyWith(
        messages: [...state.messages, msg],
        isStreaming: false,
        clearStreaming: true,
      );
      _saveMessages();
    } else {
      state = state.copyWith(isStreaming: false, clearStreaming: true);
    }
  }

  @override
  void dispose() {
    _streamSub?.cancel();
    super.dispose();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Provider
// ─────────────────────────────────────────────────────────────────────────────

final supportChatProvider =
    StateNotifierProvider<SupportChatNotifier, SupportChatState>((ref) {
  final apiService = ref.watch(apiClientProvider);
  final gregService = GregAIService(apiService);
  return SupportChatNotifier(gregService, ref);
});
