import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;
import 'dart:typed_data';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:uuid/uuid.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/api_config.dart';
import '../../../features/auth/providers/accounts_provider.dart';
import '../../../core/theme/app_tokens.dart';
import '../../chat/presentation/providers/chat_provider.dart';
import '../../chat/presentation/widgets/chat_background_layer.dart';
import '../../chat/presentation/widgets/chat_message_row.dart';
import '../../chat/presentation/widgets/modern_chat_input.dart';
import '../../chat/presentation/widgets/typing_indicator.dart';
import '../providers/greg_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class GregTestChatPage extends ConsumerStatefulWidget {
  final int businessId;
  const GregTestChatPage({super.key, required this.businessId});

  @override
  ConsumerState<GregTestChatPage> createState() => _GregTestChatPageState();
}

class _GregTestChatPageState extends ConsumerState<GregTestChatPage> {
  final ScrollController _scrollController = ScrollController();

  late final String _sessionId;

  // Local-only debug overlays (popup-injected staff/service/timeslot
  // pickers). They never hit the backend and are not persisted, so they
  // live alongside the real Realtime-backed message stream.
  final List<_LocalActionCard> _localActionCards = [];

  // In-flight uploads — rendered as right-aligned "uploading" bubbles
  // until the Supabase upload returns. Removed before we insert the
  // optimistic message with the actual URL.
  final List<_PendingUpload> _pendingUploads = [];

  // Passive status listener — `/greg/ws/listen/{session_id}` pushes
  // `{status, node}` events ("thinking", "idle", …). Used to toggle the
  // typing dots and label them with the current status.
  WebSocketChannel? _statusWs;
  StreamSubscription? _statusWsSub;
  String _gregStatus = 'idle';

  @override
  void initState() {
    super.initState();
    final gregState = ref.read(gregProvider);
    final gregId = gregState is GregLoaded ? gregState.greg.id : 0;
    _sessionId = 'greg_test_${gregId}_${const Uuid().v4()}';

    // Load Greg if not already loaded
    if (gregState is GregLoaded) {
      debugPrint(
          '[GregTest] Greg already loaded: subscriptionActive=${gregState.greg.subscriptionActive}');
    } else {
      final bizId = ref.read(businessIdProvider);
      debugPrint('[GregTest] Greg not loaded, bizId=$bizId — loading...');
      if (bizId != null) {
        ref.read(gregProvider.notifier).loadGreg(bizId);
      }
    }

    _connectStatusWebSocket();
  }

  @override
  void dispose() {
    _statusWsSub?.cancel();
    _statusWs?.sink.close();
    _scrollController.dispose();
    super.dispose();
  }

  /// Subscribe to `/greg/ws/listen/{sessionId}` for `{status, node}`
  /// events emitted while the backend processes a message. We only flip
  /// `_gregStatus` so the typing dots show until the backend reports
  /// `idle`. Receive-only; the page never sends on this channel.
  void _connectStatusWebSocket() {
    final baseUrl = ApiConfig.baseUrl;
    final wsUrl = baseUrl
        .replaceFirst('https://', 'wss://')
        .replaceFirst('http://', 'ws://');

    // Pass business_id so the agents-side proxy can attach the per-business
    // API key. Missing it is a warning during rollout; once enforcement is on
    // the backend, the WS will be rejected without it.
    final bizId = widget.businessId;
    final qs = bizId > 0 ? '?business_id=$bizId' : '';
    if (bizId <= 0) {
      debugPrint(
          '[GregTest] WARNING: connecting status WS without business_id — '
          'auth will fail once enforced');
    }
    final uri = Uri.parse('$wsUrl/greg/ws/listen/$_sessionId$qs');

    debugPrint('[GregTest] Connecting status WS to $uri');

    try {
      _statusWs = WebSocketChannel.connect(uri);
      _statusWs!.ready.then((_) {
        debugPrint('[GregTest] status WS ready (handshake OK)');
      }).catchError((e) {
        debugPrint('[GregTest] status WS handshake failed: $e');
      });
      _statusWsSub = _statusWs!.stream.listen(
        (raw) {
          if (!mounted) return;
          try {
            final data = jsonDecode(raw as String) as Map<String, dynamic>;
            final status = data['status'] as String?;
            if (status != null && status != _gregStatus) {
              setState(() => _gregStatus = status);
              debugPrint(
                  '[GregTest] status=$status node=${data['node']}');
            }
          } catch (e) {
            debugPrint('[GregTest] status WS parse error: $e');
          }
        },
        onError: (e) => debugPrint('[GregTest] status WS error: $e'),
        onDone: () => debugPrint('[GregTest] status WS closed'),
      );
    } catch (e) {
      debugPrint('[GregTest] status WS connect failed: $e');
    }
  }

