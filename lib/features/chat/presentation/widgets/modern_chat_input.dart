import 'dart:async';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// On web the recorder returns blob URLs that may become stale once a new
/// recording starts. We eagerly read the bytes in [_stopRecording] and park
/// them here so [_uploadAndSend] in chat_page.dart can grab them reliably.
final Map<String, Uint8List> webAudioBytesCache = {};

/// Modern Chat Input with shadcn-inspired design
/// Supports: Text, Voice, Images, Videos, Documents, Files, Emojis
class ModernChatInput extends ConsumerStatefulWidget {
  final Function(String text, {String? contentType}) onSendMessage;
  final Function(File file, String type) onSendFile;
  final VoidCallback? onTypingStart;
  final VoidCallback? onTypingStop;
  /// Business-only: opens the invoice creator to request payment.
  final VoidCallback? onRequestPayment;
  /// Client-only: sends an invoice request to the business on the other side.
  final VoidCallback? onRequestInvoice;
  /// Opens the pay / view-invoice sheet for invoices tied to this chat.
  final VoidCallback? onPayOrViewInvoice;
  /// Whether the caller is acting as a business in this chat. Controls which
  /// of [onRequestPayment] / [onRequestInvoice] is exposed in the + menu.
  final bool isBusinessMode;
  /// Show the "Pagar / Ver factura" entry only when there's at least one
  /// invoice the user can interact with.
  final bool hasPendingInvoice;
  /// Client-mode gate for "Solicitar Factura": true when the current client
  /// has at least one lead/booking with the business on the other side of
  /// this chat. If false, the option is hidden (no service = no invoice to
  /// request).
  final bool hasRequestedService;

  // ── Chat actions migrated from the 3-dot menu ───────────────────────────
  // Each fires the same `_sendChatAction(...)` flow the host page used; we
  // surface them here so the user gets one entry point instead of two.
  final VoidCallback? onActionNegotiate;
  final VoidCallback? onActionCatalog;
  final VoidCallback? onActionQuote;
  final VoidCallback? onActionBook;
  final VoidCallback? onActionRate;
  final VoidCallback? onActionNotifications;

  // ── Suggestion pills (sit on top of the input) ──────────────────────────
  // When non-null, each entry renders as a tappable pill above the input.
  // When the user taps a pill, [onSuggestionTap] fires; if not provided,
  // the pill text is sent as a plain message.
  final List<String>? suggestions;
  final void Function(String suggestion)? onSuggestionTap;

  // ── Greg AI toggle (next to the "+" pill) ───────────────────────────────
  // When [gregToggleEnabled] is true, a circular avatar of Greg appears
  // between the "+" and the text input. Tapping it flips [gregActive]:
  //   active   → colourful gradient ring around the avatar; the bot picks
  //              up incoming messages and replies on behalf of the business
  //   inactive → gray ring; the business owner handles the chat manually
  final bool gregToggleEnabled;
  final bool gregActive;
  final String? gregImage;
  final VoidCallback? onGregToggle;

  const ModernChatInput({
    super.key,
    required this.onSendMessage,
    required this.onSendFile,
    this.onTypingStart,
    this.onTypingStop,
    this.onRequestPayment,
    this.onRequestInvoice,
    this.onPayOrViewInvoice,
    this.isBusinessMode = false,
    this.hasPendingInvoice = false,
    this.hasRequestedService = false,
    this.onActionNegotiate,
    this.onActionCatalog,
    this.onActionQuote,
    this.onActionBook,
    this.onActionRate,
    this.onActionNotifications,
    this.suggestions,
    this.onSuggestionTap,
    this.gregToggleEnabled = false,
    this.gregActive = false,
    this.gregImage,
    this.onGregToggle,
  });

  @override
  ConsumerState<ModernChatInput> createState() => _ModernChatInputState();
}

