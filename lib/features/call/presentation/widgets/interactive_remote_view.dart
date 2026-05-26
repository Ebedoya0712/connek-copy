import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// A remote peer video view with WhatsApp-style interactive overlay:
///   - pinch-to-zoom + pan on the received stream (purely local)
///   - draw on top with your finger (broadcast in chunks so the other
///     side sees your hand moving in real time)
///   - persistence toggle and trash button only affect YOUR strokes —
///     each user controls their own pencil
///
/// The toolbar is always rendered while this widget is mounted. The
/// parent (`_PeerVideoTile`) only mounts InteractiveRemoteView when the
/// peer's stream has active video tracks, so audio-only / camera-off
/// peers don't get a toolbar pinned to a black square.
class InteractiveRemoteView extends StatefulWidget {
  const InteractiveRemoteView({
    super.key,
    required this.renderer,
    this.label,
    this.conversationId,
    this.myClientId,
    this.isSharingScreen = false,
  });

  final RTCVideoRenderer renderer;
  final String? label;

  /// When non-null, strokes are broadcast on the
  /// `annotations:<conversationId>` Supabase Realtime channel so the other
  /// peer in the same call sees them on their remote view too.
  final int? conversationId;

  /// Used to tag outgoing broadcasts so the sender's own strokes aren't
  /// echoed back.
  final int? myClientId;

  /// True while the peer rendered here is broadcasting their screen.
  /// Used by the state to auto-flip into draw-mode when a screen
  /// share starts, so the user gets the toolbar without an extra
  /// tap. Default false (camera mode).
  final bool isSharingScreen;

  @override
  State<InteractiveRemoteView> createState() => _InteractiveRemoteViewState();
}

class _InteractiveRemoteViewState extends State<InteractiveRemoteView> {
  final TransformationController _transformCtrl = TransformationController();
  final List<_Stroke> _strokes = <_Stroke>[];

  // ── Local in-progress stroke ─────────────────────────────────────────────
  _Stroke? _currentStroke;
  String? _currentStrokeId;
  // Index of the next point yet to be broadcast (chunk pointer).
  int _lastBroadcastIdx = 0;
  Timer? _broadcastThrottle;

  // ── Remote in-flight strokes (id → stroke) so we can append chunks. ─────
  final Map<String, _Stroke> _remoteInFlight = {};

  bool _drawMode = false;
  // Whiteboard mode: full-screen white canvas covering the video so
  // both peers can sketch on a shared surface (think FaceTime
  // SharePlay scribble board). Toggled via the toolbar — broadcast
  // is symmetric, the other side flips the same flag and ends up on
  // the same canvas. When ON, draw mode is auto-engaged + all
  // strokes become persistent (no auto-erase) until the user
  // explicitly clears or exits whiteboard.
  bool _whiteboardMode = false;
  // Persistence per OWNER tag — each user controls their own pin.
  // When my tag is in the set, MY strokes don't auto-erase. When a
  // remote tag is in the set, that peer's strokes don't auto-erase.
  final Set<String> _persistOwners = <String>{};

  Color _color = CkColors.error500;
  double _strokeWidth = 3.5;

  // Per-stroke auto-erase timers. We key by the stroke object itself so
  // local + remote strokes share the same lifecycle.
  final Map<_Stroke, Timer> _eraseTimers = {};

  RealtimeChannel? _annotationChannel;
  Size _canvasSize = Size.zero;
  late final String _instanceTag;

  static const _palette = <Color>[
    CkColors.error500, // red
    CkColors.warning500, // amber
    CkColors.success500, // green
    CkColors.info500, // blue
    CkColors.secondary500, // purple
    CkColors.neutral0,
    CkColors.neutral1000,
  ];

  static const _eraseDelay = Duration(seconds: 5);
  // ~30ms ≈ 33 broadcasts/s — fast enough that the receiver sees a smooth
  // line, slow enough to keep payloads tiny (each chunk is just the points
  // captured since the previous broadcast).
  static const _broadcastInterval = Duration(milliseconds: 30);

