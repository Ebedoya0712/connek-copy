import 'dart:convert';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/features/chat/presentation/providers/chat_provider.dart';
import 'package:connek_frontend/features/settings/providers/profile_provider.dart';
import 'package:connek_frontend/features/booking/models/booking_model.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Provider: real-time stream of booking_update messages for a conversation
// ─────────────────────────────────────────────────────────────────────────────

final bookingUpdatesStreamProvider = StreamProvider.autoDispose
    .family<List<Map<String, dynamic>>, int>((ref, convId) {
      final supabase = Supabase.instance.client;
      return supabase
          .from('messages')
          .stream(primaryKey: ['id'])
          .eq('conversation_id', convId)
          .order('created_at')
          .map(
            (rows) => rows
                .where(
                  (r) =>
                      r['content_type'] == 'booking_update' ||
                      r['content_type'] == 'image',
                )
                .toList(),
          );
    });

// ─────────────────────────────────────────────────────────────────────────────
// Tag model
// ─────────────────────────────────────────────────────────────────────────────

enum UpdateTag { critical, alert, ok, info, performance }

extension UpdateTagExt on UpdateTag {
  String get label {
    switch (this) {
      case UpdateTag.critical:
        return 'Crítico';
      case UpdateTag.alert:
        return 'Alerta';
      case UpdateTag.ok:
        return 'OK';
      case UpdateTag.info:
        return 'Info';
      case UpdateTag.performance:
        return 'Desempeño';
    }
  }

  String get key {
    switch (this) {
      case UpdateTag.critical:
        return 'critical';
      case UpdateTag.alert:
        return 'alert';
      case UpdateTag.ok:
        return 'ok';
      case UpdateTag.info:
        return 'info';
      case UpdateTag.performance:
        return 'performance';
    }
  }

  Color get color {
    switch (this) {
      case UpdateTag.critical:
        return CkColors.error500;
      case UpdateTag.alert:
        return CkColors.warning500;
      case UpdateTag.ok:
        return CkColors.success500;
      case UpdateTag.info:
        return CkColors.info500;
      case UpdateTag.performance:
        return const Color(0xFF9C27B0);
    }
  }

  Color get bgColor {
    switch (this) {
      case UpdateTag.critical:
        return CkColors.error50;
      case UpdateTag.alert:
        return CkColors.warning50;
      case UpdateTag.ok:
        return CkColors.success100;
      case UpdateTag.info:
        return CkColors.primary50;
      case UpdateTag.performance:
        return CkColors.secondary100;
    }
  }

  IconData get icon {
    switch (this) {
      case UpdateTag.critical:
        return HugeIcons.strokeRoundedAlert01;
      case UpdateTag.alert:
        return HugeIcons.strokeRoundedNotification01;
      case UpdateTag.ok:
        return HugeIcons.strokeRoundedCheckmarkCircle01;
      case UpdateTag.info:
        return HugeIcons.strokeRoundedInformationCircle;
      case UpdateTag.performance:
        return HugeIcons.strokeRoundedStar;
    }
  }
}

UpdateTag _tagFromKey(String? key) {
  for (final t in UpdateTag.values) {
    if (t.key == key) return t;
  }
  return UpdateTag.info;
}

// ─────────────────────────────────────────────────────────────────────────────
// Main section widget
// ─────────────────────────────────────────────────────────────────────────────

class BookingJobUpdatesSection extends ConsumerStatefulWidget {
  final BookingModel booking;
  final bool isDark;
  final bool isClientView;

  const BookingJobUpdatesSection({
    super.key,
    required this.booking,
    required this.isDark,
    required this.isClientView,
  });

  @override
  ConsumerState<BookingJobUpdatesSection> createState() =>
      _BookingJobUpdatesSectionState();
}

