/// Context passed to the AI for intent parsing.
class AssistantContext {
  final String currentPath;
  final String userMode; // 'business' | 'client' | 'employee'
  final int? businessId;
  final int? clientId;
  final String language;

  const AssistantContext({
    this.currentPath = '/',
    this.userMode = 'client',
    this.businessId,
    this.clientId,
    this.language = 'es',
  });

  AssistantContext copyWith({
    String? currentPath,
    String? userMode,
    int? businessId,
    int? clientId,
    String? language,
  }) {
    return AssistantContext(
      currentPath: currentPath ?? this.currentPath,
      userMode: userMode ?? this.userMode,
      businessId: businessId ?? this.businessId,
      clientId: clientId ?? this.clientId,
      language: language ?? this.language,
    );
  }

  Map<String, dynamic> toJson() => {
    'current_screen': currentPath,
    'user_mode': userMode,
    'business_id': businessId,
    'client_id': clientId,
    'language': language,
  };
}
