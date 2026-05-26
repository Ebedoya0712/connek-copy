import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/locale_provider.dart';
import '../providers/support_chat_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Colors
// ─────────────────────────────────────────────────────────────────────────────
const _kPrimary = CkColors.primary500;
const _kGradient = [CkColors.primary500, CkColors.primary700];

// ─────────────────────────────────────────────────────────────────────────────
// Support Chat Page
// ─────────────────────────────────────────────────────────────────────────────

class SupportChatPage extends ConsumerStatefulWidget {
  const SupportChatPage({super.key});

  @override
  ConsumerState<SupportChatPage> createState() => _SupportChatPageState();
}

class _SupportChatPageState extends ConsumerState<SupportChatPage> {
  final _msgCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    if (_scrollCtrl.hasClients) {
      Future.delayed(const Duration(milliseconds: 100), () {
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.animateTo(
            _scrollCtrl.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  void _send() {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty) return;
    _msgCtrl.clear();
    ref.read(supportChatProvider.notifier).sendMessage(text);
    _scrollToBottom();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(supportChatProvider);
    final t = ref.watch(translationProvider).value ?? {};
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final safeBottom = MediaQuery.paddingOf(context).bottom;

    // Auto-scroll when streaming
    ref.listen(supportChatProvider, (prev, next) {
      if (next.isStreaming || (prev?.messages.length != next.messages.length)) {
        _scrollToBottom();
      }
    });

    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral50;
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;

    return Scaffold(
      backgroundColor: bg,
      body: Column(
        children: [
          // ── Header ──────────────────────────────────────────────────
          _SupportHeader(isDark: isDark, t: t),

          // ── Quick suggestions (when no messages) ────────────────────
          if (state.messages.isEmpty && !state.isLoading)
            Expanded(
              child: _EmptyState(
                isDark: isDark,
                t: t,
                onSuggestion: (text) {
                  _msgCtrl.text = text;
                  _send();
                },
              ),
            )
          else
            // ── Messages ──────────────────────────────────────────────
            Expanded(
              child: ListView.builder(
                controller: _scrollCtrl,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                itemCount: state.messages.length +
                    (state.isStreaming ? 1 : 0),
                itemBuilder: (_, i) {
                  // Streaming bubble
                  if (i == state.messages.length) {
                    return _MessageBubble(
                      role: 'assistant',
                      content: state.streamingMessage ?? '...',
                      isDark: isDark,
                      isStreaming: true,
                    );
                  }
                  final msg = state.messages[i];
                  return _MessageBubble(
                    role: msg['role'] as String,
                    content: msg['content'] as String,
                    isDark: isDark,
                  );
                },
              ),
            ),

          // ── Error banner ────────────────────────────────────────────
          if (state.error != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: CkColors.error500.withValues(alpha: 0.1),
              child: Row(
                children: [
                  const Icon(HugeIcons.strokeRoundedAlert02, size: 16, color: CkColors.error500),
                  const SizedBox(width: 8),
                  Expanded(child: Text(state.error!, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.error500))),
                  GestureDetector(
                    onTap: () => ref.read(supportChatProvider.notifier).clearError(),
                    child: const Icon(HugeIcons.strokeRoundedCancel01, size: 16, color: CkColors.error500),
                  ),
                ],
              ),
            ),

          // ── Input bar ───────────────────────────────────────────────
          Container(
            padding: EdgeInsets.fromLTRB(16, 10, 8, safeBottom > 0 ? safeBottom : 12),
            decoration: BoxDecoration(
              color: cardBg,
              border: Border(
                top: BorderSide(
                  color: isDark ? CkColors.neutral0.withValues(alpha: 0.06) : CkColors.neutral1000.withValues(alpha: 0.06),
                ),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    constraints: const BoxConstraints(maxHeight: 120),
                    decoration: BoxDecoration(
                      color: isDark ? CkColors.neutral0.withValues(alpha: 0.06) : CkColors.neutral1000.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: TextField(
                      controller: _msgCtrl,
                      focusNode: _focusNode,
                      maxLines: null,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: isDark ? CkColors.neutral0 : CkColors.black87),
                      decoration: InputDecoration(
                        hintText: t['support_input_hint'] ?? 'Describe tu problema...',
                        hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: CkColors.neutral500),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: state.isStreaming ? () => ref.read(supportChatProvider.notifier).stopStreaming() : _send,
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: _kGradient),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      state.isStreaming ? HugeIcons.strokeRoundedStop : HugeIcons.strokeRoundedSent,
                      size: 18,
                      color: CkColors.neutral0,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Header
// ─────────────────────────────────────────────────────────────────────────────

class _SupportHeader extends StatelessWidget {
  final bool isDark;
  final Map<String, String> t;
  const _SupportHeader({required this.isDark, required this.t});

  @override
  Widget build(BuildContext context) {
    final safeTop = MediaQuery.paddingOf(context).top;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _kGradient,
        ),
      ),
      padding: EdgeInsets.fromLTRB(16, safeTop + 12, 16, 16),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.of(context).maybePop(),
            child: Container(
              width: 36, height: 36,
              decoration: BoxDecoration(
                color: CkColors.neutral0.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.arrow_back_ios_new_rounded, size: 16, color: CkColors.neutral0),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 36, height: 36,
            decoration: BoxDecoration(
              color: CkColors.neutral0.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: const Icon(HugeIcons.strokeRoundedCustomerService01, size: 18, color: CkColors.neutral0),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t['support_title'] ?? 'Soporte Connek',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 15, fontWeight: FontWeight.w700, color: CkColors.neutral0),
                ),
                Row(
                  children: [
                    Container(width: 6, height: 6, decoration: const BoxDecoration(color: CkColors.success500, shape: BoxShape.circle)),
                    const SizedBox(width: 5),
                    Text(
                      t['support_online'] ?? 'Online — Powered by Greg AI',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: CkColors.neutral0.withValues(alpha: 0.7)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // Clear chat
          PopupMenuButton<String>(
            icon: Icon(HugeIcons.strokeRoundedMoreVertical, size: 20, color: CkColors.neutral0.withValues(alpha: 0.8)),
            onSelected: (v) {
              if (v == 'clear') {
                final notifier = ProviderScope.containerOf(context).read(supportChatProvider.notifier);
                notifier.clearConversation();
              } else if (v == 'email') {
                final uri = Uri(scheme: 'mailto', path: 'support@connek.com', query: 'subject=Consulta de Soporte');
                launchUrl(uri);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'clear', child: Row(children: [
                const Icon(HugeIcons.strokeRoundedDelete02, size: 16), const SizedBox(width: 8),
                Text(t['support_clear'] ?? 'Limpiar chat', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13)),
              ])),
              PopupMenuItem(value: 'email', child: Row(children: [
                const Icon(HugeIcons.strokeRoundedMail01, size: 16), const SizedBox(width: 8),
                Text(t['support_email'] ?? 'Enviar correo', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13)),
              ])),
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Message Bubble
// ─────────────────────────────────────────────────────────────────────────────

class _MessageBubble extends StatelessWidget {
  final String role;
  final String content;
  final bool isDark;
  final bool isStreaming;

  const _MessageBubble({
    required this.role,
    required this.content,
    required this.isDark,
    this.isStreaming = false,
  });

  @override
  Widget build(BuildContext context) {
    final isUser = role == 'user';

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isUser) ...[
            Container(
              width: 30, height: 30,
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: _kGradient),
                shape: BoxShape.circle,
              ),
              child: const Icon(HugeIcons.strokeRoundedCustomerService01, size: 14, color: CkColors.neutral0),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.75,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isUser
                    ? _kPrimary
                    : (isDark ? CkBnk.bnk1 : CkColors.neutral0),
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: Radius.circular(isUser ? 18 : 4),
                  bottomRight: Radius.circular(isUser ? 4 : 18),
                ),
                border: isUser ? null : Border.all(
                  color: isDark ? CkColors.neutral0.withValues(alpha: 0.07) : CkColors.neutral1000.withValues(alpha: 0.06),
                ),
                boxShadow: [
                  BoxShadow(
                    color: CkColors.neutral1000.withValues(alpha: isDark ? 0.2 : 0.04),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: isUser
                  ? Text(
                      content,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: CkColors.neutral0, height: 1.4),
                    )
                  : MarkdownBody(
                      data: content + (isStreaming ? ' ●' : ''),
                      styleSheet: MarkdownStyleSheet(
                        p: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 14,
                          color: isDark ? CkColors.neutral0.withValues(alpha: 0.9) : CkColors.black87,
                          height: 1.5,
                        ),
                        code: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 12,
                          color: _kPrimary,
                          backgroundColor: isDark ? CkColors.neutral0.withValues(alpha: 0.06) : _kPrimary.withValues(alpha: 0.06),
                        ),
                        strong: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700),
                        listBullet: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: isDark ? CkColors.white70 : CkColors.black54),
                      ),
                    ),
            ),
          ),
          if (isUser) const SizedBox(width: 8),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Empty State — Quick suggestions
// ─────────────────────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final bool isDark;
  final Map<String, String> t;
  final ValueChanged<String> onSuggestion;

  const _EmptyState({required this.isDark, required this.t, required this.onSuggestion});

  @override
  Widget build(BuildContext context) {
    final suggestions = [
      (HugeIcons.strokeRoundedHelpCircle, t['support_q1'] ?? '¿Cómo creo una factura?'),
      (HugeIcons.strokeRoundedUserGroup, t['support_q2'] ?? '¿Cómo agrego un cliente?'),
      (HugeIcons.strokeRoundedCreditCard, t['support_q3'] ?? '¿Cómo configuro pagos?'),
      (HugeIcons.strokeRoundedSettings01, t['support_q4'] ?? '¿Cómo cambio mi perfil?'),
    ];

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72, height: 72,
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: _kGradient),
                borderRadius: BorderRadius.circular(22),
              ),
              child: const Icon(HugeIcons.strokeRoundedCustomerService01, size: 34, color: CkColors.neutral0),
            ),
            const SizedBox(height: 20),
            Text(
              t['support_welcome'] ?? '¿En qué puedo ayudarte?',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: isDark ? CkColors.neutral0 : CkColors.neutral800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              t['support_welcome_sub'] ?? 'Pregúntame cualquier cosa sobre Connek',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: CkColors.neutral500),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 28),
            ...suggestions.map((s) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GestureDetector(
                onTap: () => onSuggestion(s.$2),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color: isDark ? CkColors.neutral0.withValues(alpha: 0.06) : CkColors.neutral0,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral1000.withValues(alpha: 0.06),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(s.$1, size: 18, color: _kPrimary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          s.$2,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: isDark ? CkColors.neutral0.withValues(alpha: 0.8) : CkColors.black87,
                          ),
                        ),
                      ),
                      Icon(HugeIcons.strokeRoundedArrowRight01, size: 16, color: CkColors.neutral400),
                    ],
                  ),
                ),
              ),
            )),
          ],
        ),
      ),
    );
  }
}