class _ModernChatInputState extends ConsumerState<ModernChatInput>
    with SingleTickerProviderStateMixin {
  final TextEditingController _textController = TextEditingController();
  final AudioRecorder _audioRecorder = AudioRecorder();
  final FocusNode _focusNode = FocusNode();

  bool _isRecording = false;
  bool _isLocked = false;
  // final bool _showEmojiPicker = false; // Unused
  bool _showAttachmentMenu = false;
  DateTime? _startTime;
  Timer? _timer;
  Timer? _typingTimer;
  String _durationText = "0:00";
  late AnimationController _animController;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 1.1).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeInOut),
    );

    _textController.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    setState(() {});

    // Typing indicator logic
    if (_textController.text.isNotEmpty) {
      widget.onTypingStart?.call();
      _typingTimer?.cancel();
      _typingTimer = Timer(const Duration(seconds: 2), () {
        widget.onTypingStop?.call();
      });
    } else {
      widget.onTypingStop?.call();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _typingTimer?.cancel();
    _textController.dispose();
    _audioRecorder.dispose();
    _animController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _startRecording() async {
    // On web `hasPermission()` returns false whenever the browser's
    // mic-permission state is "prompt" (i.e. never asked). Bailing here
    // means the user taps the mic and nothing happens — we never actually
    // prompt them. On mobile the record plugin can ask natively, so we
    // still honour a hard "denied" there.
    if (!kIsWeb) {
      try {
        final hasPerm = await _audioRecorder.hasPermission();
        if (!hasPerm) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Permiso de micrófono denegado. Actívalo en Configuración.',
                ),
              ),
            );
          }
          return;
        }
      } catch (_) {
        // Plugin not fully ready — fall through and let start() surface the
        // real error below.
      }
    }

    try {
      // On web we must use an encoder the browser supports natively (opus in
      // WebM). On mobile we stick with AAC in an .m4a container. Picking the
      // right extension lets the Supabase upload path stamp the right MIME.
      final RecordConfig config;
      final String extension;
      if (kIsWeb) {
        config = const RecordConfig(encoder: AudioEncoder.opus);
        extension = 'webm';
      } else {
        config = const RecordConfig(encoder: AudioEncoder.aacLc);
        extension = 'm4a';
      }

      String path = '';
      if (!kIsWeb) {
        final dir = await getTemporaryDirectory();
        path =
            '${dir.path}/audio_${DateTime.now().millisecondsSinceEpoch}.$extension';
      }

      // On web this call triggers the browser's mic-permission prompt. If the
      // user denies, it throws — caught below and shown as a SnackBar.
      await _audioRecorder.start(config, path: path);

      setState(() {
        _isRecording = true;
        _startTime = DateTime.now();
        _isLocked = false;
      });

      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        final duration = DateTime.now().difference(_startTime!);
        final minutes = duration.inMinutes.toString().padLeft(1, '0');
        final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
        setState(() {
          _durationText = '$minutes:$seconds';
        });
      });
    } catch (e) {
      debugPrint('Error starting record: $e');
      if (!mounted) return;
      final msg = e.toString().toLowerCase();
      final friendly = msg.contains('permission') ||
              msg.contains('notallowed') ||
              msg.contains('denied')
          ? 'Debes permitir el acceso al micrófono en tu navegador para grabar audios.'
          : 'No se pudo iniciar la grabación: $e';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(friendly),
          backgroundColor: CkColors.error500,
        ),
      );
    }
  }

  Future<void> _stopRecording({bool cancel = false}) async {
    _timer?.cancel();
    final path = await _audioRecorder.stop();

    if (!_isRecording) return;
    final recordedDurationMs =
        _startTime != null ? DateTime.now().difference(_startTime!).inMilliseconds : 0;
    setState(() {
      _isRecording = false;
      _isLocked = false;
      _durationText = '0:00';
    });

    if (cancel || path == null) return;
    if (recordedDurationMs <= 500) return; // too short, discard

    // On web, eagerly read the blob URL bytes NOW before a subsequent
    // recording can invalidate the blob. Cache them so the upload handler
    // can retrieve them by path key.
    if (kIsWeb) {
      try {
        final xf = XFile(path);
        final bytes = await xf.readAsBytes();
        webAudioBytesCache[path] = bytes;
      } catch (e) {
        debugPrint('\u26a0\ufe0f Error eagerly reading audio blob: $e');
      }
    }

    // Encode duration in the type so the upload handler can include it in
    // the message metadata: "audio:15200" → type=audio, durationMs=15200.
    widget.onSendFile(File(path), 'audio:$recordedDurationMs');
  }

  void _handleSendText() {
    if (_textController.text.trim().isNotEmpty) {
      widget.onSendMessage(_textController.text.trim());
      _textController.clear();
      widget.onTypingStop?.call();
    }
  }

  /// Tap-to-record: a single tap starts recording and auto-locks the UI
  /// so the send / cancel buttons appear immediately. Long-press still
  /// works for the original swipe-to-cancel interaction.
  Future<void> _handleMicTap() async {
    if (_isRecording) return; // long-press flow already active
    await _startRecording();
    // Auto-lock so the recording UI shows send/cancel buttons instead of
    // the "swipe to cancel" hint (which only makes sense for long-press).
    if (mounted && _isRecording) {
      setState(() => _isLocked = true);
    }
  }

  void _insertEmoji(String emoji) {
    final value = _textController.value;
    final text = value.text;
    final selection = value.selection;

    final start = selection.start < 0 ? text.length : selection.start;
    final end = selection.end < 0 ? text.length : selection.end;

    final newText = text.replaceRange(start, end, emoji);
    final newOffset = start + emoji.length;

    _textController.value = value.copyWith(
      text: newText,
      selection: TextSelection.collapsed(offset: newOffset),
      composing: TextRange.empty,
    );

    _focusNode.requestFocus();
  }

  Widget _buildCameraButton(bool isDark) {
    final fg = isDark ? CkColors.neutral400 : CkColors.neutral500;
    return PopupMenuButton<String>(
      tooltip: 'Multimedia',
      offset: const Offset(0, -160),
      position: PopupMenuPosition.over,
      color: isDark ? CkBnk.bnk2 : CkColors.neutral0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      onSelected: _pickFile,
      itemBuilder: (context) => [
        _mediaItem('camera', HugeIcons.strokeRoundedCamera01, 'Foto', isDark),
        _mediaItem('video', HugeIcons.strokeRoundedVideo01, 'Video', isDark),
        _mediaItem('image', HugeIcons.strokeRoundedImage01, 'Imagen', isDark),
      ],
      child: Icon(
        HugeIcons.strokeRoundedCamera01,
        color: isDark ? CkColors.white54 : CkColors.black54,
        size: 32,
      ),
    );
  }

  PopupMenuItem<String> _mediaItem(
    String value,
    IconData icon,
    String label,
    bool isDark,
  ) {
    return PopupMenuItem<String>(
      value: value,
      child: Row(
        children: [
          Icon(
            icon,
            size: 18,
            color: CkColors.info500,
          ),
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: isDark ? CkColors.neutral0 : CkColors.black87,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickFile(String type) async {
    setState(() => _showAttachmentMenu = false);

    try {
      if (type == 'image') {
        final picker = ImagePicker();
        final XFile? image = await picker.pickImage(
          source: ImageSource.gallery,
        );
        if (image != null) {
          widget.onSendFile(File(image.path), 'image');
        }
      } else if (type == 'camera') {
        final picker = ImagePicker();
        final XFile? image = await picker.pickImage(source: ImageSource.camera);
        if (image != null) {
          widget.onSendFile(File(image.path), 'image');
        }
      } else if (type == 'video') {
        final picker = ImagePicker();
        final XFile? video = await picker.pickVideo(
          source: ImageSource.gallery,
        );
        if (video != null) {
          widget.onSendFile(File(video.path), 'video');
        }
      } else if (type == 'document') {
        final result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: [
            'pdf',
            'doc',
            'docx',
            'txt',
            'xlsx',
            'xls',
            'ppt',
            'pptx',
          ],
        );
        if (result != null && result.files.single.path != null) {
          widget.onSendFile(File(result.files.single.path!), 'document');
        }
      } else if (type == 'file') {
        final result = await FilePicker.platform.pickFiles();
        if (result != null && result.files.single.path != null) {
          widget.onSendFile(File(result.files.single.path!), 'file');
        }
      }
    } catch (e) {
      debugPrint('Error picking file: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasText = _textController.text.trim().isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? CkColors.neutral1000 : CkColors.neutral50,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Attachment Menu
          if (_showAttachmentMenu) _buildAttachmentMenu(isDark),

          // Suggestion pills (only when no text + not recording)
          if (!hasText && !_isRecording) _buildSuggestionPills(isDark),

          // Main Input Area
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 14),
            child: _isRecording
                ? _buildRecordingUI(isDark)
                : _buildInputUI(isDark, hasText),
          ),
        ],
      ),
    );
  }

  // Soft accent palette rotated per pill: [accent, lightSurface, darkSurface]
  static const List<List<Color>> _pillAccents = [
    [CkColors.primary400, CkColors.secondary100, CkColors.neutral800], // violet
    [CkColors.success600, CkColors.success50, CkColors.neutral800], // green
    [CkColors.info500, CkColors.primary50, CkColors.neutral800], // sky
    [CkColors.warning500, CkColors.warning50, Color(0xFF3A2A10)], // amber
    [CkColors.secondary500, CkColors.error50, CkColors.neutral800], // pink
  ];

  Widget _buildSuggestionPills(bool isDark) {
    final items = widget.suggestions;
    if (items == null || items.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: List.generate(items.length, (i) {
            return _buildSuggestionPill(items[i], i, isDark);
          }),
        ),
      ),
    );
  }

  Widget _buildSuggestionPill(String label, int index, bool isDark) {
    final accent = _pillAccents[index % _pillAccents.length];
    final accentColor = accent[0];
    final surface = isDark ? accent[2] : accent[1];

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () {
            final cb = widget.onSuggestionTap;
            if (cb != null) {
              cb(label);
            } else {
              widget.onSendMessage(label);
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  surface,
                  isDark
                      ? Color.alphaBlend(
                          accentColor.withValues(alpha: 0.08),
                          CkColors.neutral900,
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
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: isDark ? 0.20 : 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    HugeIcons.strokeRoundedSparkles,
                    size: 13,
                    color: accentColor,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? CkColors.neutral0 : CkColors.neutral900,
                    letterSpacing: 0.1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInputUI(bool isDark, bool hasText) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // ── "+" pill (separate glass capsule on the left) ──
        // User asked for this much smaller — old size was a 60 px
        // square that took 1/4 of the bar width. Now matches the
        // typical chat-input proportions (Instagram / WhatsApp).
        _GlassPill(
          isDark: isDark,
          onTap: () => setState(
            () => _showAttachmentMenu = !_showAttachmentMenu,
          ),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Icon(
              HugeIcons.strokeRoundedAdd01,
              color: isDark ? CkColors.neutral0 : CkColors.black87,
              size: 22,
            ),
          ),
        ),
        // Greg AI toggle — also shrunk (was 56, now 36) so the
        // primary affordance (the text input) gets more horizontal
        // space. The gradient ring still reads at this size.
        if (widget.gregToggleEnabled) ...[
          const SizedBox(width: 6),
          _GregToggleAvatar(
            active: widget.gregActive,
            image: widget.gregImage,
            onTap: widget.onGregToggle,
          ),
        ],
        const SizedBox(width: 8),

        // ── Main text pill with mic/send inside ──
        // Slim by default (single line ~40 px tall) but maxLines:null
        // + maxHeight:140 lets it grow up to ~5 lines as the user
        // types — matches WhatsApp / Telegram. Smaller fontSize (15)
        // and tighter contentPadding so the empty pill is delgado.
        Expanded(
          child: _GlassPill(
            isDark: isDark,
            child: Padding(
              padding: const EdgeInsets.only(left: 14, right: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 140),
                      child: TextField(
                        controller: _textController,
                        focusNode: _focusNode,
                        maxLines: null,
                        textInputAction: TextInputAction.newline,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                          fontSize: 15,
                          height: 1.35,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Mensaje',
                          hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                            color: isDark ? CkColors.white54 : CkColors.black45,
                            fontSize: 15,
                          ),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ),
                  ),
                  if (!hasText) ...[
                    const SizedBox(width: 4),
                    _buildCameraButton(isDark),
                    const SizedBox(width: 4),
                  ],
                  // Mic / Send lives inside the pill on the right.
                  GestureDetector(
                    onTap: hasText ? _handleSendText : _handleMicTap,
                    onLongPress: hasText ? null : _startRecording,
                    onLongPressMoveUpdate: (details) {
                      if (_isRecording && !_isLocked) {
                        if (details.localOffsetFromOrigin.dy < -60) {
                          setState(() => _isLocked = true);
                        }
                        if (details.localOffsetFromOrigin.dx < -100) {
                          _stopRecording(cancel: true);
                        }
                      }
                    },
                    onLongPressEnd: (details) {
                      if (_isRecording && !_isLocked) {
                        _stopRecording();
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Icon(
                        hasText
                            ? HugeIcons.strokeRoundedSent
                            : HugeIcons.strokeRoundedMic01,
                        color: isDark ? CkColors.neutral0 : CkColors.black87,
                        size: 32,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

      ],
    );
  }

  Widget _buildRecordingUI(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral100,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: CkColors.error500, width: 2),
      ),
      child: Row(
        children: [
          if (_isLocked)
            TextButton.icon(
              onPressed: () => _stopRecording(cancel: true),
              icon: const Icon(HugeIcons.strokeRoundedCancel01, color: CkColors.error500, size: 18),
              label: Text(
                'Cancelar',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: CkColors.error500,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          const SizedBox(width: 8),
          // Recording indicator
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: CkColors.error500,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            _durationText,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: isDark ? CkColors.neutral50 : CkColors.neutral900,
            ),
          ),
          const Spacer(),
          if (!_isLocked)
            Row(
              children: [
                Icon(
                  HugeIcons.strokeRoundedArrowLeft01,
                  size: 12,
                  color: isDark
                      ? CkColors.neutral500
                      : CkColors.neutral400,
                ),
                Text(
                  'Desliza para cancelar',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: isDark
                        ? CkColors.neutral500
                        : CkColors.neutral400,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          if (_isLocked)
            IconButton(
              onPressed: _stopRecording,
              icon: const Icon(HugeIcons.strokeRoundedSent, color: CkColors.info500),
            ),
        ],
      ),
    );
  }

  Widget _buildAttachmentMenu(bool isDark) {
    final actionPills = <Widget>[
      if (widget.onActionNegotiate != null)
        _buildAttachmentOption(
          icon: HugeIcons.strokeRoundedMessage01,
          label: 'Negociar',
          color: CkColors.primary500,
          onTap: () {
            setState(() => _showAttachmentMenu = false);
            widget.onActionNegotiate!();
          },
        ),
      if (widget.onActionQuote != null)
        _buildAttachmentOption(
          icon: HugeIcons.strokeRoundedInvoice01,
          label: 'Cotización',
          color: CkColors.secondary500,
          onTap: () {
            setState(() => _showAttachmentMenu = false);
            widget.onActionQuote!();
          },
        ),
      if (widget.onActionBook != null)
        _buildAttachmentOption(
          icon: HugeIcons.strokeRoundedCalendar01,
          label: 'Reservar',
          color: CkColors.info500,
          onTap: () {
            setState(() => _showAttachmentMenu = false);
            widget.onActionBook!();
          },
        ),
      if (widget.onActionCatalog != null)
        _buildAttachmentOption(
          icon: HugeIcons.strokeRoundedShoppingBag01,
          label: 'Catálogo',
          color: CkColors.success500,
          onTap: () {
            setState(() => _showAttachmentMenu = false);
            widget.onActionCatalog!();
          },
        ),
      if (widget.onActionRate != null)
        _buildAttachmentOption(
          icon: HugeIcons.strokeRoundedStar,
          label: 'Calificar',
          color: CkColors.warning500,
          onTap: () {
            setState(() => _showAttachmentMenu = false);
            widget.onActionRate!();
          },
        ),
      if (widget.onActionNotifications != null)
        _buildAttachmentOption(
          icon: HugeIcons.strokeRoundedNotification01,
          label: 'Seguir',
          color: CkColors.error500,
          onTap: () {
            setState(() => _showAttachmentMenu = false);
            widget.onActionNotifications!();
          },
        ),
    ];

    return ClipRect(
      // Translucent blur over whatever is behind so the chat keeps showing
      // through the attachment panel (no scrim, no darkening).
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.06)
                : CkColors.neutral0.withValues(alpha: 0.55),
            border: Border(
              bottom: BorderSide(
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.08)
                    : CkColors.neutral1000.withValues(alpha: 0.06),
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (actionPills.isNotEmpty) ...[
                _sectionLabel('Acciones', isDark),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: actionPills,
                ),
                const SizedBox(height: 14),
              ],
              _sectionLabel('Adjuntar', isDark),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  // Imagen / Cámara / Video already live in the camera pill
                  // next to the + button — only Documento is unique here.
                  _buildAttachmentOption(
                    icon: HugeIcons.strokeRoundedFile01,
                    label: 'Documento',
                    color: CkColors.warning500,
                    onTap: () => _pickFile('document'),
                  ),
                  if (widget.isBusinessMode)
                    _buildAttachmentOption(
                      icon: HugeIcons.strokeRoundedReceiptDollar,
                      label: 'Solicitar Pago',
                      color: CkColors.success500,
                      isMajestic: true,
                      onTap: () {
                        setState(() => _showAttachmentMenu = false);
                        widget.onRequestPayment?.call();
                      },
                    )
                  else if (widget.hasRequestedService)
                    _buildAttachmentOption(
                      icon: HugeIcons.strokeRoundedInvoice03,
                      label: 'Solicitar Factura',
                      color: CkColors.primary500,
                      isMajestic: true,
                      onTap: () {
                        setState(() => _showAttachmentMenu = false);
                        widget.onRequestInvoice?.call();
                      },
                    ),
                  if (widget.hasPendingInvoice)
                    _buildAttachmentOption(
                      icon: HugeIcons.strokeRoundedWallet01,
                      label: 'Pagar / Ver factura',
                      color: CkColors.warning500,
                      onTap: () {
                        setState(() => _showAttachmentMenu = false);
                        widget.onPayOrViewInvoice?.call();
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionLabel(String text, bool isDark) {
    return Text(
      text.toUpperCase(),
      style: TextStyle(fontFamily: 'GoogleSansFlex', 
        fontSize: 10,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.1,
        color: isDark ? CkColors.white54 : CkColors.black54,
      ),
    );
  }

  Widget _buildAttachmentOption({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
    bool isMajestic = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: isMajestic ? null : color.withValues(alpha: 0.1),
          gradient: isMajestic
              ? LinearGradient(
                  colors: [
                    CkColors.success500,
                    CkColors.success600,
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isMajestic ? CkColors.white24 : color.withValues(alpha: 0.3),
          ),
          boxShadow: isMajestic
              ? [
                  BoxShadow(
                    color: CkColors.success500.withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  )
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: isMajestic ? CkColors.neutral0 : color, size: 20),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: isMajestic ? CkColors.neutral0 : color,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIconButton({
    required IconData icon,
    required VoidCallback onTap,
    required bool isDark,
    String? tooltip,
  }) {
    return IconButton(
      icon: Icon(
        icon,
        color: isDark ? CkColors.neutral500 : CkColors.neutral600,
        size: 24,
      ),
      onPressed: onTap,
      tooltip: tooltip,
    );
  }
}

/// Rounded "liquid glass" capsule used by the chat input. A `BackdropFilter`
/// blurs whatever is behind it, and a subtle white border + low-opacity
/// gradient give it the iOS/macOS glass look.
class _GlassPill extends StatelessWidget {
  const _GlassPill({
    required this.isDark,
    required this.child,
    this.onTap,
  });

  final bool isDark;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(28);
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            decoration: BoxDecoration(
              // Low-alpha surface + top-highlight gradient mimics the
              // specular reflection on frosted glass.
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: isDark
                    ? [
                        CkColors.neutral0.withValues(alpha: 0.14),
                        CkColors.neutral0.withValues(alpha: 0.06),
                      ]
                    : [
                        CkColors.neutral0.withValues(alpha: 0.85),
                        CkColors.neutral0.withValues(alpha: 0.55),
                      ],
              ),
              borderRadius: borderRadius,
              border: Border.all(
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.18)
                    : CkColors.neutral0.withValues(alpha: 0.7),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: CkColors.neutral1000.withValues(alpha: isDark ? 0.35 : 0.08),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Greg AI on/off toggle that lives next to the "+" pill in the chat
/// input bar. Visually mimics Instagram-style stories: when active the
/// avatar wears a colourful conic gradient ring, when inactive it fades
/// to gray. Tapping flips the state through [onTap].
class _GregToggleAvatar extends StatelessWidget {
  const _GregToggleAvatar({
    required this.active,
    required this.image,
    required this.onTap,
  });

  final bool active;
  final String? image;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        // Was 56×56. User asked for it considerably smaller so the
        // input gets more horizontal space. 36×36 matches the
        // "+" button visual weight and reads the gradient ring fine.
        width: 36,
        height: 36,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: active
              ? const SweepGradient(
                  colors: [
                    CkColors.warning500, // amber
                    CkColors.error500, // red
                    CkColors.secondary500, // pink
                    CkColors.secondary500, // purple
                    CkColors.warning500, // wrap back to amber
                  ],
                )
              : null,
          color: active ? null : CkColors.neutral400,
          boxShadow: active
              ? [
                  BoxShadow(
                    color: CkColors.secondary500.withValues(alpha: 0.35),
                    blurRadius: 12,
                    spreadRadius: 1,
                  ),
                ]
              : null,
        ),
        child: Container(
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: CkColors.neutral0,
          ),
          padding: const EdgeInsets.all(2),
          child: ClipOval(
            // Greyscale-ish look when inactive: lower opacity + saturate down.
            child: ColorFiltered(
              colorFilter: active
                  ? const ColorFilter.mode(
                      Colors.transparent,
                      BlendMode.dst,
                    )
                  : const ColorFilter.matrix(<double>[
                      // Standard luminance-preserving desaturation.
                      0.2126, 0.7152, 0.0722, 0, 0,
                      0.2126, 0.7152, 0.0722, 0, 0,
                      0.2126, 0.7152, 0.0722, 0, 0,
                      0,      0,      0,      1, 0,
                    ]),
              child: _buildImage(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildImage() {
    final src = image;
    if (src == null || src.isEmpty) {
      return Container(
        color: CkColors.neutral300,
        alignment: Alignment.center,
        child: const Icon(
          Icons.smart_toy_outlined,
          color: CkColors.black54,
          size: 24,
        ),
      );
    }
    // Greg's portrait has the face in the upper third with shoulders
    // fading at the bottom — `BoxFit.cover` + `Alignment.topCenter`
    // crops to mostly the face when squeezed into a 47px circle.
    // `scale: 1.6` zooms in a bit more so the head fills the avatar
    // instead of showing chest space.
    if (src.startsWith('http')) {
      return Image.network(
        src,
        fit: BoxFit.cover,
        alignment: const Alignment(0, -0.6),
      );
    }
    return Image.asset(
      src,
      fit: BoxFit.cover,
      alignment: const Alignment(0, -0.6),
    );
  }
}