  bool _sendInFlight = false;

  /// Inserts an optimistic user bubble into `gregProvider`'s session
  /// cache, then POSTs to `/greg/greg-test`. The backend persists the
  /// message in `messages_test` and Greg's reply arrives back via
  /// Supabase Realtime — both rows reconcile the optimistic entry.
  Future<void> _sendText(String text) async {
    if (text.isEmpty || _sendInFlight) return;
    final businessId = ref.read(businessIdProvider);
    if (businessId == null) return;
    _sendInFlight = true;

    ref.read(gregProvider.notifier).addOptimisticTestMessage(
          _sessionId,
          GregTestMessage(
            id: -DateTime.now().millisecondsSinceEpoch,
            sessionId: _sessionId,
            content: text,
            contentType: 'text',
            senderBusiness: true,
            createdAt: DateTime.now(),
          ),
        );
    _scrollToBottom();

    try {
      await ref.read(gregServiceProvider).sendGregTest(
            content: text,
            contentType: 'text',
            sessionId: _sessionId,
            businessId: businessId,
          );
    } catch (e) {
      debugPrint('[GregTest] HTTP send error: $e');
    } finally {
      _sendInFlight = false;
    }
  }

  /// Mirrors `chat_page._uploadAndSend` but adapted for greg-test's
  /// transport (WS/HTTP via `gregService.sendGregTest`). Uploads the
  /// picked file to Supabase Storage under
  /// `business/{businessId}/greg/test/{sessionId}/...`, builds the same
  /// content payload chat_page produces, then ships it to Greg. The
  /// backend creates the chatbot_test row if needed and persists the
  /// message in `messages_test`.
  Future<void> _uploadAndSend(File file, String type) async {
    // type is one of: 'image' | 'camera' | 'video' | 'audio:DURATION_MS'
    // | 'document'/'file'
    String contentType = 'file';
    int audioDurationMs = 0;
    if (type.startsWith('audio')) {
      contentType = 'audio';
      final parts = type.split(':');
      if (parts.length > 1) audioDurationMs = int.tryParse(parts[1]) ?? 0;
    } else if (type == 'image' || type == 'camera') {
      contentType = 'image';
    } else if (type == 'video') {
      contentType = 'video';
    } else if (type == 'document') {
      contentType = 'document';
    }

    final businessId = ref.read(businessIdProvider);
    if (businessId == null) return;

    // `dart:io File.readAsBytes()` throws `Unsupported operation: _Namespace`
    // on Flutter web (no real filesystem). Wrap into an `XFile` which knows
    // how to fetch from blob URLs and reads bytes the same way on every
    // platform. Mirrors what chat_page does at its `_uploadAndSend` entry.
    final xfile = XFile(file.path);

    // On web, prefer eagerly-cached bytes from webAudioBytesCache. The blob
    // URL may have become stale if the user started a new recording after
    // this upload was queued.
    final Uint8List bytes;
    if (kIsWeb && webAudioBytesCache.containsKey(file.path)) {
      bytes = webAudioBytesCache.remove(file.path)!;
    } else {
      bytes = await xfile.readAsBytes();
    }

    // On web, blob URLs produce file names without extensions which breaks
    // MIME type detection during Supabase Storage upload. Mirror the chat
    // page's filename synthesis (incl. magic-byte sniffing for documents).
    String fileName = xfile.name.isNotEmpty
        ? xfile.name
        : file.path.split('/').last.split(r'\').last;
    if (kIsWeb && !fileName.contains('.')) {
      final ts = DateTime.now().millisecondsSinceEpoch;
      switch (contentType) {
        case 'audio':
          fileName = 'audio_$ts.webm';
          break;
        case 'image':
          fileName = 'image_$ts.png';
          break;
        case 'video':
          fileName = 'video_$ts.webm';
          break;
        default:
          String inferredExt = 'bin';
          if (bytes.length >= 4) {
            final h0 = bytes[0], h1 = bytes[1], h2 = bytes[2], h3 = bytes[3];
            if (h0 == 0x25 && h1 == 0x50 && h2 == 0x44 && h3 == 0x46) {
              inferredExt = 'pdf';
            } else if (h0 == 0x50 && h1 == 0x4B) {
              inferredExt = 'zip';
            } else if (h0 == 0xD0 && h1 == 0xCF && h2 == 0x11 && h3 == 0xE0) {
              inferredExt = 'doc';
            } else if (h0 == 0xFF && h1 == 0xD8 && h2 == 0xFF) {
              inferredExt = 'jpg';
            } else if (h0 == 0x89 && h1 == 0x50 && h2 == 0x4E && h3 == 0x47) {
              inferredExt = 'png';
            }
          }
          fileName = 'file_$ts.$inferredExt';
          break;
      }
    }

    // Show an "uploading" bubble in the timeline while the file is in
    // flight. Removed in either branch below so the user always sees the
    // upload land or fail explicitly.
    final pending = _PendingUpload(
      fileName: fileName,
      contentType: contentType,
      sizeBytes: bytes.length,
      createdAt: DateTime.now(),
    );
    if (mounted) setState(() => _pendingUploads.add(pending));
    _scrollToBottom();

    // Upload to bucket "business" under {businessId}/greg/test/{sessionId}/...
    debugPrint(
        '[GregTest] uploading $fileName (${bytes.length}B, $contentType) → '
        'business/$businessId/greg/test/$_sessionId/');
    final url = await ref.read(chatProvider.notifier).uploadFile(
          bytes,
          fileName,
          0, // unused — pathPrefix and metadata override the default folder
          bucket: 'business',
          pathPrefix: '$businessId/greg/test/$_sessionId',
          metadata: {
            'business_id': businessId.toString(),
            'session_id': _sessionId,
          },
        );
    if (mounted) setState(() => _pendingUploads.remove(pending));
    if (url == null) {
      debugPrint('[GregTest] upload returned null URL');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Upload failed — check console')),
        );
      }
      return;
    }
    debugPrint('[GregTest] upload OK → $url');

