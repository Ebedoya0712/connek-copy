/// Parsed intent from the AI backend.
class AssistantIntent {
  final String intent;
  final Map<String, dynamic> params;
  final String responseText;
  final bool requiresConfirmation;
  final double confidence;

  const AssistantIntent({
    required this.intent,
    this.params = const {},
    required this.responseText,
    this.requiresConfirmation = false,
    this.confidence = 1.0,
  });

  factory AssistantIntent.fromJson(Map<String, dynamic> json) {
    return AssistantIntent(
      intent: json['intent'] as String? ?? 'unknown',
      params: json['params'] as Map<String, dynamic>? ?? {},
      responseText: json['response_text'] as String? ?? '',
      requiresConfirmation: json['requires_confirmation'] as bool? ?? false,
      confidence: (json['confidence'] as num?)?.toDouble() ?? 1.0,
    );
  }
}

/// Result of executing an action.
class ActionResult {
  final bool success;
  final String message;
  final Map<String, dynamic>? data;

  const ActionResult({required this.success, required this.message, this.data});

  factory ActionResult.ok([String message = 'Done']) =>
      ActionResult(success: true, message: message);

  factory ActionResult.fail(String message) =>
      ActionResult(success: false, message: message);
}
