import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/websocket_client.dart';
import 'package:connek_frontend/routes/app_router.dart' show rootNavigatorKey;
import '../models/assistant_state.dart';
import '../models/assistant_message.dart';
import '../services/assistant_stt_service.dart';
import '../services/assistant_tts_service.dart';
import '../services/assistant_api_service.dart';
import '../services/assistant_action_registry.dart';
import 'assistant_context_provider.dart';

/// Global assistant provider.
final assistantProvider =
    NotifierProvider<AssistantNotifier, AssistantState>(AssistantNotifier.new);

class AssistantNotifier extends Notifier<AssistantState> {
  late final AssistantSttService _stt;
  late final AssistantTtsService _tts;
  late final AssistantApiService _api;
  final List<AssistantMessage> _history = [];

  @override
  AssistantState build() {
    try {
      final apiService = ref.read(apiClientProvider);
      final socketsService = ref.read(maxVSocketsProvider);
      
      _stt = AssistantSttService();
      _tts = AssistantTtsService(apiService);
      _api = AssistantApiService(socketsService);

      ref.onDispose(() {
        _stt.dispose();
        _tts.dispose();
      });
    } catch (e) {
      debugPrint('AssistantProvider init error: $e');
      _stt = AssistantSttService();
    }

    return const AssistantIdle();
  }

  bool get isActive => state is! AssistantIdle;

  /// Toggle assistant on/off.
  void toggle() {
    if (isActive) {
      deactivate();
    } else {
      activate();
    }
  }

  /// Start listening.
  Future<void> activate() async {
    state = const AssistantListening();

    final context = ref.read(assistantContextProvider);
    final locale = context.language == 'en' ? 'en-US' : 'es-ES';

    await _stt.startListening(
      locale: locale,
      onPartial: (text) {
        if (state is AssistantListening) {
          state = AssistantListening(partialTranscript: text);
        }
      },
      onFinal: (text) {
        if (text.trim().isNotEmpty) {
          _processUserInput(text.trim());
        } else {
          state = const AssistantIdle();
        }
      },
      onError: (error) {
        debugPrint('Assistant STT error: $error');
        state = const AssistantIdle();
      },
    );
  }

  /// Stop and return to idle.
  void deactivate() {
    _stt.stopListening();
    _tts.stop();
    state = const AssistantIdle();
  }

  /// Process recognized text → parse intent → execute → speak response.
  Future<void> _processUserInput(String text) async {
    state = AssistantThinking(userText: text);

    // Add to history
    _history.add(AssistantMessage(role: 'user', text: text, timestamp: DateTime.now()));

    // Parse intent
    final context = ref.read(assistantContextProvider);
    final intent = await _api.parseIntent(
      text: text,
      context: context,
      history: _history.take(10).toList(),
    );

    // Add assistant response to history
    _history.add(AssistantMessage(
      role: 'assistant',
      text: intent.responseText,
      timestamp: DateTime.now(),
    ));

    if (intent.requiresConfirmation) {
      // Wait for user confirmation
      state = AssistantSpeaking(responseText: intent.responseText, pendingAction: intent);
      await _tts.speakLocal(intent.responseText);
      // Stay in speaking state — user can confirm or cancel
      return;
    }

    // Auto-execute
    state = AssistantSpeaking(responseText: intent.responseText);

    // Execute action
    if (intent.intent != 'general_question') {
      state = AssistantExecuting(description: intent.responseText);
      final router = GoRouter.of(rootNavigatorKey.currentContext!);
      // Note: we can't pass WidgetRef here directly — actions that need ref
      // should use the providers from the registry
      await AssistantActionRegistry.dispatch(intent, _DummyRef(), router);
    }

    // Speak and return to idle
    await _tts.speakLocal(intent.responseText);
    state = const AssistantIdle();
  }

  /// Confirm a pending action.
  Future<void> confirmAction() async {
    final current = state;
    if (current is! AssistantSpeaking || current.pendingAction == null) return;

    final intent = current.pendingAction!;
    state = AssistantExecuting(description: intent.responseText);

    final router = GoRouter.of(rootNavigatorKey.currentContext!);
    await AssistantActionRegistry.dispatch(intent, _DummyRef(), router);

    await _tts.speakLocal('Listo');
    state = const AssistantIdle();
  }

  /// Cancel a pending action.
  void cancelAction() {
    _tts.stop();
    state = const AssistantIdle();
  }

  /// Continue conversation after speaking (listen again).
  Future<void> continueConversation() async {
    await activate();
  }
}

/// Placeholder ref — actions that need Riverpod access should use
/// their own provider reads internally.
class _DummyRef implements WidgetRef {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
