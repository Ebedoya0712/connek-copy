import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../features/auth/providers/accounts_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Standalone whiteboard surface.
///
/// Two flavours, picked by the optional [conversationId]:
///
///   * Solo (conversationId == null): a personal canvas. Strokes are
///     local-only; nothing leaves the device. Useful for quick
///     sketching during a call where you don't want the peer to see
///     the working state, or outside a call entirely.
///
///   * Shared (conversationId != null): every stroke is broadcast on
///     the `whiteboard:<conversationId>` Supabase Realtime channel,
///     so the peer sees what you draw in real time. Tap the share
///     icon in the AppBar to flip shared mode off without leaving
///     the page.
///
/// Tools:
///   * Pencil (solid line), Marker (translucent), Eraser (white)
///   * Shapes — line, rect, circle (drag from start to end)
///   * Color palette + stroke-width slider
///   * Undo / redo (per-user; can't undo someone else's stroke)
///   * Clear all
///   * Save as PNG (via the OS share sheet — Photos / Files / send)
///
/// The canvas is wrapped in a [RepaintBoundary] so we can rasterize
/// its current state to a PNG on demand.
class WhiteboardPage extends ConsumerStatefulWidget {
  const WhiteboardPage({
    super.key,
    this.conversationId,
    this.title,
  });

  /// When non-null, strokes are broadcast to the peer in real time.
  final int? conversationId;

  /// Optional sub-title shown in the AppBar (e.g. peer's name).
  final String? title;

  @override
  ConsumerState<WhiteboardPage> createState() => _WhiteboardPageState();
}

enum _Tool { pencil, marker, eraser, line, rect, circle, text }

class _WhiteboardStroke {
  _WhiteboardStroke({
    required this.tool,
    required this.color,
    required this.width,
    required this.ownerTag,
    List<Offset>? points,
    this.text,
  }) : points = points ?? <Offset>[];

  final _Tool tool;
  final Color color;
  final double width;
  final String ownerTag;
  final List<Offset> points;
  /// Only set when `tool == _Tool.text`. Stroke draws as a text
  /// label anchored at points.first — the rest of `points` is
  /// unused for text. We treat the text width (`width` field) as
  /// the font size in logical pixels so the existing slider
  /// controls the size.
  final String? text;

  bool get isShape =>
      tool == _Tool.line || tool == _Tool.rect || tool == _Tool.circle;

  static _WhiteboardStroke fromJson(Map<String, dynamic> json) {
    final toolName = json['tool']?.toString() ?? 'pencil';
    final tool = _Tool.values.firstWhere(
      (t) => t.name == toolName,
      orElse: () => _Tool.pencil,
    );
    final pts = <Offset>[];
    final raw = json['points'];
    if (raw is List) {
      for (final p in raw) {
        if (p is List && p.length >= 2) {
          pts.add(Offset(
            (p[0] as num).toDouble(),
            (p[1] as num).toDouble(),
          ));
        }
      }
    }
    return _WhiteboardStroke(
      tool: tool,
      color: Color((json['color'] as num?)?.toInt() ?? 0xFF111111),
      width: (json['width'] as num?)?.toDouble() ?? 3.0,
      ownerTag: json['owner']?.toString() ?? 'remote',
      points: pts,
      text: json['text']?.toString(),
    );
  }
}

class _WhiteboardPageState extends ConsumerState<WhiteboardPage> {
  final GlobalKey _boundaryKey = GlobalKey();

  /// Flat list of every committed stroke (oldest first). The painter
  /// walks this in order so newer strokes paint on top.
  final List<_WhiteboardStroke> _strokes = <_WhiteboardStroke>[];

  /// Strokes I've undone, kept around so redo can pop them back into
  /// `_strokes`. Only contains strokes the current user authored.
  final List<_WhiteboardStroke> _redoStack = <_WhiteboardStroke>[];

  /// In-progress stroke during a drag. Committed on pan-end.
  _WhiteboardStroke? _current;

  _Tool _tool = _Tool.pencil;
  Color _color = CkColors.neutral900;
  double _width = 4.0;

  /// True when shared mode is on AND we have a conversation id. Drives
  /// whether stroke chunks are broadcast in real time.
  bool _sharedMode = true;

  RealtimeChannel? _channel;
  late final String _instanceTag;
  // Hash-set of remote stroke ids we've already integrated, so when
  // the remote keeps streaming chunks for the same stroke we append
  // points to the same _WhiteboardStroke instead of stacking dupes.
  final Map<String, _WhiteboardStroke> _remoteInFlight = {};
  Timer? _broadcastThrottle;
  // Index of the next point in `_current` we haven't broadcast yet.
  int _lastBroadcastIdx = 0;
  String? _currentRemoteId;