class _BookingJobUpdatesSectionState
    extends ConsumerState<BookingJobUpdatesSection> {
  int? _convId;
  bool _loadingConv = true;

  @override
  void initState() {
    super.initState();
    _resolveConversation();
  }

  Future<void> _resolveConversation() async {
    try {
      final myProfile = ref.read(profileProvider).value;
      if (myProfile == null) {
        if (mounted) setState(() => _loadingConv = false);
        return;
      }

      final peerId = int.tryParse(
        widget.isClientView
            ? widget.booking.agent.id
            : widget.booking.client.id,
      );
      if (peerId == null) {
        if (mounted) setState(() => _loadingConv = false);
        return;
      }

      int myId;
      if (!widget.isClientView) {
        final biz = ref.read(businessProvider).value;
        myId = (biz?.businessProfile?['id'] as int?) ?? myProfile.id;
      } else {
        myId = myProfile.id;
      }

      final convId = await ref
          .read(chatProvider.notifier)
          .createConversation(
            clientId: widget.isClientView ? myId : peerId,
            businessId: widget.isClientView ? peerId : myId,
          );

      if (mounted) {
        setState(() {
          _convId = convId;
          _loadingConv = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingConv = false);
    }
  }

  void _showPostSheet() {
    if (_convId == null) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PostUpdateSheet(
        convId: _convId!,
        isDark: widget.isDark,
        bookingTitle: widget.booking.serviceName.isNotEmpty
            ? widget.booking.serviceName
            : widget.booking.title,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final textColor = isDark ? CkColors.neutral0 : CkColors.black87;
    final isReadOnly = widget.booking.status == BookingStatus.cancelled;

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ──────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: CkColors.info500.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    HugeIcons.strokeRoundedHeartAdd,
                    color: CkColors.info500,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Monitoreo del trabajo',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: textColor,
                        ),
                      ),
                      Text(
                        'Actualizaciones, alertas e imágenes',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 11,
                          color: CkColors.neutral500,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!isReadOnly && _convId != null)
                  GestureDetector(
                    onTap: _showPostSheet,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: CkColors.info500,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(HugeIcons.strokeRoundedAdd01, color: CkColors.neutral0, size: 14),
                          const SizedBox(width: 4),
                          Text(
                            'Actualizar',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: CkColors.neutral0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // ── Team quick-contact (client view only) ────────────────────
          if (widget.isClientView && widget.booking.team.isNotEmpty)
            _TeamQuickContact(booking: widget.booking, isDark: isDark),

          Divider(height: 1, color: isDark ? CkColors.white12 : CkColors.neutral200),

          // ── Timeline ─────────────────────────────────────────────────
          if (_loadingConv)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (_convId == null)
            Padding(
              padding: const EdgeInsets.all(28),
              child: Center(
                child: Text(
                  'No se pudo iniciar el canal',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500),
                ),
              ),
            )
          else
            _UpdatesTimeline(convId: _convId!, isDark: isDark),

          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Real-time timeline
// ─────────────────────────────────────────────────────────────────────────────

class _UpdatesTimeline extends ConsumerWidget {
  final int convId;
  final bool isDark;

  const _UpdatesTimeline({required this.convId, required this.isDark});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(bookingUpdatesStreamProvider(convId));

    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(28),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: Text('Error: $e', style: const TextStyle(color: CkColors.error500)),
      ),
      data: (messages) {
        if (messages.isEmpty) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Center(
              child: Column(
                children: [
                  Icon(
                    HugeIcons.strokeRoundedHeartAdd,
                    size: 40,
                    color: CkColors.neutral400,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Sin actualizaciones aún',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Usa "Actualizar" para reportar avances, alertas o imágenes',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.neutral400,
                      fontSize: 11,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 8),
          child: ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: messages.length,
            itemBuilder: (_, i) => _UpdateItem(
              message: messages[i],
              isDark: isDark,
              showLine: i < messages.length - 1,
            ),
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Single update item (timeline node)
// ─────────────────────────────────────────────────────────────────────────────

class _UpdateItem extends StatelessWidget {
  final Map<String, dynamic> message;
  final bool isDark;
  final bool showLine;

  const _UpdateItem({
    required this.message,
    required this.isDark,
    required this.showLine,
  });

  @override
  Widget build(BuildContext context) {
    final contentType = message['content_type'] as String? ?? 'text';
    final rawContent = message['content'] as String? ?? '';
    final createdAt = message['created_at'] != null
        ? DateTime.tryParse(message['created_at'].toString())?.toLocal()
        : null;

    final textColor = isDark ? CkColors.neutral0 : CkColors.black87;

    UpdateTag tag = UpdateTag.info;
    String text = rawContent;
    String? imageUrl;

    if (contentType == 'booking_update') {
      try {
        final decoded = jsonDecode(rawContent) as Map<String, dynamic>;
        tag = _tagFromKey(decoded['tag'] as String?);
        text = (decoded['text'] as String?) ?? '';
        imageUrl = decoded['image'] as String?;
      } catch (_) {}
    } else if (contentType == 'image') {
      imageUrl = rawContent;
      text = '';
    }

    final timeStr = createdAt != null
        ? DateFormat('dd MMM, hh:mm a').format(createdAt)
        : '';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Dot + line ───────────────────────────────────────────
            Column(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: tag.color.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(tag.icon, size: 16, color: tag.color),
                ),
                if (showLine)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: isDark ? CkColors.white12 : CkColors.neutral200,
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),

            // ── Content ──────────────────────────────────────────────
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: tag.bgColor,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            tag.label,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: tag.color,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          timeStr,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 10,
                            color: CkColors.neutral500,
                          ),
                        ),
                      ],
                    ),
                    if (text.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        text,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 13,
                          color: textColor,
                          height: 1.4,
                        ),
                      ),
                    ],
                    if (imageUrl != null) ...[
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: () => _showImageFullscreen(context, imageUrl!),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: CachedNetworkImage(
                            imageUrl: imageUrl,
                            width: double.infinity,
                            height: 180,
                            fit: BoxFit.cover,
                            placeholder: (_, _) => Container(
                              height: 180,
                              decoration: BoxDecoration(
                                color: isDark
                                    ? CkColors.white10
                                    : CkColors.neutral200,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Center(
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            ),
                            errorWidget: (_, _, _) => Container(
                              height: 60,
                              color: CkColors.neutral200,
                              child: const Icon(
                                HugeIcons.strokeRoundedImageNotFound01,
                                color: CkColors.neutral500,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showImageFullscreen(BuildContext context, String url) {
    showDialog(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: CkColors.neutral1000,
        insetPadding: EdgeInsets.zero,
        child: Stack(
          children: [
            InteractiveViewer(
              child: Center(child: CachedNetworkImage(imageUrl: url)),
            ),
            Positioned(
              top: 40,
              right: 16,
              child: GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: const BoxDecoration(
                    color: CkColors.black54,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(HugeIcons.strokeRoundedCancel01, color: CkColors.neutral0, size: 20),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Post update bottom sheet
// ─────────────────────────────────────────────────────────────────────────────

class _PostUpdateSheet extends ConsumerStatefulWidget {
  final int convId;
  final bool isDark;
  final String bookingTitle;

  const _PostUpdateSheet({
    required this.convId,
    required this.isDark,
    required this.bookingTitle,
  });

  @override
  ConsumerState<_PostUpdateSheet> createState() => _PostUpdateSheetState();
}

class _PostUpdateSheetState extends ConsumerState<_PostUpdateSheet> {
  final _textCtrl = TextEditingController();
  UpdateTag _tag = UpdateTag.info;
  bool _sending = false;
  List<int>? _imgBytes;
  String? _imgName;

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.single;
    if (file.bytes == null) return;
    setState(() {
      _imgBytes = file.bytes!.toList();
      _imgName = file.name;
    });
  }

  Future<void> _send() async {
    final text = _textCtrl.text.trim();
    if (text.isEmpty && _imgBytes == null) return;
    setState(() => _sending = true);

    try {
      String? imageUrl;
      if (_imgBytes != null && _imgName != null) {
        imageUrl = await ref
            .read(chatProvider.notifier)
            .uploadFile(_imgBytes!, _imgName!, widget.convId);
      }

      final payload = jsonEncode({
        'tag': _tag.key,
        'text': text,
        if (imageUrl != null) 'image': imageUrl,
      });

      await ref
          .read(chatProvider.notifier)
          .sendMessage(widget.convId, payload, contentType: 'booking_update');

      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error al enviar: $e')));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bg = widget.isDark ? CkBnk.bnk2 : CkColors.neutral0;
    final textColor = widget.isDark ? CkColors.neutral0 : CkColors.black87;
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(20, 14, 20, bottom + 24),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle
          Center(
            child: Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 18),
              decoration: BoxDecoration(
                color: CkColors.neutral400,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Title
          Row(
            children: [
              const Icon(
                HugeIcons.strokeRoundedHeartAdd,
                color: CkColors.info500,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Nueva actualización',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            widget.bookingTitle,
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500),
          ),
          const SizedBox(height: 20),

          // ── Tag picker ───────────────────────────────────────────────
          Text(
            'TIPO',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
              color: CkColors.neutral500,
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: UpdateTag.values.map((tag) {
                final sel = _tag == tag;
                return GestureDetector(
                  onTap: () => setState(() => _tag = tag),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: sel ? tag.color : tag.bgColor,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: tag.color.withValues(alpha: sel ? 1.0 : 0.3),
                        width: sel ? 2 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          tag.icon,
                          size: 14,
                          color: sel ? CkColors.neutral0 : tag.color,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          tag.label,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: sel ? CkColors.neutral0 : tag.color,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 16),

          // ── Text field ───────────────────────────────────────────────
          TextField(
            controller: _textCtrl,
            maxLines: 4,
            minLines: 2,
            style: TextStyle(fontFamily: 'GoogleSansFlex', color: textColor, fontSize: 14),
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: _hintForTag(_tag),
              hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500, fontSize: 13),
              filled: true,
              fillColor: widget.isDark ? CkColors.white10 : CkColors.neutral100,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.all(14),
            ),
          ),
          const SizedBox(height: 12),

          // ── Image preview ────────────────────────────────────────────
          if (_imgBytes != null)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(
                      Uint8List.fromList(_imgBytes!),
                      height: 100,
                      width: 100,
                      fit: BoxFit.cover,
                    ),
                  ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: GestureDetector(
                      onTap: () => setState(() {
                        _imgBytes = null;
                        _imgName = null;
                      }),
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          color: CkColors.black54,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          HugeIcons.strokeRoundedCancel01,
                          size: 13,
                          color: CkColors.neutral0,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // ── Actions row ──────────────────────────────────────────────
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: _pickImage,
                icon: Icon(
                  _imgBytes != null
                      ? HugeIcons.strokeRoundedImage01
                      : HugeIcons.strokeRoundedImageAdd01,
                  size: 16,
                  color: _imgBytes != null ? _tag.color : null,
                ),
                label: Text(
                  _imgBytes != null ? 'Imagen adjunta' : 'Agregar imagen',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _imgBytes != null ? _tag.color : null,
                  side: _imgBytes != null
                      ? BorderSide(color: _tag.color, width: 1.5)
                      : null,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
              ),
              const Spacer(),
              ElevatedButton.icon(
                onPressed: _sending ? null : _send,
                icon: _sending
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: CkColors.neutral0,
                        ),
                      )
                    : const Icon(HugeIcons.strokeRoundedSent, size: 16),
                label: Text(
                  _sending ? 'Enviando...' : 'Enviar',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _tag.color,
                  foregroundColor: CkColors.neutral0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 10,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _hintForTag(UpdateTag tag) {
    switch (tag) {
      case UpdateTag.critical:
        return '⚠️ Describe el problema crítico...';
      case UpdateTag.alert:
        return '🔔 Describe la situación a reportar...';
      case UpdateTag.ok:
        return '✅ Describe el avance completado...';
      case UpdateTag.info:
        return 'ℹ️ Comparte una actualización o nota...';
      case UpdateTag.performance:
        return '⭐ Comenta sobre el desempeño del equipo...';
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Team quick-contact row (client view)
// ─────────────────────────────────────────────────────────────────────────────

class _TeamQuickContact extends ConsumerWidget {
  final BookingModel booking;
  final bool isDark;

  const _TeamQuickContact({required this.booking, required this.isDark});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final team = booking.team;
    if (team.isEmpty) return const SizedBox.shrink();

    final textColor = isDark ? CkColors.neutral0 : CkColors.black87;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ESCRIBE AL EQUIPO',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
              color: CkColors.neutral500,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: team.map((member) {
              return GestureDetector(
                onTap: () => _openMemberChat(context, ref, member),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: isDark ? CkColors.white10 : CkColors.neutral100,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDark ? CkColors.white24 : CkColors.neutral300!,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 13,
                        backgroundImage: member.image.isNotEmpty
                            ? CachedNetworkImageProvider(member.image)
                            : null,
                        backgroundColor: const Color(
                          0xFF4285F4,
                        ).withValues(alpha: 0.15),
                        child: member.image.isEmpty
                            ? Text(
                                member.name.isNotEmpty
                                    ? member.name[0].toUpperCase()
                                    : '?',
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: CkColors.info500,
                                ),
                              )
                            : null,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        member.name.split(' ').first,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(width: 5),
                      const Icon(
                        HugeIcons.strokeRoundedMessage01,
                        size: 13,
                        color: CkColors.info500,
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Future<void> _openMemberChat(
    BuildContext context,
    WidgetRef ref,
    BookingParticipant member,
  ) async {
    final myProfile = ref.read(profileProvider).value;
    if (myProfile == null) return;
    final peerId = int.tryParse(member.id);
    if (peerId == null) return;

    final convId = await ref
        .read(chatProvider.notifier)
        .createConversation(clientId: myProfile.id, businessId: peerId);

    if (convId != null && context.mounted) {
      context.push('/chats/$convId');
    }
  }
}
