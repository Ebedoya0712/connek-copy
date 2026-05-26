import 'assistant_intent.dart';

/// State machine for the assistant.
sealed class AssistantState {
  const AssistantState();
}

class AssistantIdle extends AssistantState {
  const AssistantIdle();
}

class AssistantListening extends AssistantState {
  final String partialTranscript;
  const AssistantListening({this.partialTranscript = ''});
}

class AssistantThinking extends AssistantState {
  final String userText;
  const AssistantThinking({required this.userText});
}

class AssistantSpeaking extends AssistantState {
  final String responseText;
  final AssistantIntent? pendingAction;
  const AssistantSpeaking({required this.responseText, this.pendingAction});
}

class AssistantExecuting extends AssistantState {
  final String description;
  const AssistantExecuting({required this.description});
}

class AssistantError extends AssistantState {
  final String message;
  const AssistantError({required this.message});
}