  @override
  void initState() {
    super.initState();
    final clientId = ref.read(clientIdProvider);
    _instanceTag = clientId == null
        ? 'anon:${DateTime.now().microsecondsSinceEpoch}'
        : 'client:$clientId:${DateTime.now().microsecondsSinceEpoch}';
    if (widget.conversationId != null) {
      _setupChannel();
    } else {
      _sharedMode = false; // solo mode by default when no conv id
    }
  }

  @override
  void dispose() {
    _broadcastThrottle?.cancel();
    _channel?.unsubscribe();
    super.dispose();
  }

  /// Supabase Realtime wraps broadcasts in
  /// `{event, type, payload: {...}}` on most SDK versions but some
  /// surface the inner dict directly. Centralised unwrap.
  Map<String, dynamic> _unwrap(Map p) {
    final inner = p['payload'];
    if (inner is Map) return Map<String, dynamic>.from(inner);
    return Map<String, dynamic>.from(p);
  }

  void _setupChannel() {
    final convId = widget.conversationId;
    if (convId == null) return;
    _channel = Supabase.instance.client
        .channel('whiteboard:$convId')
        .onBroadcast(
          event: 'stroke_chunk',
          callback: (payload) {
            final data = _unwrap(payload);
            final owner = data['owner']?.toString();
            if (owner == null || owner == _instanceTag) return;
            final id = data['id']?.toString();
            if (id == null) return;
            final pts = data['points'];
            if (pts is! List) return;
            setState(() {
              var s = _remoteInFlight[id];
              if (s == null) {
                s = _WhiteboardStroke.fromJson(data);
                _remoteInFlight[id] = s;
                _strokes.add(s);
              } else {
                for (final p in pts) {
                  if (p is List && p.length >= 2) {
                    s.points.add(Offset(
                      (p[0] as num).toDouble(),
                      (p[1] as num).toDouble(),
                    ));
                  }
                }
              }
            });
          },
        )
        .onBroadcast(
          event: 'stroke_done',
          callback: (payload) {
            final data = _unwrap(payload);
            final owner = data['owner']?.toString();
            if (owner == null || owner == _instanceTag) return;
            final id = data['id']?.toString();
            if (id != null) _remoteInFlight.remove(id);
          },
        )
        .onBroadcast(
          event: 'clear',
          callback: (payload) {
            final data = _unwrap(payload);
            final owner = data['owner']?.toString();
            if (owner == null || owner == _instanceTag) return;
            setState(() {
              _strokes.clear();
              _redoStack.clear();
              _remoteInFlight.clear();
            });
          },
        )
        .onBroadcast(
          event: 'undo',
          callback: (payload) {
            final data = _unwrap(payload);
            final owner = data['owner']?.toString();
            if (owner == null || owner == _instanceTag) return;
            // Undo the most recent stroke owned by `owner`.
            setState(() {
              for (var i = _strokes.length - 1; i >= 0; i--) {
                if (_strokes[i].ownerTag == owner) {
                  _strokes.removeAt(i);
                  break;
                }
              }
            });
          },
        )
        .subscribe();
  }

  // ── Gesture handling ────────────────────────────────────────────────

  void _onPanStart(DragStartDetails d) {
    final localOffset = d.localPosition;
    final stroke = _WhiteboardStroke(
      tool: _tool,
      color: _tool == _Tool.eraser ? CkColors.neutral0 : _color,
      width: _tool == _Tool.eraser ? _width * 4 : _width,
      ownerTag: _instanceTag,
      points: [localOffset],
    );
    setState(() {
      _current = stroke;
      _strokes.add(stroke);
      // A new draw invalidates the redo stack — the user has chosen
      // a new path, the redoes from before are no longer reachable.
      _redoStack.clear();
      _lastBroadcastIdx = 0;
      _currentRemoteId =
          '$_instanceTag:${DateTime.now().microsecondsSinceEpoch}';
    });
  }

  void _onPanUpdate(DragUpdateDetails d) {
    final s = _current;
    if (s == null) return;
    final localOffset = d.localPosition;
    setState(() {
      if (s.isShape) {
        // Shapes only need start + end; replace second point as the
        // user drags so the preview tracks the cursor.
        if (s.points.length < 2) {
          s.points.add(localOffset);
        } else {
          s.points[1] = localOffset;
        }
      } else {
        s.points.add(localOffset);
      }
    });
    _scheduleBroadcastChunk();
  }

