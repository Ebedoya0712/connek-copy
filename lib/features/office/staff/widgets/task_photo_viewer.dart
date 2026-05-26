import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/network/api_client.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Full-screen photo viewer with a threaded comment feed on the side/bottom.
/// Turns a task evidence photo into a mini "project item" where the employee
/// and the creator can discuss what was done.
class TaskPhotoViewer extends ConsumerStatefulWidget {
  final int taskId;
  final int photoId;
  final String photoUrl;
  final String authorType; // 'employee' | 'client' | 'business'
  final int authorId;
  final String? authorName;

  const TaskPhotoViewer({
    super.key,
    required this.taskId,
    required this.photoId,
    required this.photoUrl,
    required this.authorType,
    required this.authorId,
    this.authorName,
  });

  static Future<void> show(
    BuildContext context, {
    required int taskId,
    required int photoId,
    required String photoUrl,
    required String authorType,
    required int authorId,
    String? authorName,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => TaskPhotoViewer(
          taskId: taskId,
          photoId: photoId,
          photoUrl: photoUrl,
          authorType: authorType,
          authorId: authorId,
          authorName: authorName,
        ),
      ),
    );
  }

  @override
  ConsumerState<TaskPhotoViewer> createState() => _TaskPhotoViewerState();
}

class _TaskPhotoViewerState extends ConsumerState<TaskPhotoViewer> {
  final _controller = TextEditingController();
  final _scrollCtrl = ScrollController();
  List<Map<String, dynamic>> _comments = [];
  bool _loading = true;
  bool _sending = false;
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _loadComments();
    _subscribeRealtime();
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollCtrl.dispose();
    if (_channel != null) {
      Supabase.instance.client.removeChannel(_channel!);
    }
    super.dispose();
  }

  void _subscribeRealtime() {
    final db = Supabase.instance.client;
    _channel = db
        .channel('task_photo_comments_${widget.photoId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'task_photo_comments',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'photo_id',
            value: widget.photoId,
          ),
          callback: (payload) {
            final row = Map<String, dynamic>.from(payload.newRecord);
            if (!mounted) return;
            // Avoid duplicates if we already appended locally
            if (_comments.any((c) => c['id'] == row['id'])) return;
            setState(() => _comments.add(row));
            _scrollToBottom();
          },
        )
        .subscribe();
  }

  Future<void> _loadComments() async {
    try {
      final api = ref.read(apiClientProvider);
      final res = await api.get(
        '/tasks/${widget.taskId}/photos/${widget.photoId}/comments',
      );
      final ok = res is Map && res['success'] == true;
      if (ok && res['data'] is List) {
        _comments = List<Map<String, dynamic>>.from(
          (res['data'] as List).map((e) => Map<String, dynamic>.from(e)),
        );
      }
    } catch (_) {
      // Fallback: read straight from Supabase if the backend is cold
      try {
        final db = Supabase.instance.client;
        final res = await db
            .from('task_photo_comments')
            .select('*')
            .eq('photo_id', widget.photoId)
            .order('created_at');
        _comments = List<Map<String, dynamic>>.from(res);
      } catch (_) {}
    }
    if (mounted) {
      setState(() => _loading = false);
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);

    try {
      final api = ref.read(apiClientProvider);
      final res = await api.post(
        '/tasks/${widget.taskId}/photos/${widget.photoId}/comments',
        body: {
          'body': text,
          'author_type': widget.authorType,
          'author_id': widget.authorId,
          'author_name': widget.authorName,
        },
      );
      if (res is Map && res['success'] == true && res['data'] is Map) {
        final inserted = Map<String, dynamic>.from(res['data']);
        if (mounted) {
          setState(() {
            _controller.clear();
            if (!_comments.any((c) => c['id'] == inserted['id'])) {
              _comments.add(inserted);
            }
          });
          _scrollToBottom();
        }
      } else {
        throw Exception(res is Map ? res['error'] ?? 'Error desconocido' : 'Error');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo enviar: $e'), backgroundColor: CkColors.error700),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: CkColors.neutral1000,
      body: SafeArea(
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(HugeIcons.strokeRoundedArrowLeft01, color: CkColors.neutral0),
                    onPressed: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: Text(
                      'Evidencia',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.neutral0,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Photo
            Expanded(
              flex: 5,
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: Center(
                  child: Image.network(
                    widget.photoUrl,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Icon(
                      HugeIcons.strokeRoundedImageNotFound01,
                      color: CkColors.white54,
                      size: 48,
                    ),
                  ),
                ),
              ),
            ),

            // Comments section
            Expanded(
              flex: 4,
              child: Container(
                decoration: BoxDecoration(
                  color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Row(
                        children: [
                          Icon(HugeIcons.strokeRoundedMessage01,
                              size: 16, color: theme.colorScheme.primary),
                          const SizedBox(width: 6),
                          Text(
                            'Comentarios',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '${_comments.length}',
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: _loading
                          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                          : _comments.isEmpty
                              ? Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(20),
                                    child: Text(
                                      'Sin comentarios aún. Deja el primero.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: theme.colorScheme.onSurfaceVariant,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                )
                              : ListView.separated(
                                  controller: _scrollCtrl,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  itemCount: _comments.length,
                                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                                  itemBuilder: (_, i) => _CommentBubble(
                                    comment: _comments[i],
                                    isMine: _comments[i]['author_id'] == widget.authorId &&
                                        _comments[i]['author_type'] == widget.authorType,
                                  ),
                                ),
                    ),
                    // Composer
                    SafeArea(
                      top: false,
                      child: Padding(
                        padding: EdgeInsets.only(
                          left: 12,
                          right: 12,
                          top: 8,
                          bottom: 8 + MediaQuery.viewInsetsOf(context).bottom,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _controller,
                                enabled: !_sending,
                                textInputAction: TextInputAction.send,
                                onSubmitted: (_) => _send(),
                                decoration: InputDecoration(
                                  hintText: 'Escribe un comentario…',
                                  filled: true,
                                  fillColor: isDark
                                      ? CkBnk.bnk2
                                      : CkColors.neutral100,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(24),
                                    borderSide: BorderSide.none,
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 10),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.filled(
                              onPressed: _sending ? null : _send,
                              icon: _sending
                                  ? const SizedBox(
                                      width: 16, height: 16,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2, color: CkColors.neutral0))
                                  : const Icon(HugeIcons.strokeRoundedSent),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CommentBubble extends StatelessWidget {
  final Map<String, dynamic> comment;
  final bool isMine;

  const _CommentBubble({required this.comment, required this.isMine});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = (comment['author_name'] ?? 'Usuario').toString();
    final body = (comment['body'] ?? '').toString();
    final createdAt = comment['created_at']?.toString();
    final when = _formatWhen(createdAt);

    final bubbleColor = isMine
        ? theme.colorScheme.primary.withValues(alpha: 0.12)
        : theme.colorScheme.surfaceContainerHighest;
    final align = isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start;

    return Row(
      mainAxisAlignment:
          isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Flexible(
          child: Column(
            crossAxisAlignment: align,
            children: [
              Text(
                isMine ? 'Tú' : name,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: bubbleColor,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(body, style: theme.textTheme.bodyMedium),
              ),
              if (when != null) ...[
                const SizedBox(height: 2),
                Text(
                  when,
                  style: TextStyle(
                    fontSize: 10,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  String? _formatWhen(String? iso) {
    if (iso == null) return null;
    try {
      final dt = DateTime.parse(iso).toLocal();
      final now = DateTime.now();
      final diff = now.difference(dt);
      if (diff.inMinutes < 1) return 'ahora';
      if (diff.inHours < 1) return 'hace ${diff.inMinutes} min';
      if (diff.inDays < 1) return 'hace ${diff.inHours} h';
      return '${dt.day}/${dt.month} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return null;
    }
  }
}
