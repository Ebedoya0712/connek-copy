/// A single turn in the conversation history.
class AssistantMessage {
  final String role; // 'user' | 'assistant'
  final String text;
  final DateTime timestamp;

  const AssistantMessage({
    required this.role,
    required this.text,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
    'role': role,
    'text': text,
  };
}