  void _onPanEnd(DragEndDetails d) {
    _broadcastThrottle?.cancel();
    final s = _current;
    if (s == null) return;
    // Final chunk so the remote sees the trailing tail of the line.
    _broadcastChunkNow(force: true);
    _broadcastDone();
    setState(() {
      _current = null;
      _lastBroadcastIdx = 0;
      _currentRemoteId = null;
    });
  }

  // ── Broadcast helpers ───────────────────────────────────────────────

  void _scheduleBroadcastChunk() {
    if (!_sharedMode || _channel == null) return;
    _broadcastThrottle ??= Timer(const Duration(milliseconds: 32), () {
      _broadcastThrottle = null;
      _broadcastChunkNow();
    });
  }

  void _broadcastChunkNow({bool force = false}) {
    final s = _current;
    final id = _currentRemoteId;
    if (s == null || id == null || _channel == null) return;
    if (!_sharedMode) return;
    final newPoints = s.points.sublist(_lastBroadcastIdx);
    if (newPoints.isEmpty && !force) return;
    _lastBroadcastIdx = s.points.length;
    try {
      _channel!.sendBroadcastMessage(
        event: 'stroke_chunk',
        payload: {
          'id': id,
          'tool': s.tool.name,
          'color': s.color.toARGB32(),
          'width': s.width,
          'owner': _instanceTag,
          'points': newPoints.map((p) => [p.dx, p.dy]).toList(),
        },
      );
    } catch (_) {/* never block UI on a flaky channel */}
  }

  void _broadcastDone() {
    if (!_sharedMode || _channel == null) return;
    final id = _currentRemoteId;
    if (id == null) return;
    try {
      _channel!.sendBroadcastMessage(
        event: 'stroke_done',
        payload: {'id': id, 'owner': _instanceTag},
      );
    } catch (_) {}
  }

  // ── Toolbar actions ─────────────────────────────────────────────────

  void _undo() {
    setState(() {
      // Remove the most recent stroke that I authored — never undo
      // someone else's strokes.
      for (var i = _strokes.length - 1; i >= 0; i--) {
        if (_strokes[i].ownerTag == _instanceTag) {
          _redoStack.add(_strokes.removeAt(i));
          break;
        }
      }
    });
    if (_sharedMode && _channel != null) {
      try {
        _channel!.sendBroadcastMessage(
          event: 'undo',
          payload: {'owner': _instanceTag},
        );
      } catch (_) {}
    }
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    final s = _redoStack.removeLast();
    setState(() {
      _strokes.add(s);
    });
    // Replay as a single bulk stroke_chunk so the peer's view picks
    // it back up.
    if (_sharedMode && _channel != null) {
      try {
        final id =
            '$_instanceTag:redo:${DateTime.now().microsecondsSinceEpoch}';
        _channel!.sendBroadcastMessage(
          event: 'stroke_chunk',
          payload: {
            'id': id,
            'tool': s.tool.name,
            'color': s.color.toARGB32(),
            'width': s.width,
            'owner': _instanceTag,
            'points': s.points.map((p) => [p.dx, p.dy]).toList(),
          },
        );
        _channel!.sendBroadcastMessage(
          event: 'stroke_done',
          payload: {'id': id, 'owner': _instanceTag},
        );
      } catch (_) {}
    }
  }

  void _clearAll() {
    setState(() {
      _strokes.clear();
      _redoStack.clear();
      _remoteInFlight.clear();
    });
    if (_sharedMode && _channel != null) {
      try {
        _channel!.sendBroadcastMessage(
          event: 'clear',
          payload: {'owner': _instanceTag},
        );
      } catch (_) {}
    }
  }

  Future<void> _saveToFile() async {
    try {
      final boundary = _boundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;
      // Higher pixel ratio → sharper screenshot. 3.0 is a good
      // balance for phone screens; pushing to 4.0 starts to OOM on
      // older Android.
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      final bytes = byteData?.buffer.asUint8List();
      if (bytes == null) return;
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/pizarron_${DateTime.now().millisecondsSinceEpoch}.png';
      final file = await File(path).writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      // Open the OS share sheet — the user picks Photos app or any
      // other destination. share_plus handles the platform plumbing.
      await Share.shareXFiles(
        [XFile(file.path)],
        subject: 'Pizarrón Connek',
        text: '✏️ Pizarrón',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo guardar: $e')),
      );
    }
  }