  bool get _myPinOn => _persistOwners.contains(_instanceTag);

  @override
  void initState() {
    super.initState();
    _instanceTag = widget.myClientId != null
        ? 'client:${widget.myClientId}:${DateTime.now().microsecondsSinceEpoch}'
        : 'anon:${DateTime.now().microsecondsSinceEpoch}';
    _setupAnnotationChannel();
  }

  void _setupAnnotationChannel() {
    final convId = widget.conversationId;
    if (convId == null) {
      debugPrint(
          '✏️ [Annotations] convId is null — drawings will stay LOCAL '
          '(no broadcast channel set up)');
      return;
    }
    debugPrint(
        '✏️ [Annotations] subscribing channel annotations:$convId  tag=$_instanceTag');
    // Helper: Supabase Realtime wraps broadcasts in
    // `{ event, type, payload }` on most SDK versions but some surface
    // the inner dict directly. Every other channel callback in the
    // codebase already does this dance — we missed it here, which
    // is why remote rallyes intermittently weren't visible: when the
    // SDK delivered the wrapped shape, payload['from'] was null and
    // every event was dropped. Centralising the unwrap fixes both
    // shapes.
    Map<String, dynamic> unwrapPayload(Map payload) {
      final inner = payload['payload'];
      if (inner is Map) return Map<String, dynamic>.from(inner);
      return Map<String, dynamic>.from(payload);
    }

    _annotationChannel = Supabase.instance.client
        .channel('annotations:$convId')
        // Streaming chunks of an in-progress remote stroke. Each chunk
        // carries only the points captured since the previous chunk for
        // the same stroke id, so we just append them to the in-flight
        // stroke and the receiver sees the line drawing in real-time.
        .onBroadcast(
          event: 'stroke_chunk',
          callback: (payload) {
            final data = unwrapPayload(payload);
            final ownerTag = data['from']?.toString();
            if (ownerTag == null || ownerTag == _instanceTag) return;
            final id = data['id']?.toString();
            if (id == null) return;
            final colorInt = (data['c'] as num?)?.toInt() ?? 0xFFEF4444;
            final width = (data['w'] as num?)?.toDouble() ?? 3.5;
            final pts = data['p'];
            if (pts is! List) return;
            setState(() {
              var s = _remoteInFlight[id];
              if (s == null) {
                s = _Stroke(
                  ownerTag: ownerTag,
                  color: Color(colorInt),
                  width: width,
                );
                _remoteInFlight[id] = s;
                _strokes.add(s);
              }
              for (final p in pts) {
                if (p is List && p.length >= 2) {
                  s.points.add(Offset(
                    (p[0] as num).toDouble(),
                    (p[1] as num).toDouble(),
                  ));
                }
              }
            });
          },
        )
        // Sender finished the gesture — remove from in-flight bookkeeping
        // and schedule auto-erase (unless that owner has pin on).
        .onBroadcast(
          event: 'stroke_done',
          callback: (payload) {
            final data = unwrapPayload(payload);
            final ownerTag = data['from']?.toString();
            if (ownerTag == null || ownerTag == _instanceTag) return;
            final id = data['id']?.toString();
            if (id == null) return;
            final s = _remoteInFlight.remove(id);
            if (s != null && !_persistOwners.contains(ownerTag)) {
              _scheduleErase(s);
            }
          },
        )
        // Trash button on a remote tile — wipes only THAT peer's strokes
        // from our view (everyone keeps their own).
        .onBroadcast(
          event: 'clear_owner',
          callback: (payload) {
            final data = unwrapPayload(payload);
            final ownerTag = data['from']?.toString();
            if (ownerTag == null || ownerTag == _instanceTag) return;
            _wipeOwner(ownerTag);
          },
        )
        // Persistence toggle from a remote peer — applies only to that
        // peer's strokes on our side.
        .onBroadcast(
          event: 'persist',
          callback: (payload) {
            final data = unwrapPayload(payload);
            final ownerTag = data['from']?.toString();
            if (ownerTag == null || ownerTag == _instanceTag) return;
            final persist = data['persist'] == true;
            _applyPersistenceFor(ownerTag, persist);
          },
        )
        // ── Whiteboard mode toggle ─────────────────────────────────
        // Either side can flip the conversation into whiteboard mode
        // (full-screen white canvas where everybody draws). The
        // event is symmetric: both peers see the same toggle state
        // and start drawing on a common surface. Stroke events
        // continue using the regular `stroke_chunk` path so we don't
        // need a separate broadcast channel.
        .onBroadcast(
          event: 'whiteboard_mode',
          callback: (payload) {
            final data = unwrapPayload(payload);
            final ownerTag = data['from']?.toString();
            if (ownerTag == null || ownerTag == _instanceTag) return;
            final on = data['on'] == true;
            if (mounted) {
              setState(() => _whiteboardMode = on);
            }
          },
        )
        .subscribe();
  }

