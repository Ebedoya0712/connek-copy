import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Per-conversation chat theme. Local-only ("solo tú ves los temas de los
/// chats") — each device persists its own choices keyed by conversationId.
@immutable
class ChatTheme {
  final int myBubbleColor;       // outgoing bubble (iMessage-style)
  final int partnerBubbleColor;  // incoming bubble
  final int? backgroundColor;    // solid color background
  final String? backgroundImagePath; // local file path OR remote URL

  const ChatTheme({
    required this.myBubbleColor,
    required this.partnerBubbleColor,
    this.backgroundColor,
    this.backgroundImagePath,
  });

  Color get myBubble => Color(myBubbleColor);
  Color get partnerBubble => Color(partnerBubbleColor);
  Color? get background =>
      backgroundColor != null ? Color(backgroundColor!) : null;

  /// Picks the right default for the current brightness when no explicit
  /// theme is saved for the conversation.
  static ChatTheme defaultFor(Brightness b) =>
      b == Brightness.dark ? _defaultDark : _defaultLight;

  static const _defaultLight = ChatTheme(
    myBubbleColor: 0xFF007AFF,
    partnerBubbleColor: 0xFFE5E5EA,
  );
  static const _defaultDark = ChatTheme(
    myBubbleColor: 0xFF007AFF,
    partnerBubbleColor: 0xFF262628,
  );

  ChatTheme copyWith({
    int? myBubbleColor,
    int? partnerBubbleColor,
    int? backgroundColor,
    Object? backgroundImagePath = _sentinel,
  }) {
    return ChatTheme(
      myBubbleColor: myBubbleColor ?? this.myBubbleColor,
      partnerBubbleColor: partnerBubbleColor ?? this.partnerBubbleColor,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      backgroundImagePath: backgroundImagePath == _sentinel
          ? this.backgroundImagePath
          : backgroundImagePath as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'mb': myBubbleColor,
        'pb': partnerBubbleColor,
        if (backgroundColor != null) 'bg': backgroundColor,
        if (backgroundImagePath != null) 'bgi': backgroundImagePath,
      };

  factory ChatTheme.fromJson(Map<String, dynamic> j) => ChatTheme(
        myBubbleColor: (j['mb'] as num).toInt(),
        partnerBubbleColor: (j['pb'] as num).toInt(),
        backgroundColor: (j['bg'] as num?)?.toInt(),
        backgroundImagePath: j['bgi'] as String?,
      );
}

const _sentinel = Object();

/// Bubble palette for the "Color del chat" picker. WhatsApp-ish set.
const kBubbleColors = <int>[
  0xFF007AFF, // iMessage blue (default)
  0xFF1C7430, // green
  0xFF1F4E79, // navy
  0xFF1976D2, // blue
  0xFF6A1B9A, // purple
  0xFF311B92, // indigo
  0xFF0277BD, // ocean
  0xFF00516A, // teal
  0xFF8E24AA, // magenta
  0xFF6A1B7A, // violet
  0xFF424242, // gray
  0xFF263238, // graphite
  0xFFC75300, // orange
  0xFF5D2E0C, // brown
  0xFF33691E, // forest
  0xFF2E5339, // pine
  0xFF00897B, // teal-green
  0xFF00695C, // teal-deep
  0xFFB71C1C, // red
  0xFF7B1F1F, // wine
];

/// Preset background images bundled with the app. Drop new files into
/// `assets/chat_backgrounds/` and add their relative path here — they
/// appear in the "Fondo" picker grid automatically.
const kBackgroundPresetImages = <String>[
  'assets/chat_backgrounds/ejemplo1.jpg',
  'assets/chat_backgrounds/ejemplo2.jpg',
  'assets/chat_backgrounds/ejemplo3.jpg',
  'assets/chat_backgrounds/ejemplo4.jpg',
  'assets/chat_backgrounds/ejemplo5.jpg',
  'assets/chat_backgrounds/ejemplo6.jpg',
  'assets/chat_backgrounds/ejemplo7.jpg',
  'assets/chat_backgrounds/ejemplo8.jpg',
  'assets/chat_backgrounds/ejemplo9.jpg',
  'assets/chat_backgrounds/ejemplo10.jpg',
];

/// Solid background palette for the "Fondo → Selecciona un color" path.
const kBackgroundSolidColors = <int>[
  0xFF1F4E47, // teal
  0xFF2E5339, // pine
  0xFF1B5E20, // forest
  0xFF1B3D5F, // navy-blue
  0xFF0E3A4D, // deep teal
  0xFF1A4D4D, // dark teal
  0xFF263238, // graphite
  0xFF111315, // near-black
  0xFFFFFFFF, // white
  0xFFF5F2E8, // cream
];

/// Preset themes for the top "Temas" grid. Each preset = bubble + background.
const kThemePresets = <ChatTheme>[
  ChatTheme(myBubbleColor: 0xFF1C7430, partnerBubbleColor: 0xFF2A2C2E,
      backgroundColor: 0xFF111315),
  ChatTheme(myBubbleColor: 0xFF00897B, partnerBubbleColor: 0xFF2A2C2E,
      backgroundColor: 0xFF0E1F22),
  ChatTheme(myBubbleColor: 0xFF311B92, partnerBubbleColor: 0xFF2A2C2E,
      backgroundColor: 0xFF111315),
  ChatTheme(myBubbleColor: 0xFF6A1B9A, partnerBubbleColor: 0xFF2A2C2E,
      backgroundColor: 0xFF111315),
  ChatTheme(myBubbleColor: 0xFFB71C1C, partnerBubbleColor: 0xFF2A2C2E,
      backgroundColor: 0xFF111315),
  ChatTheme(myBubbleColor: 0xFFC75300, partnerBubbleColor: 0xFF2A2C2E,
      backgroundColor: 0xFF1A1110),
  ChatTheme(myBubbleColor: 0xFF1976D2, partnerBubbleColor: 0xFF2A2C2E,
      backgroundColor: 0xFF111315),
  ChatTheme(myBubbleColor: 0xFF424242, partnerBubbleColor: 0xFF2A2C2E,
      backgroundColor: 0xFF111315),
];

/// SharedPreferences-backed store for per-conversation chat themes.
class ChatThemeStore {
  static const _prefix = 'chat.theme.v1.';
  static final Map<int, ChatTheme> _cache = <int, ChatTheme>{};
  static bool _hydrated = false;

  static Future<void> load() async {
    if (_hydrated) return;
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys()) {
      if (!key.startsWith(_prefix)) continue;
      final id = int.tryParse(key.substring(_prefix.length));
      if (id == null) continue;
      try {
        final raw = prefs.getString(key);
        if (raw == null) continue;
        _cache[id] = ChatTheme.fromJson(
            jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {/* ignore corrupt entries */}
    }
    _hydrated = true;
  }

  static ChatTheme? get(int conversationId) => _cache[conversationId];

  static Future<void> save(int conversationId, ChatTheme theme) async {
    _cache[conversationId] = theme;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$_prefix$conversationId',
      jsonEncode(theme.toJson()),
    );
  }

  static Future<void> clear(int conversationId) async {
    _cache.remove(conversationId);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_prefix$conversationId');
  }
}
