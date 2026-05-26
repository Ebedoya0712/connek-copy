import 'dart:convert';

class LuciAgent {
  final int id;
  final int businessId;
  final bool active;
  final String name;
  final String language;
  final String personality;
  final String? customPrompt;
  final String voiceType;
  final String? voiceId;
  final String? voiceName;
  final double voiceStability;
  final double voiceSimilarity;
  final double voiceStyle;
  final bool voiceSpeakerBoost;
  final List<String> keyQuestions;
  final List<String> extractFields;
  final bool canCreateLead;
  final bool canCreateBooking;
  final bool canSendMessage;
  final int maxDurationMinutes;
  final String? elevenlabsAgentId;
  final String? clonedVoiceAudioUrl;
  final List<Map<String, dynamic>> knowledgeBase;

  LuciAgent({
    required this.id,
    required this.businessId,
    this.active = false,
    this.name = 'Luci',
    this.language = 'es',
    this.personality = 'friendly',
    this.customPrompt,
    this.voiceType = 'elevenlabs_default',
    this.voiceId,
    this.voiceName,
    this.voiceStability = 0.5,
    this.voiceSimilarity = 0.75,
    this.voiceStyle = 0.0,
    this.voiceSpeakerBoost = true,
    this.keyQuestions = const [],
    this.extractFields = const [],
    this.canCreateLead = true,
    this.canCreateBooking = false,
    this.canSendMessage = false,
    this.maxDurationMinutes = 10,
    this.elevenlabsAgentId,
    this.clonedVoiceAudioUrl,
    this.knowledgeBase = const [],
  });

  factory LuciAgent.fromJson(Map<String, dynamic> map) {
    List<String> parseStringList(dynamic val) {
      if (val == null) return [];
      if (val is List) return val.map((e) => e.toString()).toList();
      if (val is String) {
        try {
          final decoded = json.decode(val);
          if (decoded is List) return decoded.map((e) => e.toString()).toList();
        } catch (_) {}
      }
      return [];
    }

    return LuciAgent(
      id: (map['id'] as num).toInt(),
      businessId: (map['business_id'] as num).toInt(),
      active: map['active'] as bool? ?? false,
      name: map['name'] as String? ?? 'Luci',
      language: map['language'] as String? ?? 'es',
      personality: map['personality'] as String? ?? 'friendly',
      customPrompt: map['custom_prompt'] as String?,
      voiceType: map['voice_type'] as String? ?? 'elevenlabs_default',
      voiceId: map['voice_id'] as String?,
      voiceName: map['voice_name'] as String?,
      voiceStability: (map['voice_stability'] as num? ?? 0.5).toDouble(),
      voiceSimilarity: (map['voice_similarity'] as num? ?? 0.75).toDouble(),
      voiceStyle: (map['voice_style'] as num? ?? 0.0).toDouble(),
      voiceSpeakerBoost: map['voice_speaker_boost'] as bool? ?? true,
      keyQuestions: parseStringList(map['key_questions']),
      extractFields: parseStringList(map['extract_fields']),
      canCreateLead: map['can_create_lead'] as bool? ?? true,
      canCreateBooking: map['can_create_booking'] as bool? ?? false,
      canSendMessage: map['can_send_message'] as bool? ?? false,
      maxDurationMinutes: (map['max_duration_minutes'] as num? ?? 10).toInt(),
      elevenlabsAgentId: map['elevenlabs_agent_id'] as String?,
      clonedVoiceAudioUrl: map['cloned_voice_audio_url'] as String?,
      knowledgeBase: (map['knowledge_base'] as List?)
              ?.map((e) => Map<String, dynamic>.from(e as Map))
              .toList() ??
          [],
    );
  }

  Map<String, dynamic> toJson() => {
        'business_id': businessId,
        'active': active,
        'name': name,
        'language': language,
        'personality': personality,
        'custom_prompt': customPrompt,
        'voice_type': voiceType,
        'voice_id': voiceId,
        'voice_name': voiceName,
        'voice_stability': voiceStability,
        'voice_similarity': voiceSimilarity,
        'voice_style': voiceStyle,
        'voice_speaker_boost': voiceSpeakerBoost,
        'key_questions': keyQuestions,
        'extract_fields': extractFields,
        'can_create_lead': canCreateLead,
        'can_create_booking': canCreateBooking,
        'can_send_message': canSendMessage,
        'max_duration_minutes': maxDurationMinutes,
        'knowledge_base': knowledgeBase,
      };

