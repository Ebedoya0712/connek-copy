import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import 'package:intl/intl.dart';
import 'package:video_player/video_player.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';

import '../providers/greg_provider.dart';
import '../../services/greg_ai_service.dart';
import '../widgets/chat_action_bubble.dart';
import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Greg AI Chat Page - ChatGPT-style UI with streaming
class GregChatPage extends ConsumerStatefulWidget {
  const GregChatPage({super.key});

  @override
  ConsumerState<GregChatPage> createState() => _GregChatPageState();
}

class _GregChatPageState extends ConsumerState<GregChatPage> {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _messageController = TextEditingController();
  bool _showScrollToBottom = false;

  // Voice
  final stt.SpeechToText _speech = stt.SpeechToText();
  final FlutterTts _tts = FlutterTts();
  bool _isListening = false;
  bool _speechInited = false;
  bool _ttsEnabled = true; // toggle to mute/unmute TTS

  // Theme State
  GregChatTheme? _forcedTheme;

  // Computed Theme
  GregChatTheme get _currentTheme =>
      _forcedTheme ??
      (Theme.of(context).brightness == Brightness.dark
          ? kGregPredefinedThemes[0]
          : kGregPredefinedThemes[1]);

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _messageController.addListener(_onMessageChanged);
    // Listen for Greg responses to auto-speak
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.listenManual(gregConversationProvider, (prev, next) {
        if (prev?.isStreaming == true && !next.isStreaming && _ttsEnabled) {
          final msgs = next.messages;
          if (msgs.isNotEmpty && msgs.last['role'] == 'assistant') {
            _speakResponse(msgs.last['content']?.toString() ?? '');
          }
        }
      });
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _messageController.removeListener(_onMessageChanged);
    _messageController.dispose();
    _scrollController.dispose();
    _speech.stop();
    _tts.stop();
    super.dispose();
  }

  void _onMessageChanged() {
    // Trigger rebuild so quick-action pills can hide/show with input.
    if (mounted) setState(() {});
  }

  void _onScroll() {
    if (_scrollController.hasClients) {
      final showButton =
          _scrollController.offset <
          _scrollController.position.maxScrollExtent - 100;
      if (showButton != _showScrollToBottom) {
        setState(() => _showScrollToBottom = showButton);
      }
    }
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      Future.delayed(const Duration(milliseconds: 100), () {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  Future<void> _sendMessage(String text) async {
    if (text.trim().isEmpty) return;
    await ref.read(gregConversationProvider.notifier).sendMessage(text);
    _scrollToBottom();
  }

  void _sendQuickPrompt(String prompt) {
    _sendMessage(prompt);
  }

  // ── Voice methods ──────────────────────────────────────────────────────────

  Future<void> _initSpeech() async {
    if (_speechInited) return;
    _speechInited = await _speech.initialize(onError: (e) => debugPrint('STT error: ${e.errorMsg}'));
    await _tts.setLanguage('es-ES');
    await _tts.setSpeechRate(0.5);
    await _tts.setPitch(1.0);
  }

  Future<void> _toggleListening() async {
    await _initSpeech();

    if (_isListening) {
      await _speech.stop();
      setState(() => _isListening = false);
      return;
    }

    if (!_speechInited) return;

    setState(() => _isListening = true);
    await _speech.listen(
      localeId: 'es-ES',
      listenMode: stt.ListenMode.dictation,
      listenFor: const Duration(seconds: 30),
      pauseFor: const Duration(seconds: 3),
      onResult: (result) {
        _messageController.text = result.recognizedWords;
        if (result.finalResult && result.recognizedWords.isNotEmpty) {
          setState(() => _isListening = false);
          _sendMessage(result.recognizedWords);
          _messageController.clear();
        }
      },
    );
  }

  Future<void> _speakResponse(String text) async {
    if (!_ttsEnabled || text.isEmpty) return;
    // Clean markdown/code blocks for natural speech
    final clean = text
        .replaceAll(RegExp(r'```[\s\S]*?```'), '')
        .replaceAll(RegExp(r'[*_~`#]'), '')
        .replaceAll(RegExp(r'\[.*?\]\(.*?\)'), '')
        .trim();
    if (clean.isNotEmpty) await _tts.speak(clean);
  }

  void _insertEmoji(String emoji) {
    final text = _messageController.text;
    final selection = _messageController.selection;

    final start = selection.start >= 0 ? selection.start : text.length;
    final end = selection.end >= 0 ? selection.end : text.length;

    final newText = text.replaceRange(start, end, emoji);
    _messageController.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: start + emoji.length),
    );
  }

  void _showComingSoon(String label) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('$label: próximamente.')));
  }

  @override
  Widget build(BuildContext context) {
    final gregState = ref.watch(gregConversationProvider);
    final gregAccessAsync = ref.watch(gregAccessProvider);

    // Auto-scroll when streaming
    if (gregState.isStreaming) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    }

    return Scaffold(
      backgroundColor: _currentTheme.backgroundColor,
      appBar: _buildAppBar(context, _currentTheme),
      body: SafeArea(
        child: gregAccessAsync.when(
        data: (hasAccess) {
          if (!hasAccess) {
            return _buildNoAccessView(context, _currentTheme);
          }

          return Column(
            children: [
              // Messages
              Expanded(
                child: gregState.messages.isEmpty && !gregState.isStreaming
                    ? _buildWelcomeScreen(context, _currentTheme)
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        itemCount:
                            gregState.messages.length +
                            (gregState.isStreaming ? 1 : 0),
                        itemBuilder: (context, index) {
                          // Show streaming message
                          if (index == gregState.messages.length) {
                            return _buildStreamingMessage(
                              gregState.streamingMessage ?? '',
                              _currentTheme,
                            );
                          }

                          final msg = gregState.messages[index];
                          final isUser = msg['role'] == 'user';
                          final isAudio = msg['type'] == 'audio';
                          final isChatAction = msg['type'] == 'chat_action';

                          // Chat action — render interactive bubble
                          if (isChatAction && !isUser) {
                            return Align(
                              alignment: Alignment.centerLeft,
                              child: Container(
                                margin: const EdgeInsets.symmetric(vertical: 4),
                                constraints: BoxConstraints(
                                  maxWidth: MediaQuery.of(context).size.width * 0.82,
                                ),
                                child: ChatActionBubble(
                                  content: msg['content']!,
                                  isMe: false,
                                  t: ref.read(translationProvider).value ?? const {},
                                  onActionSelected: (value) {
                                    ref.read(gregConversationProvider.notifier).sendMessage(value);
                                  },
                                ),
                              ),
                            );
                          }

                          return _buildWhatsAppMessage(
                            content: msg['content']!,
                            isUser: isUser,
                            isAudio: isAudio,
                            timestamp: msg['timestamp'] is String
                                ? DateTime.parse(msg['timestamp'])
                                : msg['timestamp'] as DateTime?,
                            theme: _currentTheme,
                            onRegenerate:
                                !isUser &&
                                    index == gregState.messages.length - 1 &&
                                    !gregState.isStreaming
                                ? () => ref
                                      .read(gregConversationProvider.notifier)
                                      .regenerateLastResponse()
                                : null,
                            onCopy: !isUser
                                ? () => _copyToClipboard(msg['content']!)
                                : null,
                          );
                        },
                      ),
              ),

              // Error message banner
              if (gregState.error != null)
                _buildErrorBanner(gregState.error!, _currentTheme),

              // Quick-action pills (sit on top of the input)
              _buildQuickActionPills(_currentTheme),

              // Input Area (Themed)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                color: _currentTheme.inputBarColor,
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(HugeIcons.strokeRoundedSmile),
                      color: _currentTheme.iconColor,
                      onPressed: () => _insertEmoji('😊'),
                    ),
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: _currentTheme.inputFieldColor,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: _currentTheme.inputBorderColor,
                            width: 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _messageController,
                                style: TextStyle(
                                  color: _currentTheme.inputTextColor,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'Mensaje',
                                  hintStyle: TextStyle(
                                    color: _currentTheme.hintColor,
                                  ),
                                  border: InputBorder.none,
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 10,
                                  ),
                                ),
                                onSubmitted: (val) {
                                  _sendMessage(val);
                                  _messageController.clear();
                                },
                              ),
                            ),
                            IconButton(
                              icon: const Icon(HugeIcons.strokeRoundedCamera01),
                              color: _currentTheme.hintColor,
                              onPressed: () => _showComingSoon('Cámara'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    // Mic Button
                    GestureDetector(
                      onTap: _toggleListening,
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _isListening ? CkColors.error500 : _currentTheme.inputFieldColor,
                          border: Border.all(color: _isListening ? CkColors.error500 : _currentTheme.inputBorderColor),
                        ),
                        child: Icon(
                          _isListening ? HugeIcons.strokeRoundedMicOff01 : HugeIcons.strokeRoundedMic01,
                          color: _isListening ? CkColors.neutral0 : _currentTheme.iconColor,
                          size: 18,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    // Send Button
                    GestureDetector(
                      onTap: () {
                        if (_messageController.text.isNotEmpty) {
                          _sendMessage(_messageController.text);
                          _messageController.clear();
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _currentTheme.userBubbleColor,
                          gradient: _currentTheme.userBubbleGradient,
                        ),
                        child: const Icon(
                          HugeIcons.strokeRoundedSent,
                          color: CkColors.neutral0,
                          size: 20,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(child: Text('Error: $error')),
        ),
      ),
    );
  }

  // DEBUG: inject test chat actions — remove before shipping
  void _showTestChatActionMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(HugeIcons.strokeRoundedUserMultiple),
              title: const Text('Single Selection (con fotos)'),
              onTap: () {
                Navigator.pop(ctx);
                ref.read(gregConversationProvider.notifier).injectTestChatAction(
                  jsonEncode({
                    'action': 'single-selection',
                    'title': '¿Con quién te gustaría reservar?',
                    'options': [
                      {'label': 'Carlos', 'value': 'carlos', 'image': 'https://i.pravatar.cc/150?img=11'},
                      {'label': 'Ana', 'value': 'ana', 'image': 'https://i.pravatar.cc/150?img=5'},
                      {'label': 'Jorge', 'value': 'jorge', 'image': 'https://i.pravatar.cc/150?img=12'},
                    ],
                  }),
                );
              },
            ),
            ListTile(
              leading: const Icon(HugeIcons.strokeRoundedCalendar01),
              title: const Text('Single Selection (chips)'),
              onTap: () {
                Navigator.pop(ctx);
                ref.read(gregConversationProvider.notifier).injectTestChatAction(
                  jsonEncode({
                    'action': 'single-selection',
                    'title': '¿Para qué día te gustaría?',
                    'options': [
                      {'label': 'Hoy', 'value': 'hoy'},
                      {'label': 'Mañana', 'value': 'manana'},
                      {'label': 'Elegir fecha', 'value': 'elegir_fecha'},
                    ],
                  }),
                );
              },
            ),
            ListTile(
              leading: const Icon(HugeIcons.strokeRoundedClock01),
              title: const Text('Single Selection (horarios)'),
              onTap: () {
                Navigator.pop(ctx);
                ref.read(gregConversationProvider.notifier).injectTestChatAction(
                  jsonEncode({
                    'action': 'single-selection',
                    'title': 'Estos son los horarios disponibles',
                    'options': [
                      {'label': '10:00 AM', 'value': '10:00'},
                      {'label': '11:30 AM', 'value': '11:30'},
                      {'label': '2:00 PM', 'value': '14:00'},
                    ],
                  }),
                );
              },
            ),
            ListTile(
              leading: const Icon(HugeIcons.strokeRoundedCheckmarkCircle01),
              title: const Text('One Action (Confirmar booking)'),
              onTap: () {
                Navigator.pop(ctx);
                ref.read(gregConversationProvider.notifier).injectTestChatAction(
                  jsonEncode({
                    'action': 'one-action',
                    'title': 'Resumen de tu reserva',
                    'description': 'Servicio: Corte\nDía: Mañana\nHora: 11:30 AM\nProfesional: Ana',
                    'button': {'label': 'Confirmar booking', 'value': 'confirm_booking', 'style': 'success'},
                  }),
                );
              },
            ),
            ListTile(
              leading: const Icon(HugeIcons.strokeRoundedCancel01),
              title: const Text('One Action (Cancelar - danger)'),
              onTap: () {
                Navigator.pop(ctx);
                ref.read(gregConversationProvider.notifier).injectTestChatAction(
                  jsonEncode({
                    'action': 'one-action',
                    'title': 'Cancelar reserva',
                    'description': '¿Estás seguro de cancelar tu reserva de Corte con Ana?',
                    'button': {'label': 'Cancelar reserva', 'value': 'cancel_booking', 'style': 'danger'},
                  }),
                );
              },
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActionPills(GregChatTheme theme) {
    // Hide pills while user is composing.
    if (_messageController.text.trim().isNotEmpty) return const SizedBox.shrink();

    // Greg-driven suggestions based on his last message.
    final state = ref.watch(gregConversationProvider);
    if (state.isStreaming) return const SizedBox.shrink();

    String? lastAssistant;
    for (final m in state.messages.reversed) {
      if (m['role'] == 'assistant' && m['type'] != 'chat_action') {
        lastAssistant = m['content']?.toString();
        break;
      }
    }
    final labels = GregAIService.generateSuggestionsFor(lastAssistant);
    if (labels.isEmpty) return const SizedBox.shrink();

    final isDark = theme.isDark;

    // Soft palette of accent colors that rotates per pill so the row looks
    // alive without screaming. Each entry: (accent, surfaceLight, surfaceDark).
    final accents = <List<Color>>[
      [CkColors.success600, CkColors.success50, CkColors.neutral800], // green
      [CkColors.primary400, CkColors.secondary100, CkColors.neutral800], // violet
      [CkColors.info500, CkColors.primary50, CkColors.neutral800], // sky
      [CkColors.warning500, CkColors.warning50, const Color(0xFF3A2A10)], // amber
      [CkColors.secondary500, CkColors.error50, CkColors.neutral800], // pink
    ];

    return Container(
      width: double.infinity,
      color: theme.inputBarColor,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: List.generate(labels.length, (i) {
            final label = labels[i];
            final accent = accents[i % accents.length];
            final accentColor = accent[0];
            final surface = isDark ? accent[2] : accent[1];

            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => _sendQuickPrompt(label),
                  borderRadius: BorderRadius.circular(22),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          surface,
                          isDark
                              ? Color.alphaBlend(
                                  accentColor.withValues(alpha: 0.08),
                                  theme.inputFieldColor,
                                )
                              : CkColors.neutral0,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: accentColor.withValues(alpha: isDark ? 0.45 : 0.35),
                        width: 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: accentColor.withValues(alpha: isDark ? 0.18 : 0.12),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Text(
                      label,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: accentColor,
                        letterSpacing: 0.1,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context, GregChatTheme theme) {
    final gregProfile = GregAIService.getGregProfile();

    return AppBar(
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: theme.isDark
            ? Brightness.light
            : Brightness.dark,
      ),
      backgroundColor: theme.appBarColor,
      elevation: 0,
      iconTheme: IconThemeData(color: theme.textColor),
      leadingWidth: 70,
      leading: InkWell(
        onTap: () => Navigator.pop(context),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(HugeIcons.strokeRoundedArrowLeft01, color: theme.textColor),
            const SizedBox(width: 4),
            CircleAvatar(
              radius: 16,
              backgroundImage: gregProfile['image'].startsWith('http')
                  ? NetworkImage(gregProfile['image'])
                  : AssetImage(gregProfile['image']) as ImageProvider,
              backgroundColor: theme.botBubbleColor,
            ),
          ],
        ),
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            gregProfile['name'],
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: theme.textColor,
            ),
          ),
          Text(
            'En línea',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 12,
              color: theme.secondaryTextColor,
            ),
          ),
        ],
      ),
      actions: [
        // DEBUG: test chat actions — remove before shipping
        IconButton(
          icon: Icon(HugeIcons.strokeRoundedTestTube, color: theme.textColor),
          tooltip: 'Test ChatAction',
          onPressed: () => _showTestChatActionMenu(context),
        ),
        PopupMenuButton<String>(
          icon: Icon(HugeIcons.strokeRoundedMoreVertical, color: theme.textColor),
          color: theme.botBubbleColor,
          onSelected: (value) {
            if (value == 'theme') {
              // Show Theme Picker
              showModalBottomSheet(
                context: context,
                backgroundColor: theme.backgroundColor,
                builder: (context) => Container(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Seleccionar Tema',
                        style: TextStyle(
                          color: theme.textColor,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 16),
                      // System Default
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: CkColors.neutral500,
                          child: Icon(
                            HugeIcons.strokeRoundedSettings01,
                            color: CkColors.neutral0,
                          ),
                        ),
                        title: Text(
                          'Sistema (Automático)',
                          style: TextStyle(color: theme.textColor),
                        ),
                        trailing: _forcedTheme == null
                            ? Icon(HugeIcons.strokeRoundedCheckmarkCircle01, color: theme.iconColor)
                            : null,
                        onTap: () {
                          setState(() => _forcedTheme = null);
                          Navigator.pop(context);
                        },
                      ),
                      ...kGregPredefinedThemes.map(
                        (t) => ListTile(
                          leading: CircleAvatar(
                            backgroundColor: t.userBubbleColor,
                          ),
                          title: Text(
                            t.name,
                            style: TextStyle(color: theme.textColor),
                          ),
                          onTap: () {
                            setState(() => _forcedTheme = t);
                            Navigator.pop(context);
                          },
                          trailing: _forcedTheme?.name == t.name
                              ? Icon(HugeIcons.strokeRoundedCheckmarkCircle01, color: theme.iconColor)
                              : null,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            } else if (value == 'clear') {
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  backgroundColor: theme.botBubbleColor,
                  title: Text(
                    'Limpiar conversación',
                    style: TextStyle(color: theme.textColor),
                  ),
                  content: Text(
                    '¿Estás seguro de que quieres borrar toda la conversación?',
                    style: TextStyle(color: theme.secondaryTextColor),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancelar'),
                    ),
                    TextButton(
                      onPressed: () {
                        ref
                            .read(gregConversationProvider.notifier)
                            .clearConversation();
                        Navigator.pop(context);
                      },
                      child: const Text(
                        'Limpiar',
                        style: TextStyle(color: Colors.redAccent),
                      ),
                    ),
                  ],
                ),
              );
            } else if (value == 'report') {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: const Text(
                    'Reporte enviado. Gracias por tu feedback.',
                  ),
                  backgroundColor: theme.userBubbleColor,
                ),
              );
            }
          },
          itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
            PopupMenuItem<String>(
              value: 'theme',
              child: Text(
                'Cambiar Tema',
                style: TextStyle(color: theme.textColor),
              ),
            ),
            PopupMenuItem<String>(
              value: 'report',
              child: Text(
                'Notificar errores del bot',
                style: TextStyle(color: theme.textColor),
              ),
            ),
            PopupMenuItem<String>(
              value: 'clear',
              child: Text(
                'Borrar chat',
                style: TextStyle(color: theme.textColor),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildWelcomeScreen(BuildContext context, GregChatTheme theme) {
    final gregProfile = GregAIService.getGregProfile();
    final prompts = GregAIService.getSuggestedPrompts();
    final isDark = theme.isDark;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 40),
          // Avatar
          Center(
            child: Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: CkColors.success600, width: 3),
                boxShadow: [
                  BoxShadow(
                    color: CkColors.success600.withValues(alpha: 0.3),
                    blurRadius: 20,
                    spreadRadius: 5,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(50),
                child: gregProfile['image'].startsWith('http')
                    ? Image.network(
                        gregProfile['image'],
                        fit: BoxFit.cover,
                        width: 100,
                        height: 100,
                        errorBuilder: (context, error, stackTrace) {
                          return Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  CkColors.success600,
                                  CkColors.success600,
                                ],
                              ),
                            ),
                            child: const Icon(
                              HugeIcons.strokeRoundedRobot01,
                              color: CkColors.neutral0,
                              size: 50,
                            ),
                          );
                        },
                      )
                    : Image.asset(
                        gregProfile['image'],
                        fit: BoxFit.cover,
                        width: 100,
                        height: 100,
                        errorBuilder: (context, error, stackTrace) {
                          return Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  CkColors.success600,
                                  CkColors.success600,
                                ],
                              ),
                            ),
                            child: const Icon(
                              HugeIcons.strokeRoundedRobot01,
                              color: CkColors.neutral0,
                              size: 50,
                            ),
                          );
                        },
                      ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          // Name
          Center(
            child: Text(
              '¡Hola! Soy ${gregProfile['name']}',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: theme.textColor,
              ),
            ),
          ),
          const SizedBox(height: 8),
          // Description
          Center(
            child: Text(
              gregProfile['description'],
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 16,
                color: theme.secondaryTextColor,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 48),
          Text(
            'Ejemplos',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: theme.secondaryTextColor,
            ),
          ),
          const SizedBox(height: 16),
          // Prompts
          ...prompts
              .take(3)
              .map(
                (prompt) => _buildQuickPromptCard(
                  prompt['text'],
                  _getIcon(prompt['icon']),
                  isDark,
                ),
              ),
          const SizedBox(height: 32),
          Text(
            'Capacidades',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: theme.secondaryTextColor,
            ),
          ),
          const SizedBox(height: 16),
          _buildCapabilityItem(
            HugeIcons.strokeRoundedMessage01,
            'Conversaciones naturales',
            'Responde en español de forma fluida',
            isDark,
          ),
          _buildCapabilityItem(
            HugeIcons.strokeRoundedBriefcase01,
            'Gestión de Negocio',
            'Ayuda con operaciones y agenda',
            isDark,
          ),
          _buildCapabilityItem(
            HugeIcons.strokeRoundedBulb,
            'Soporte Técnico',
            'Resolución de problemas',
            isDark,
          ),
        ],
      ),
    );
  }

  IconData _getIcon(String iconName) {
    switch (iconName) {
      case 'campaign':
        return HugeIcons.strokeRoundedMegaphone01;
      case 'post_add':
        return HugeIcons.strokeRoundedAdd01;
      case 'trending_up':
        return HugeIcons.strokeRoundedChartIncrease;
      case 'email':
        return HugeIcons.strokeRoundedMail01;
      case 'analytics':
        return HugeIcons.strokeRoundedAnalytics01;
      case 'people':
        return HugeIcons.strokeRoundedUserGroup;
      case 'support_agent':
        return HugeIcons.strokeRoundedCustomerSupport;
      default:
        return HugeIcons.strokeRoundedMessage01;
    }
  }

  Widget _buildQuickPromptCard(String prompt, IconData icon, bool isDark) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _sendQuickPrompt(prompt),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark
                    ? CkColors.neutral700
                    : CkColors.neutral200,
              ),
            ),
            child: Row(
              children: [
                Icon(icon, color: CkColors.success600, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    prompt,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 14,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    ),
                  ),
                ),
                Icon(
                  HugeIcons.strokeRoundedArrowRight01,
                  size: 14,
                  color: isDark
                      ? CkColors.neutral500
                      : CkColors.neutral400,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCapabilityItem(
    IconData icon,
    String title,
    String description,
    bool isDark,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: CkColors.success600.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: CkColors.success600, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13,
                    color: isDark
                        ? CkColors.neutral400
                        : CkColors.neutral500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStreamingMessage(String content, GregChatTheme theme) {
    return _buildWhatsAppMessage(
      content: content,
      isUser: false,
      theme: theme,
      isStreaming: true,
    );
  }

  Widget _buildWhatsAppMessage({
    required String content,
    required bool isUser,
    required GregChatTheme theme,
    bool isAudio = false,
    bool isStreaming = false,
    DateTime? timestamp,
    VoidCallback? onRegenerate,
    VoidCallback? onCopy,
  }) {
    final isDark = theme.isDark;
    // Parsing logic for video results
    // Parsing logic for video results (Robust)
    String? videoUrl;
    String displayContent = content;
    final videoMatch = RegExp(
      r'\[\[VIDEO_RESULT:\s*(.*?)\]\]', // Handle spaces
    ).firstMatch(content);
    if (videoMatch != null) {
      videoUrl = videoMatch.group(1)?.trim();
      displayContent = content.replaceAll(videoMatch.group(0)!, '').trim();
    }

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        constraints: BoxConstraints(
          maxWidth: math.min(
            MediaQuery.of(context).size.width * 0.75,
            AppBreakpoints.tablet,
          ),
        ),
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: CkColors.neutral1000.withValues(alpha: 0.05),
              blurRadius: 2,
              offset: const Offset(0, 1),
            ),
          ],
          gradient: isUser ? theme.userBubbleGradient : null,
          color: isUser
              ? (theme.userBubbleGradient == null
                    ? theme.userBubbleColor
                    : null)
              : theme.botBubbleColor,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: isUser ? const Radius.circular(16) : Radius.zero,
            bottomRight: isUser ? Radius.zero : const Radius.circular(16),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isUser)
                Text(
                  displayContent,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 15,
                    color: isUser
                        ? theme.userBubbleTextColor
                        : theme
                              .textColor, // User bubbles usually white text if colored
                    height: 1.5,
                  ),
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MarkdownBody(
                      data: displayContent,
                      styleSheet: MarkdownStyleSheet(
                        p: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 15,
                          height: 1.5,
                          color: theme.textColor,
                        ),
                        code: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 14,
                          backgroundColor: CkColors.black26,
                          color: isDark ? CkColors.info500 : CkColors.info500,
                        ),
                        codeblockDecoration: BoxDecoration(
                          color: CkColors.black26,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                    if (isStreaming) ...[
                      const SizedBox(height: 5),
                      SizedBox(
                        width: 10,
                        height: 10,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: theme.secondaryTextColor,
                        ),
                      ),
                    ],
                  ],
                ),

              // Video
              if (videoUrl != null) ...[
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: CkColors.white24),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: _VideoMessagePlayer(
                      videoUrl: videoUrl,
                      isDark: theme.isDark,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.bottomRight,
                child: Text(
                  DateFormat('HH:mm').format(timestamp ?? DateTime.now()),
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 10,
                    color: isUser ? CkColors.white70 : theme.secondaryTextColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorBanner(String error, GregChatTheme theme) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: CkColors.error500.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: CkColors.error500.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(HugeIcons.strokeRoundedAlert01, color: CkColors.error500, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              error,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                color: CkColors.error500,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(HugeIcons.strokeRoundedCancel01, size: 18),
            color: CkColors.error500,
            onPressed: () {
              ref.read(gregConversationProvider.notifier).clearError();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildNoAccessView(BuildContext context, GregChatTheme theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: CkColors.success600.withValues(alpha: 0.1),
              ),
              child: const Icon(
                HugeIcons.strokeRoundedLock,
                size: 50,
                color: CkColors.success600,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Greg AI Premium',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: theme.textColor,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Desbloquea tu asistente de negocio personal',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 16,
                color: theme.secondaryTextColor,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Función de compra próximamente'),
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 16,
                ),
                backgroundColor: CkColors.success600,
                foregroundColor: CkColors.neutral0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                'Obtener Greg AI',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _copyToClipboard(String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Copiado al portapapeles', style: TextStyle(fontFamily: 'GoogleSansFlex', )),
        backgroundColor: CkColors.success600,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }
}

// Video Player with Controls (Robust)
class _VideoMessagePlayer extends StatefulWidget {
  final String videoUrl;
  final bool isDark;

  const _VideoMessagePlayer({required this.videoUrl, required this.isDark});

  @override
  State<_VideoMessagePlayer> createState() => _VideoMessagePlayerState();
}

class _VideoMessagePlayerState extends State<_VideoMessagePlayer> {
  late VideoPlayerController _controller;
  bool _initialized = false;
  bool _isPlaying = false;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _initializePlayer();
  }

  Future<void> _initializePlayer() async {
    try {
      final uri = Uri.parse(widget.videoUrl);
      Map<String, String> headers = {};
      final session = Supabase.instance.client.auth.currentSession;
      if (session?.accessToken != null) {
        headers['Authorization'] = 'Bearer ${session!.accessToken}';
      }

      _controller = VideoPlayerController.networkUrl(uri, httpHeaders: headers);
      await _controller.initialize();
      if (mounted) {
        setState(() {
          _initialized = true;
        });
      }
      _controller.addListener(() {
        if (mounted) {
          final isPlaying = _controller.value.isPlaying;
          if (isPlaying != _isPlaying) {
            setState(() => _isPlaying = isPlaying);
          }
        }
      });
    } catch (e) {
      debugPrint('Video Init Error: $e');
      if (mounted) setState(() => _hasError = true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _downloadVideo() async {
    final uri = Uri.parse(widget.videoUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _openFullscreen() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => _FullScreenVideoPlayer(controller: _controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) {
      return Container(
        height: 150,
        decoration: BoxDecoration(
          color: CkColors.error500.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: CkColors.error500),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(HugeIcons.strokeRoundedImageNotFound01, color: CkColors.error500, size: 30),
            const SizedBox(height: 8),
            Text(
              'Error al cargar video',
              style: TextStyle(
                color: widget.isDark ? CkColors.neutral0 : CkColors.neutral1000,
              ),
            ),
            TextButton(
              onPressed: _downloadVideo,
              child: const Text('Abrir externamente'),
            ),
          ],
        ),
      );
    }

    if (!_initialized) {
      return Container(
        height: 200,
        decoration: BoxDecoration(
          color: CkColors.black12,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Center(child: CircularProgressIndicator()),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: CkColors.neutral1000,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: 0.2),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: AspectRatio(
          aspectRatio: _controller.value.aspectRatio,
          child: Stack(
            alignment: Alignment.center,
            children: [
              VideoPlayer(_controller),
              // Play/Pause Overlay
              GestureDetector(
                onTap: () {
                  setState(() {
                    if (_controller.value.isPlaying) {
                      _controller.pause();
                    } else {
                      _controller.play();
                    }
                  });
                },
                child: Container(
                  color: Colors.transparent,
                  child: _isPlaying
                      ? null
                      : Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: CkColors.neutral1000.withValues(alpha: 0.4),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            HugeIcons.strokeRoundedPlay,
                            color: CkColors.neutral0,
                            size: 40,
                          ),
                        ),
                ),
              ),
              // Bottom Controls
              Positioned(
                bottom: 8,
                right: 8,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(HugeIcons.strokeRoundedDownload01, color: CkColors.neutral0),
                      onPressed: _downloadVideo,
                      tooltip: 'Descargar / Abrir',
                    ),
                    IconButton(
                      icon: const Icon(HugeIcons.strokeRoundedArrowExpand01, color: CkColors.neutral0),
                      onPressed: _openFullscreen,
                      tooltip: 'Pantalla completa',
                    ),
                  ],
                ),
              ),
              // Bottom Progress Bar
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: VideoProgressIndicator(
                  _controller,
                  allowScrubbing: true,
                  colors: const VideoProgressColors(
                    playedColor: CkColors.success600,
                    bufferedColor: CkColors.white24,
                    backgroundColor: CkColors.white10,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FullScreenVideoPlayer extends StatelessWidget {
  final VideoPlayerController controller;

  const _FullScreenVideoPlayer({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        iconTheme: const IconThemeData(color: CkColors.neutral0),
      ),
      body: Center(
        child: AspectRatio(
          aspectRatio: controller.value.aspectRatio,
          child: VideoPlayer(controller),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: CkColors.white24,
        onPressed: () {
          if (controller.value.isPlaying) {
            controller.pause();
          } else {
            controller.play();
          }
        },
        child: Icon(
          controller.value.isPlaying ? HugeIcons.strokeRoundedPause : HugeIcons.strokeRoundedPlay,
          color: CkColors.neutral0,
        ),
      ),
    );
  }
}

class GregChatTheme {
  final String name;
  final Color backgroundColor;
  final Color appBarColor;
  final Color inputBarColor;
  final Color inputFieldColor;
  final Color inputTextColor;
  final Color hintColor;
  final Color botBubbleColor;
  final Color userBubbleColor;
  final Color userBubbleTextColor; // New
  final Color inputBorderColor; // New
  final LinearGradient? userBubbleGradient;
  final Color textColor;
  final Color secondaryTextColor;
  final Color iconColor;
  final bool isDark;

  const GregChatTheme({
    required this.name,
    required this.backgroundColor,
    required this.appBarColor,
    required this.inputBarColor,
    required this.inputFieldColor,
    required this.inputTextColor,
    required this.hintColor,
    required this.botBubbleColor,
    required this.userBubbleColor,
    required this.userBubbleTextColor, // New
    required this.inputBorderColor, // New
    this.userBubbleGradient,
    required this.textColor,
    required this.secondaryTextColor,
    required this.iconColor,
    required this.isDark,
  });
}

final List<GregChatTheme> kGregPredefinedThemes = [
  // 1. ShadCN Dark (System Dark Default)
  GregChatTheme(
    name: 'ShadCN Dark',
    backgroundColor: CkBnk.bnk1,
    appBarColor: CkBnk.bnk1,
    inputBarColor: CkBnk.bnk1,
    inputFieldColor: CkBnk.bnk1,
    inputTextColor: CkColors.neutral50,
    hintColor: CkColors.neutral400,
    botBubbleColor: CkBnk.bnk2,
    userBubbleColor: CkColors.neutral50,
    userBubbleTextColor: CkColors.neutral1000,
    inputBorderColor: CkBnk.bnk3,
    userBubbleGradient: null,
    textColor: CkColors.neutral50,
    secondaryTextColor: CkColors.neutral400,
    iconColor: CkColors.neutral50,
    isDark: true,
  ),
  // 2. ShadCN Light (System Light Default)
  GregChatTheme(
    name: 'ShadCN Light',
    backgroundColor: CkColors.neutral0,
    appBarColor: CkColors.neutral0,
    inputBarColor: CkColors.neutral0,
    inputFieldColor: CkColors.neutral0,
    inputTextColor: CkColors.neutral900,
    hintColor: CkColors.neutral500,
    botBubbleColor: CkColors.neutral100,
    userBubbleColor: CkColors.neutral900,
    userBubbleTextColor: CkColors.neutral0,
    inputBorderColor: CkColors.neutral200,
    userBubbleGradient: null,
    textColor: CkColors.neutral900,
    secondaryTextColor: CkColors.neutral600,
    iconColor: CkColors.neutral900,
    isDark: false,
  ),
  // 3. Cyberpunk
  GregChatTheme(
    name: 'Cyberpunk',
    backgroundColor: CkColors.neutral1000,
    appBarColor: CkBnk.bnk1,
    inputBarColor: CkBnk.bnk1,
    inputFieldColor: CkBnk.bnk2,
    inputTextColor: CkColors.success300,
    hintColor: const Color(0xFF008888),
    botBubbleColor: CkBnk.bnk2,
    userBubbleColor: CkColors.success300,
    userBubbleTextColor: CkColors.neutral1000,
    inputBorderColor: CkColors.success300,
    userBubbleGradient: const LinearGradient(
      colors: [CkColors.success300, Color(0xFF0099FF)],
    ),
    textColor: CkColors.primary100,
    secondaryTextColor: CkColors.neutral500,
    iconColor: CkColors.success300,
    isDark: true,
  ),
  // 4. Sunset
  GregChatTheme(
    name: 'Sunset',
    backgroundColor: CkBnk.bnk2,
    appBarColor: CkBnk.bnk2,
    inputBarColor: CkBnk.bnk2,
    inputFieldColor: CkBnk.bnk2,
    inputTextColor: CkColors.warning400,
    hintColor: CkColors.neutral400,
    botBubbleColor: CkBnk.bnk2,
    userBubbleColor: CkColors.error400,
    userBubbleTextColor: CkColors.neutral0,
    inputBorderColor: CkColors.warning400,
    userBubbleGradient: const LinearGradient(
      colors: [CkColors.warning400, CkColors.error400],
    ),
    textColor: CkColors.error100,
    secondaryTextColor: CkColors.error300,
    iconColor: CkColors.warning400,
    isDark: true,
  ),
];