    // Build content payload exactly like chat_page does
    late final String content;
    if (contentType == 'audio') {
      content = jsonEncode({'url': url, 'duration_ms': audioDurationMs});
    } else if (contentType == 'document' || contentType == 'file') {
      content = jsonEncode({
        'url': url,
        'name': fileName,
        'size': bytes.lengthInBytes,
      });
    } else {
      content = url;
    }

    // Optimistic insert into the session cache. Realtime reconciles when
    // the backend persists the row to `messages_test`.
    ref.read(gregProvider.notifier).addOptimisticTestMessage(
          _sessionId,
          GregTestMessage(
            id: -DateTime.now().millisecondsSinceEpoch,
            sessionId: _sessionId,
            content: content,
            contentType: contentType,
            senderBusiness: true,
            createdAt: DateTime.now(),
          ),
        );
    _scrollToBottom();

    // POST to the backend — it persists the row in messages_test and
    // invokes Greg, whose response also lands in messages_test. Both
    // arrive on the page via Realtime.
    debugPrint('[GregTest] POST greg-test type=$contentType session=$_sessionId');
    try {
      await ref.read(gregServiceProvider).sendGregTest(
            content: content,
            contentType: contentType,
            sessionId: _sessionId,
            businessId: businessId,
          );
    } catch (e) {
      debugPrint('[GregTest] HTTP send error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Send failed: $e')),
        );
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent + 200,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = AppColors.scaffold(context);
    final surfaceColor = AppColors.surface(context);
    final primaryColor = AppColors.primary(context);
    final mutedColor = AppColors.muted(context);
    final outlineColor = AppColors.outline(context);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // ── Header ──────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 12),
              decoration: BoxDecoration(
                color: surfaceColor,
                border: Border(
                  bottom: BorderSide(
                    color: outlineColor.withValues(alpha: 0.3),
                  ),
                ),
              ),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => context.pop(),
                    icon: Icon(
                      HugeIcons.strokeRoundedArrowLeft01,
                      color: primaryColor,
                      size: 22,
                    ),
                  ),
                  Builder(builder: (_) {
                    final gregState = ref.watch(gregProvider);
                    final isActive = gregState is GregLoaded &&
                        gregState.greg.subscriptionActive;
                    return SizedBox(
                      width: 42,
                      height: 42,
                      child: Stack(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              image: DecorationImage(
                                image: AssetImage('assets/images/Greg_Top_Bot_CArd.png'),
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                          Positioned(
                            right: 0,
                            top: 0,
                            child: Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: isActive
                                    ? CkColors.success500
                                    : CkColors.error500,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: surfaceColor,
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Greg',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: primaryColor,
                          ),
                        ),
                        Text(
                          _sessionId.length > 28
                              ? '${_sessionId.substring(0, 28)}...'
                              : _sessionId,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 11,
                            color: mutedColor,
                            fontWeight: FontWeight.w400,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    icon: Icon(
                      HugeIcons.strokeRoundedMoreVertical,
                      color: mutedColor,
                      size: 20,
                    ),
                    color: surfaceColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: outlineColor.withValues(alpha: 0.2),
                      ),
                    ),
                    onSelected: (type) {
                      setState(() {
                        _localActionCards.add(_LocalActionCard(
                          actionType: type,
                          createdAt: DateTime.now(),
                        ));
                      });
                      _scrollToBottom();
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'staff',
                        child: Row(
                          children: [
                            Icon(HugeIcons.strokeRoundedUser, size: 18, color: primaryColor),
                            const SizedBox(width: 10),
                            Text('Select Staff', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: primaryColor)),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'service',
                        child: Row(
                          children: [
                            Icon(HugeIcons.strokeRoundedBriefcase01, size: 18, color: primaryColor),
                            const SizedBox(width: 10),
                            Text('Select Service', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: primaryColor)),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'timeslot',
                        child: Row(
                          children: [
                            Icon(HugeIcons.strokeRoundedClock01, size: 18, color: primaryColor),
                            const SizedBox(width: 10),
                            Text('Select Time Slot', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: primaryColor)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // ── Messages ────────────────────────────────────────────
            Expanded(
              child: Stack(
                children: [
                  // Background layer — greg-test has no per-conversation
                  // theme so we pass an empty path which renders as a
                  // transparent layer behind the message list (the
                  // scaffold background shows through).
                  const Positioned.fill(
                    child: ChatBackgroundLayer(path: ''),
                  ),
                  StreamBuilder<List<GregTestMessage>>(
                    stream: ref
                        .read(gregProvider.notifier)
                        .getTestMessagesStream(_sessionId),
                    builder: (context, snapshot) {
                      // Stream emits descending; render ascending so newest
                      // sits at the bottom (chat convention). Action cards
                      // are merged in by their createdAt timestamp.
                      final desc = snapshot.data ?? const <GregTestMessage>[];
                      final asc = desc.reversed.toList();
                      final timeline = <_TimelineEntry>[
                        ...asc.map(_TimelineEntry.message),
                        ..._localActionCards.map(_TimelineEntry.action),
                        ..._pendingUploads.map(_TimelineEntry.pending),
                      ]..sort((a, b) =>
                          a.createdAt.compareTo(b.createdAt));

                      // Typing dots driven by the backend status WS:
                      // visible whenever Greg is doing anything other than
                      // sitting `idle`. We OR with the "last is user"
                      // heuristic to bridge the moment between sending and
                      // the first status event arriving.
                      final showTyping = _gregStatus != 'idle' ||
                          (asc.isNotEmpty && asc.last.senderBusiness);

                      if (timeline.isEmpty && !showTyping) {
                        return _buildEmptyState(primaryColor, mutedColor);
                      }

                      // Schedule auto-scroll after the frame so newly
                      // arrived messages stay visible.
                      _scrollToBottom();

                      return ListView.builder(
                        controller: _scrollController,
                        padding:
                            const EdgeInsets.fromLTRB(16, 20, 16, 16),
                        itemCount:
                            timeline.length + (showTyping ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == timeline.length && showTyping) {
                            // Surface the backend status next to the dots
                            // ("thinking", "tool", …). Falls back to
                            // plain "Greg" before the WS reports anything.
                            final label = _gregStatus == 'idle'
                                ? 'Greg'
                                : 'Greg · $_gregStatus';
                            return Align(
                              alignment: Alignment.centerLeft,
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                    0, 0, 0, 8),
                                child: TypingIndicator(
                                  isDark: isDark,
                                  partnerName: label,
                                ),
                              ),
                            );
                          }
                          final entry = timeline[index];
                          if (entry.pending != null) {
                            return _PendingUploadBubble(
                              pending: entry.pending!,
                              isDark: isDark,
                            );
                          }
                          if (entry.action != null) {
                            final action = entry.action!;
                            return _ChatActionCard(
                              actionType: action.actionType,
                              selectedValue: action.selectedValue,
                              isDark: isDark,
                              mutedColor: mutedColor,
                              onTap: action.selectedValue == null
                                  ? () => _showSelectionSheet(
                                        context,
                                        action.actionType,
                                        (value) => setState(() {
                                          action.selectedValue = value;
                                        }),
                                      )
                                  : null,
                            );
                          }
                          final msg = entry.message!;
                          return ChatMessageRow(
                            content: msg.content,
                            contentType: msg.contentType,
                            isMe: msg.senderBusiness,
                            isDark: isDark,
                            createdAt: msg.createdAt,
                            status: msg.isOptimistic ? 'sending' : 'sent',
                            senderClient: msg.senderBusiness,
                            senderBot: !msg.senderBusiness,
                            contactName:
                                msg.senderBusiness ? null : 'Greg',
                            contactImage:
                                'assets/images/Greg_Top_Bot_CArd.png',
                          );
                        },
                      );
                    },
                  ),
                ],
              ),
            ),

            // ── Input ───────────────────────────────────────────────
            ModernChatInput(
              onSendMessage: (text, {contentType}) => _sendText(text),
              onSendFile: (file, type) => _uploadAndSend(file, type),
              isBusinessMode: true,
              hasPendingInvoice: false,
              hasRequestedService: false,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(Color primary, Color muted) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              image: DecorationImage(
                image: AssetImage('assets/images/Greg_Top_Bot_CArd.png'),
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Ask Greg anything',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: primary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Test your AI assistant',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14,
              color: muted,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Selection Sheet ─────────────────────────────────────────────────────────

const Map<String, List<String>> _kDummyOptions = <String, List<String>>{
  'staff': ['Maria Lopez', 'Carlos Rivera', 'Ana Martinez'],
  'service': ['Haircut & Style', 'Beard Trim', 'Full Package'],
  'timeslot': ['9:00 AM', '10:30 AM', '2:00 PM'],
};

void _showSelectionSheet(
  BuildContext context,
  String actionType,
  void Function(String value) onSelect,
) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
  final options = _kDummyOptions[actionType] ?? [];
  final (IconData icon, String title) = switch (actionType) {
    'staff' => (HugeIcons.strokeRoundedUser, 'Select Staff'),
    'service' => (HugeIcons.strokeRoundedBriefcase01, 'Select Service'),
    'timeslot' => (HugeIcons.strokeRoundedClock01, 'Select Time Slot'),
    _ => (HugeIcons.strokeRoundedTask01, 'Select'),
  };
  const accent = CkColors.primary500;

  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => Container(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: CkColors.neutral500.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: accent, size: 18),
            ),
            const SizedBox(width: 12),
            Text(
              title,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
              ),
            ),
          ]),
          const SizedBox(height: 20),
          ...options.map((option) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              onTap: () {
                onSelect(option);
                Navigator.pop(ctx);
              },
              borderRadius: BorderRadius.circular(14),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: isDark
                      ? CkColors.neutral0.withValues(alpha: 0.05)
                      : CkColors.neutral1000.withValues(alpha: 0.03),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.08)
                        : CkColors.neutral1000.withValues(alpha: 0.06),
                  ),
                ),
                child: Text(
                  option,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: isDark ? CkColors.neutral0 : CkColors.black87,
                  ),
                ),
              ),
            ),
          )),
        ],
      ),
    ),
  );
}