  // ── Build ───────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CkColors.neutral50,
      appBar: AppBar(
        backgroundColor: CkColors.neutral50,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Pizarrón',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: CkColors.neutral1000,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (widget.title != null && widget.title!.isNotEmpty)
              Text(
                widget.title!,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: CkColors.black54,
                  fontSize: 11,
                ),
              ),
          ],
        ),
        actions: [
          if (widget.conversationId != null)
            IconButton(
              tooltip:
                  _sharedMode ? 'Compartiendo en vivo' : 'Modo privado',
              icon: Icon(
                _sharedMode
                    ? HugeIcons.strokeRoundedShare08
                    : HugeIcons.strokeRoundedSecuredNetwork,
                color: _sharedMode
                    ? CkColors.success500
                    : CkColors.black54,
              ),
              onPressed: () => setState(() => _sharedMode = !_sharedMode),
            ),
          IconButton(
            tooltip: 'Guardar PNG',
            icon: const Icon(
              HugeIcons.strokeRoundedDownload02,
              color: CkColors.neutral1000,
            ),
            onPressed: _saveToFile,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: RepaintBoundary(
              key: _boundaryKey,
              child: _buildCanvas(),
            ),
          ),
          _buildToolbar(),
          SizedBox(height: MediaQuery.of(context).padding.bottom),
        ],
      ),
    );
  }

  Widget _buildCanvas() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // Tap with the text tool selected → prompt for text and
      // stamp it at the tap location. Pan works for every other
      // tool (pencil / marker / eraser / shapes).
      onTapDown: _tool == _Tool.text ? _onTextTap : null,
      onPanStart: _tool == _Tool.text ? null : _onPanStart,
      onPanUpdate: _tool == _Tool.text ? null : _onPanUpdate,
      onPanEnd: _tool == _Tool.text ? null : _onPanEnd,
      child: Container(
        color: CkColors.neutral50,
        child: CustomPaint(
          painter: _WhiteboardPainter(_strokes),
          size: Size.infinite,
          child: const SizedBox.expand(),
        ),
      ),
    );
  }

  /// Tap with the text tool selected → open a small dialog asking
  /// what to write, then commit a text-stroke at the tap point.
  /// Broadcasts as a single `stroke_chunk` + `stroke_done` so the
  /// remote peer sees the text appear instantly.
  Future<void> _onTextTap(TapDownDetails d) async {
    final pos = d.localPosition;
    final controller = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Escribir en el pizarrón',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontWeight: FontWeight.w700,
          ),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 4,
          minLines: 1,
          maxLength: 240,
          decoration: const InputDecoration(
            hintText: 'Escribe aquí…',
          ),
          onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('Insertar'),
          ),
        ],
      ),
    );
    if (text == null || text.isEmpty || !mounted) return;
    // Use the slider value as the font size — slider goes 1..24.
    // We bump to a sensible minimum (16) and cap at the slider max
    // so text isn't unreadable when the user kept the pencil at 2.
    final fontSize = _width.clamp(14.0, 48.0);
    final stroke = _WhiteboardStroke(
      tool: _Tool.text,
      color: _color,
      width: fontSize,
      ownerTag: _instanceTag,
      points: [pos],
      text: text,
    );
    setState(() {
      _strokes.add(stroke);
      _redoStack.clear();
    });
    if (_sharedMode && _channel != null) {
      try {
        final id =
            '$_instanceTag:text:${DateTime.now().microsecondsSinceEpoch}';
        _channel!.sendBroadcastMessage(
          event: 'stroke_chunk',
          payload: {
            'id': id,
            'tool': stroke.tool.name,
            'color': stroke.color.toARGB32(),
            'width': stroke.width,
            'owner': _instanceTag,
            'points': [
              [pos.dx, pos.dy]
            ],
            'text': text,
          },
        );
        _channel!.sendBroadcastMessage(
          event: 'stroke_done',
          payload: {'id': id, 'owner': _instanceTag},
        );
      } catch (_) {}
    }
  }

  Widget _buildToolbar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: const BoxDecoration(
        color: CkColors.neutral0,
        border: Border(
          top: BorderSide(color: CkColors.neutral200),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Row 1: tools
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _toolBtn(_Tool.pencil, HugeIcons.strokeRoundedEdit02, 'Lápiz'),
              _toolBtn(_Tool.marker, HugeIcons.strokeRoundedHighlighter,
                  'Marcador'),
              _toolBtn(_Tool.eraser, HugeIcons.strokeRoundedEraser, 'Borrar'),
              _toolBtn(_Tool.line, Icons.show_chart, 'Línea'),
              _toolBtn(
                  _Tool.rect, HugeIcons.strokeRoundedSquare01, 'Rectángulo'),
              _toolBtn(
                  _Tool.circle, HugeIcons.strokeRoundedCircle, 'Círculo'),
              _toolBtn(
                  _Tool.text, HugeIcons.strokeRoundedTextFont, 'Texto'),
              _actionBtn(Icons.undo, 'Deshacer', _undo),
              _actionBtn(
                  Icons.redo, 'Rehacer', _redoStack.isEmpty ? null : _redo),
              _actionBtn(
                  HugeIcons.strokeRoundedDelete02, 'Limpiar', _clearAll),
            ],
          ),
          const SizedBox(height: 6),
          // Row 2: color palette + width slider
          Row(
            children: [
              for (final c in const [
                CkColors.neutral900,
                CkColors.error500,
                CkColors.warning500,
                CkColors.success500,
                CkColors.info600,
                CkColors.secondary500,
                CkColors.info500,
                CkColors.secondary500,
                CkColors.neutral0,
              ])
                _colorChip(c),
              const SizedBox(width: 8),
              Expanded(
                child: Slider(
                  value: _width,
                  min: 1.0,
                  max: 24.0,
                  divisions: 23,
                  activeColor: _color,
                  onChanged: (v) => setState(() => _width = v),
                ),
              ),
              SizedBox(
                width: 28,
                child: Text(
                  _width.round().toString(),
                  textAlign: TextAlign.right,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: CkColors.black87,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _toolBtn(_Tool tool, IconData icon, String tooltip) {
    final selected = _tool == tool;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => setState(() => _tool = tool),
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: selected
                ? CkColors.info600.withValues(alpha: 0.10)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            size: 20,
            color: selected ? CkColors.info600 : CkColors.black87,
          ),
        ),
      ),
    );
  }

  Widget _actionBtn(IconData icon, String tooltip, VoidCallback? onTap) {
    final disabled = onTap == null;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            size: 20,
            color: disabled ? CkColors.black26 : CkColors.black87,
          ),
        ),
      ),
    );
  }

  Widget _colorChip(Color c) {
    final selected = _color.toARGB32() == c.toARGB32();
    return GestureDetector(
      onTap: () => setState(() => _color = c),
      child: Container(
        width: 26,
        height: 26,
        margin: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(
          color: c,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected
                ? CkColors.info600
                : (c == CkColors.neutral0
                    ? CkColors.black26
                    : CkColors.black12),
            width: selected ? 2.5 : 1,
          ),
        ),
      ),
    );
  }
}