  @override
  void didUpdateWidget(covariant InteractiveRemoteView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // When the parent swaps to a fresh renderer (e.g. after screen-share
    // stop), reset zoom and annotation so the new <video> element renders
    // cleanly without stale overlay state.
    if (identical(oldWidget.renderer, widget.renderer) == false) {
      _transformCtrl.value = Matrix4.identity();
      _wipeAllLocalState();
    }
  }

  @override
  void dispose() {
    _broadcastThrottle?.cancel();
    for (final t in _eraseTimers.values) {
      t.cancel();
    }
    _eraseTimers.clear();
    _annotationChannel?.unsubscribe();
    _transformCtrl.dispose();
    super.dispose();
  }

  // ── Stroke lifecycle ─────────────────────────────────────────────────────

  void _scheduleErase(_Stroke stroke) {
    _eraseTimers[stroke]?.cancel();
    _eraseTimers[stroke] = Timer(_eraseDelay, () {
      if (!mounted) return;
      setState(() => _strokes.remove(stroke));
      _eraseTimers.remove(stroke);
    });
  }

  /// Removes every stroke owned by [ownerTag] and cancels any pending
  /// erase timer for it. Used by the local trash button (passing
  /// `_instanceTag`) and the `clear_owner` broadcast handler.
  void _wipeOwner(String ownerTag) {
    if (!mounted) return;
    final toRemove = _strokes.where((s) => s.ownerTag == ownerTag).toList();
    for (final s in toRemove) {
      _eraseTimers.remove(s)?.cancel();
    }
    _remoteInFlight.removeWhere((_, s) => s.ownerTag == ownerTag);
    setState(() {
      _strokes.removeWhere((s) => s.ownerTag == ownerTag);
      if (_currentStroke?.ownerTag == ownerTag) {
        _currentStroke = null;
        _currentStrokeId = null;
      }
    });
  }

  /// Full reset — used when the parent renderer changes (screen share
  /// stop, etc.). Different from `_wipeOwner` because it nukes EVERY
  /// stroke regardless of owner.
  void _wipeAllLocalState() {
    for (final t in _eraseTimers.values) {
      t.cancel();
    }
    _eraseTimers.clear();
    _remoteInFlight.clear();
    if (!mounted) return;
    setState(() {
      _strokes.clear();
      _currentStroke = null;
      _currentStrokeId = null;
      _lastBroadcastIdx = 0;
    });
  }

  void _onPanStart(DragStartDetails d) {
    final norm = _normalize(d.localPosition);
    _currentStrokeId =
        '$_instanceTag-${DateTime.now().microsecondsSinceEpoch}';
    _lastBroadcastIdx = 0;
    setState(() {
      _currentStroke = _Stroke(
        ownerTag: _instanceTag,
        color: _color,
        width: _strokeWidth,
      )..points.add(norm);
      _strokes.add(_currentStroke!);
    });
    // Send the first point immediately so the receiver sees a dot the
    // moment we touch — no need to wait for the throttle window.
    _flushBroadcastChunk();
  }

  void _onPanUpdate(DragUpdateDetails d) {
    if (_currentStroke == null) return;
    setState(() => _currentStroke!.points.add(_normalize(d.localPosition)));
    _scheduleBroadcastChunk();
  }