// ─── ChatAction Card ─────────────────────────────────────────────────────────

class _ChatActionCard extends StatelessWidget {
  final String actionType;
  final String? selectedValue;
  final bool isDark;
  final Color mutedColor;
  final VoidCallback? onTap;

  const _ChatActionCard({
    required this.actionType,
    this.selectedValue,
    required this.isDark,
    required this.mutedColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final (IconData icon, String title) = switch (actionType) {
      'staff' => (HugeIcons.strokeRoundedUser, 'Staff Selection'),
      'service' => (HugeIcons.strokeRoundedBriefcase01, 'Service Selection'),
      'timeslot' => (HugeIcons.strokeRoundedClock01, 'Time Slot'),
      _ => (HugeIcons.strokeRoundedTask01, 'Action'),
    };

    const accent = CkColors.primary500;
    final isSelected = selectedValue != null;

    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(left: 36, bottom: 8),
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.72,
          ),
          decoration: BoxDecoration(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.04)
                : CkColors.neutral1000.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected
                  ? CkColors.success500.withValues(alpha: 0.4)
                  : accent.withValues(alpha: 0.2),
            ),
          ),
          child: IntrinsicHeight(
            child: Row(
              children: [
                // Accent left strip
                Container(
                  width: 4,
                  decoration: BoxDecoration(
                    color: isSelected ? CkColors.success500 : accent,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(16),
                      bottomLeft: Radius.circular(16),
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: isSelected
                                ? CkColors.success500.withValues(alpha: 0.12)
                                : accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            isSelected ? HugeIcons.strokeRoundedCheckmarkCircle01 : icon,
                            size: 18,
                            color: isSelected ? CkColors.success500 : accent,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                title,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? CkColors.neutral0 : CkColors.black87,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                isSelected ? selectedValue! : 'Tap to select',
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 12,
                                  fontWeight: isSelected ? FontWeight.w500 : FontWeight.w400,
                                  color: isSelected
                                      ? CkColors.success500
                                      : mutedColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!isSelected)
                          Icon(
                            HugeIcons.strokeRoundedArrowRight01,
                            size: 16,
                            color: mutedColor,
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Pending upload bubble ──────────────────────────────────────────────────

/// Right-aligned placeholder shown while a file is being pushed to
/// Supabase Storage. Disappears once the upload resolves and the real
/// optimistic message takes its place.
class _PendingUploadBubble extends StatelessWidget {
  final _PendingUpload pending;
  final bool isDark;
  const _PendingUploadBubble({required this.pending, required this.isDark});

  String _kbLabel(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  IconData _iconFor(String contentType) {
    switch (contentType) {
      case 'image':
        return HugeIcons.strokeRoundedImage01;
      case 'video':
        return HugeIcons.strokeRoundedVideo01;
      case 'audio':
        return HugeIcons.strokeRoundedMic01;
      default:
        return HugeIcons.strokeRoundedFile01;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.72,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [CkColors.primary500, CkColors.primary700],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
              bottomLeft: Radius.circular(20),
              bottomRight: Radius.circular(4),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(CkColors.neutral0),
                ),
              ),
              const SizedBox(width: 10),
              Icon(_iconFor(pending.contentType),
                  size: 16, color: CkColors.neutral0),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      pending.fileName,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: CkColors.neutral0,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      'Uploading · ${_kbLabel(pending.sizeBytes)}',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 11,
                        fontWeight: FontWeight.w400,
                        color: CkColors.neutral0.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Local-only action overlay ──────────────────────────────────────────────

/// In-memory debug fixture injected via the header popup menu. Never
/// persisted — these cards are UI demos for staff/service/timeslot
/// selection sheets, completely independent from the messages stream.
class _LocalActionCard {
  final String actionType; // 'staff' | 'service' | 'timeslot'
  final DateTime createdAt;
  String? selectedValue;
  _LocalActionCard({
    required this.actionType,
    required this.createdAt,
  });
}

/// Sum-type for the rendered timeline: real messages from the
/// Realtime-backed stream, local action overlays, or in-flight uploads.
class _TimelineEntry {
  final GregTestMessage? message;
  final _LocalActionCard? action;
  final _PendingUpload? pending;
  _TimelineEntry._(this.message, this.action, this.pending);

  factory _TimelineEntry.message(GregTestMessage m) =>
      _TimelineEntry._(m, null, null);
  factory _TimelineEntry.action(_LocalActionCard a) =>
      _TimelineEntry._(null, a, null);
  factory _TimelineEntry.pending(_PendingUpload p) =>
      _TimelineEntry._(null, null, p);

  DateTime get createdAt =>
      message?.createdAt ?? action?.createdAt ?? pending!.createdAt;
}

/// In-flight upload metadata used to render a placeholder bubble while
/// the file is being pushed to Supabase Storage.
class _PendingUpload {
  final String fileName;
  final String contentType;
  final int sizeBytes;
  final DateTime createdAt;
  _PendingUpload({
    required this.fileName,
    required this.contentType,
    required this.sizeBytes,
    required this.createdAt,
  });
}