  LuciAgent copyWith({
    int? id,
    int? businessId,
    bool? active,
    String? name,
    String? language,
    String? personality,
    String? customPrompt,
    String? voiceType,
    String? voiceId,
    String? voiceName,
    double? voiceStability,
    double? voiceSimilarity,
    double? voiceStyle,
    bool? voiceSpeakerBoost,
    List<String>? keyQuestions,
    List<String>? extractFields,
    bool? canCreateLead,
    bool? canCreateBooking,
    bool? canSendMessage,
    int? maxDurationMinutes,
    String? elevenlabsAgentId,
    String? clonedVoiceAudioUrl,
    List<Map<String, dynamic>>? knowledgeBase,
  }) =>
      LuciAgent(
        id: id ?? this.id,
        businessId: businessId ?? this.businessId,
        active: active ?? this.active,
        name: name ?? this.name,
        language: language ?? this.language,
        personality: personality ?? this.personality,
        customPrompt: customPrompt ?? this.customPrompt,
        voiceType: voiceType ?? this.voiceType,
        voiceId: voiceId ?? this.voiceId,
        voiceName: voiceName ?? this.voiceName,
        voiceStability: voiceStability ?? this.voiceStability,
        voiceSimilarity: voiceSimilarity ?? this.voiceSimilarity,
        voiceStyle: voiceStyle ?? this.voiceStyle,
        voiceSpeakerBoost: voiceSpeakerBoost ?? this.voiceSpeakerBoost,
        keyQuestions: keyQuestions ?? this.keyQuestions,
        extractFields: extractFields ?? this.extractFields,
        canCreateLead: canCreateLead ?? this.canCreateLead,
        canCreateBooking: canCreateBooking ?? this.canCreateBooking,
        canSendMessage: canSendMessage ?? this.canSendMessage,
        maxDurationMinutes: maxDurationMinutes ?? this.maxDurationMinutes,
        elevenlabsAgentId: elevenlabsAgentId ?? this.elevenlabsAgentId,
        clonedVoiceAudioUrl: clonedVoiceAudioUrl ?? this.clonedVoiceAudioUrl,
        knowledgeBase: knowledgeBase ?? this.knowledgeBase,
      );
}

class LuciSession {
  final int id;
  final String createdAt;
  final int luciAgentId;
  final int businessId;
  final int? clientId;
  final String initiatedBy;
  final String status;
  final String startedAt;
  final String? endedAt;
  final int? durationSeconds;
  final List<Map<String, dynamic>> transcript;
  final Map<String, dynamic> extractedData;
  final Map<String, dynamic> questionsStatus;
  final String? summary;
  final String actionTaken;
  final int? actionRefId;

  LuciSession({
    required this.id,
    required this.createdAt,
    required this.luciAgentId,
    required this.businessId,
    this.clientId,
    this.initiatedBy = 'client',
    this.status = 'active',
    required this.startedAt,
    this.endedAt,
    this.durationSeconds,
    this.transcript = const [],
    this.extractedData = const {},
    this.questionsStatus = const {},
    this.summary,
    this.actionTaken = 'none',
    this.actionRefId,
  });

  factory LuciSession.fromJson(Map<String, dynamic> map) {
    List<Map<String, dynamic>> parseTranscript(dynamic val) {
      if (val == null) return [];
      if (val is List) return val.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      return [];
    }

    Map<String, dynamic> parseMap(dynamic val) {
      if (val == null) return {};
      if (val is Map) return Map<String, dynamic>.from(val);
      return {};
    }

    return LuciSession(
      id: (map['id'] as num).toInt(),
      createdAt: map['created_at'] as String? ?? '',
      luciAgentId: (map['luci_agent_id'] as num? ?? 0).toInt(),
      businessId: (map['business_id'] as num? ?? 0).toInt(),
      clientId: (map['client_id'] as num?)?.toInt(),
      initiatedBy: map['initiated_by'] as String? ?? 'client',
      status: map['status'] as String? ?? 'active',
      startedAt: map['started_at'] as String? ?? '',
      endedAt: map['ended_at'] as String?,
      durationSeconds: (map['duration_seconds'] as num?)?.toInt(),
      transcript: parseTranscript(map['transcript']),
      extractedData: parseMap(map['extracted_data']),
      questionsStatus: parseMap(map['questions_status']),
      summary: map['summary'] as String?,
      actionTaken: map['action_taken'] as String? ?? 'none',
      actionRefId: (map['action_ref_id'] as num?)?.toInt(),
    );
  }

  String get formattedDuration {
    if (durationSeconds == null) return '--';
    final m = durationSeconds! ~/ 60;
    final s = durationSeconds! % 60;
    return '${m}m ${s}s';
  }
}

class LuciVoice {
  final String voiceId;
  final String name;
  final String category;
  final String description;
  final String accent;
  final String gender;
  final String? previewUrl;

  LuciVoice({
    required this.voiceId,
    required this.name,
    required this.category,
    this.description = '',
    this.accent = '',
    this.gender = '',
    this.previewUrl,
  });

  factory LuciVoice.fromJson(Map<String, dynamic> map) => LuciVoice(
        voiceId: map['voice_id'] as String,
        name: map['name'] as String,
        category: map['category'] as String? ?? 'premade',
        description: map['description'] as String? ?? '',
        accent: map['accent'] as String? ?? '',
        gender: map['gender'] as String? ?? '',
        previewUrl: map['preview_url'] as String?,
      );
}

class WhatsAppConfig {
  final int? id;
  final int businessId;
  final String providerType; // 'OFFICIAL' or 'PERSONAL'
  final String status;       // 'CONNECTED', 'DISCONNECTED', 'SCAN_QR'
  final String? instanceName;
  final Map<String, dynamic> credentials;

  WhatsAppConfig({
    this.id,
    required this.businessId,
    required this.providerType,
    required this.status,
    this.instanceName,
    this.credentials = const {},
  });

  factory WhatsAppConfig.fromJson(Map<String, dynamic> map) => WhatsAppConfig(
        id: map['id'] as int?,
        businessId: (map['business_id'] as num).toInt(),
        providerType: map['provider_type'] as String? ?? 'PERSONAL',
        status: map['status'] as String? ?? 'DISCONNECTED',
        instanceName: map['instance_name'] as String?,
        credentials: map['credentials'] as Map<String, dynamic>? ?? {},
      );

  Map<String, dynamic> toJson() => {
        'business_id': businessId,
        'provider_type': providerType,
        'status': status,
        'instance_name': instanceName,
        'credentials': credentials,
      };
}