  void _onPanEnd(DragEndDetails _) {
    _broadcastThrottle?.cancel();
    final s = _currentStroke;
    final id = _currentStrokeId;
    // Push any remaining points + a "done" marker so the remote side can
    // finalise its in-flight bookkeeping and start the erase timer.
    if (s != null && id != null) {
      _flushBroadcastChunk();
      _annotationChannel?.sendBroadcastMessage(
        event: 'stroke_done',
        payload: {'from': _instanceTag, 'id': id},
      );
    }
    if (s != null && !_myPinOn) _scheduleErase(s);
    _currentStroke = null;
    _currentStrokeId = null;
    _lastBroadcastIdx = 0;
  }

  Offset _normalize(Offset local) {
    final w = _canvasSize.width <= 0 ? 1.0 : _canvasSize.width;
    final h = _canvasSize.height <= 0 ? 1.0 : _canvasSize.height;
    return Offset(local.dx / w, local.dy / h);
  }

  void _scheduleBroadcastChunk() {
    if (_broadcastThrottle?.isActive ?? false) return;
    _broadcastThrottle = Timer(_broadcastInterval, _flushBroadcastChunk);
  }

  void _flushBroadcastChunk() {
    final s = _currentStroke;
    final id = _currentStrokeId;
    final ch = _annotationChannel;
    if (s == null || id == null || ch == null) return;
    if (_lastBroadcastIdx >= s.points.length) return;
    final newPoints = s.points.sublist(_lastBroadcastIdx);
    ch.sendBroadcastMessage(
      event: 'stroke_chunk',
      payload: {
        'from': _instanceTag,
        'id': id,
        'c': s.color.toARGB32(),
        'w': s.width,
        'p': [for (final o in newPoints) [o.dx, o.dy]],
      },
    );
    _lastBroadcastIdx = s.points.length;
  }

  void _onTrashTapped() {
    final hasMine = _strokes.any((s) => s.ownerTag == _instanceTag) ||
        _currentStroke != null;
    if (!hasMine) return;
    // Only wipe MY strokes locally; broadcast so other peers also drop
    // them from their views. Their own strokes stay untouched.
    _wipeOwner(_instanceTag);
    _annotationChannel?.sendBroadcastMessage(
      event: 'clear_owner',
      payload: {'from': _instanceTag},
    );
  }

  void _toggleMyPersistence() {
    final next = !_myPinOn;
    _applyPersistenceFor(_instanceTag, next);
    _annotationChannel?.sendBroadcastMessage(
      event: 'persist',
      payload: {'from': _instanceTag, 'persist': next},
    );
  }

  /// Apply pin state for a specific owner. When [persist] is true we
  /// cancel that owner's auto-erase timers; when false we (re)arm them
  /// for any visible non-in-flight strokes belonging to that owner.
  void _applyPersistenceFor(String ownerTag, bool persist) {
    if (!mounted) return;
    setState(() {
      if (persist) {
        _persistOwners.add(ownerTag);
        // Cancel pending auto-erase for this owner.
        final ownersTimers = _eraseTimers.entries
            .where((e) => e.key.ownerTag == ownerTag)
            .toList();
        for (final entry in ownersTimers) {
          entry.value.cancel();
          _eraseTimers.remove(entry.key);
        }
      } else {
        _persistOwners.remove(ownerTag);
        // Restart the 5s countdown for every visible stroke from this
        // owner that isn't still being drawn.
        final inFlight = <_Stroke>{
          if (_currentStroke != null) _currentStroke!,
          ..._remoteInFlight.values,
        };
        for (final s in _strokes) {
          if (s.ownerTag != ownerTag) continue;
          if (inFlight.contains(s)) continue;
          _scheduleErase(s);
        }
      }
    });
  }

  // ── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (ctx, constraints) {
        _canvasSize = Size(constraints.maxWidth, constraints.maxHeight);
        return Stack(
          fit: StackFit.expand,
          children: [
            // Pinch-to-zoom + pan on the remote video. While drawing is
            // active we hand the gesture over to the painter underneath.
            InteractiveViewer(
              transformationController: _transformCtrl,
              minScale: 1.0,
              maxScale: 5.0,
              // == false defensively in case hot-reload kept a stale
              // State instance where the new bool fields haven't been
              // initialised yet. A real null here can never happen
              // after a clean restart but reload preserves heap.
              panEnabled: (_drawMode != true) && (_whiteboardMode != true),
              scaleEnabled: (_drawMode != true) && (_whiteboardMode != true),
              child: RTCVideoView(
                widget.renderer,
                key: ValueKey(identityHashCode(widget.renderer)),
                objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
              ),
            ),

            // Whiteboard surface — sits ABOVE the video and BELOW the
            // strokes layer when whiteboard mode is on. A subtle
            // gradient (paper-like) instead of pure white so the
            // strokes pop without burning the user's eyes at night;
            // a faint grid hints "this is a canvas".
            if (_whiteboardMode)
              const Positioned.fill(
                child: IgnorePointer(child: _WhiteboardBackground()),
              ),

            // Strokes overlay (catches drag input only when in draw
            // mode). In whiteboard mode the strokes ALWAYS show on top
            // of the white canvas, so the gesture detector keeps the
            // ignore-pointer logic but the painter still renders.
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !_drawMode,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: _onPanStart,
                  onPanUpdate: _onPanUpdate,
                  onPanEnd: _onPanEnd,
                  child: CustomPaint(
                    painter: _StrokesPainter(_strokes),
                    size: Size.infinite,
                  ),
                ),
              ),
            ),

            // Label.
            if (widget.label != null && widget.label!.isNotEmpty)
              Positioned(
                top: 10,
                left: 10,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: CkColors.black45,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    widget.label!,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.neutral0,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),

            // Toolbar (top-right) — always visible while there's video
            // on the tile (the parent only mounts this widget when the
            // peer's stream has active video tracks).
            Positioned(
              top: MediaQuery.of(context).padding.top + 72,
              right: 10,
              child: _buildToolbar(),
            ),

            // Color + stroke-width palette (only when actively drawing).
            if (_drawMode)
              Positioned(
                bottom: MediaQuery.of(context).padding.bottom + 160,
                left: 16,
                right: 16,
                child: _buildColorPalette(),
              ),
          ],
        );
      },
    );
  }

  Widget _buildToolbar() {
    final pinOn = _myPinOn;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      decoration: BoxDecoration(
        color: CkColors.neutral1000.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Pencil — toggle drawing on/off.
          _toolBtn(
            icon: HugeIcons.strokeRoundedEdit02,
            tooltip: _drawMode ? 'Dejar de dibujar' : 'Dibujar',
            onTap: () => setState(() => _drawMode = !_drawMode),
            active: _drawMode,
          ),
          // Whiteboard — full-screen shared canvas. The video is
          // hidden behind a white background and both peers draw
          // together. Toggle is symmetric so flipping it pulls the
          // other peer in too.
          _toolBtn(
            icon: HugeIcons.strokeRoundedDashboardSquare02,
            tooltip: _whiteboardMode
                ? 'Salir del pizarrón'
                : 'Pizarrón compartido',
            onTap: _toggleWhiteboard,
            active: _whiteboardMode,
          ),
          // Pin — toggle persistence for MY strokes only.
          _toolBtn(
            icon: pinOn
                ? HugeIcons.strokeRoundedPinLocation02
                : HugeIcons.strokeRoundedPinLocation01,
            tooltip: pinOn
                ? 'Quitar fijar de mis trazos'
                : 'Fijar mis trazos (no se borran)',
            onTap: _toggleMyPersistence,
            active: pinOn,
          ),
          // Trash — wipe MY strokes only (locally + on the other peer).
          _toolBtn(
            icon: HugeIcons.strokeRoundedDelete02,
            tooltip: 'Borrar mis dibujos',
            onTap: _onTrashTapped,
          ),
        ],
      ),
    );
  }

  /// Flip whiteboard mode locally + tell the peer to do the same.
  /// When entering, draw mode auto-engages + my pin auto-engages so
  /// strokes don't auto-erase mid-session. When leaving, we restore
  /// the previous state.
  void _toggleWhiteboard() {
    setState(() {
      _whiteboardMode = !_whiteboardMode;
      if (_whiteboardMode) {
        _drawMode = true;
        _persistOwners.add(_instanceTag);
      }
    });
    try {
      _annotationChannel?.sendBroadcastMessage(
        event: 'whiteboard_mode',
        payload: {
          'from': _instanceTag,
          'on': _whiteboardMode,
        },
      );
    } catch (_) {/* never fail UI on a flaky channel */}
  }

  Widget _toolBtn({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    bool active = false,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          margin: const EdgeInsets.all(2),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: active ? CkColors.info500 : Colors.transparent,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 18, color: CkColors.neutral0),
        ),
      ),
    );
  }

  Widget _buildColorPalette() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: CkColors.neutral1000.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (final c in _palette)
            GestureDetector(
              onTap: () => setState(() => _color = c),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: c,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: _color == c ? CkColors.neutral0 : CkColors.white24,
                    width: _color == c ? 2.5 : 1,
                  ),
                ),
              ),
            ),
          const SizedBox(width: 10),
          // Stroke width slider (compact).
          SizedBox(
            width: 100,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2,
                thumbShape: const RoundSliderThumbShape(
                  enabledThumbRadius: 7,
                ),
              ),
              child: Slider(
                min: 1.5,
                max: 12,
                value: _strokeWidth,
                activeColor: CkColors.neutral0,
                inactiveColor: CkColors.white24,
                onChanged: (v) => setState(() => _strokeWidth = v),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stroke {
  _Stroke({
    required this.ownerTag,
    required this.color,
    required this.width,
  });
  /// Unique tag of the user that drew this stroke. Used by the trash
  /// button (only wipes my own) and the per-owner pin toggle.
  final String ownerTag;
  final Color color;
  final double width;
  // Points are stored in NORMALIZED coordinates (0..1) so they translate
  // sensibly across screens of different resolutions when broadcast to the
  // remote peer. The painter denormalizes against the current canvas size.
  final List<Offset> points = <Offset>[];
}

class _StrokesPainter extends CustomPainter {
  _StrokesPainter(this.strokes);
  final List<_Stroke> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in strokes) {
      final pts = [
        for (final n in s.points)
          Offset(n.dx * size.width, n.dy * size.height),
      ];
      if (pts.length < 2) {
        if (pts.length == 1) {
          final dot = Paint()
            ..color = s.color
            ..style = PaintingStyle.fill;
          canvas.drawCircle(pts.first, s.width / 2, dot);
        }
        continue;
      }
      final paint = Paint()
        ..color = s.color
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke
        ..strokeWidth = s.width;
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (int i = 1; i < pts.length; i++) {
        path.lineTo(pts[i].dx, pts[i].dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _StrokesPainter old) =>
      old.strokes != strokes || old.strokes.length != strokes.length;
}

/// Whiteboard surface — paper-tinted gradient + faint grid. Sits
/// behind the strokes layer when whiteboard mode is on.
///
/// We avoid pure #FFFFFF because at full screen brightness in dark
/// settings it's painful; #FAFAFA → #F1F5F9 with a subtle vignette
/// reads as paper rather than backlight. The grid is drawn at 10%
/// alpha so it gives orientation without competing with the strokes.
class _WhiteboardBackground extends StatelessWidget {
  const _WhiteboardBackground();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            CkColors.neutral50,
            CkColors.neutral100,
          ],
        ),
      ),
      child: CustomPaint(
        painter: _WhiteboardGridPainter(),
        size: Size.infinite,
      ),
    );
  }
}

class _WhiteboardGridPainter extends CustomPainter {
  static const double _step = 28;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = CkColors.neutral400.withValues(alpha: 0.12)
      ..strokeWidth = 0.7;
    for (double x = 0; x < size.width; x += _step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += _step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WhiteboardGridPainter oldDelegate) => false;
}