class _WhiteboardPainter extends CustomPainter {
  _WhiteboardPainter(this.strokes);
  final List<_WhiteboardStroke> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    // Faint grid behind everything so the canvas reads as paper.
    final gridPaint = Paint()
      ..color = CkColors.neutral400.withValues(alpha: 0.10)
      ..strokeWidth = 0.7;
    const step = 28.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    for (final s in strokes) {
      final pts = s.points;
      if (pts.isEmpty) continue;
      final paint = Paint()
        ..color = s.tool == _Tool.marker
            ? s.color.withValues(alpha: 0.35)
            : s.color
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke
        ..strokeWidth = s.width;

      switch (s.tool) {
        case _Tool.line:
          if (pts.length >= 2) {
            canvas.drawLine(pts.first, pts[1], paint);
          }
          break;
        case _Tool.rect:
          if (pts.length >= 2) {
            final r = Rect.fromPoints(pts.first, pts[1]);
            canvas.drawRect(r, paint);
          }
          break;
        case _Tool.circle:
          if (pts.length >= 2) {
            final r = Rect.fromPoints(pts.first, pts[1]);
            canvas.drawOval(r, paint);
          }
          break;
        case _Tool.pencil:
        case _Tool.marker:
        case _Tool.eraser:
          final path = Path()..moveTo(pts.first.dx, pts.first.dy);
          for (var i = 1; i < pts.length; i++) {
            path.lineTo(pts[i].dx, pts[i].dy);
          }
          canvas.drawPath(path, paint);
          break;
        case _Tool.text:
          final txt = s.text;
          if (txt == null || txt.isEmpty) break;
          final tp = TextPainter(
            text: TextSpan(
              text: txt,
              style: TextStyle(
                color: s.color,
                fontSize: s.width,
                fontWeight: FontWeight.w600,
                height: 1.2,
              ),
            ),
            textDirection: TextDirection.ltr,
            maxLines: 6,
          )..layout(maxWidth: size.width - pts.first.dx - 16);
          tp.paint(canvas, pts.first);
          break;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _WhiteboardPainter old) {
    // The page passes the SAME `_strokes` list instance every
    // build (we mutate it in place during a drag — adding points
    // to the in-progress stroke). Comparing identity here would
    // return false on every frame and the strokes would not draw
    // until a NEW stroke was committed. Always-repaint is fine
    // for this surface; the painter is bound by points-per-frame
    // (small) and the parent rebuild already gates how often we
    // get called.
    return true;
  }
}
