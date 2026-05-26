import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:connek_frontend/routes/app_router.dart';
import '../providers/active_call_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Persistent floating bar shown on top of every screen while a call is live
/// and the user is NOT on the call screen itself. Tapping it reopens the
/// call; the red button hangs up.
///
/// Mounted globally via `main.dart`'s MaterialApp builder so it shows up on
/// every route (shell or root), not just shell routes.
///
/// IMPORTANT: `Positioned` MUST be the direct child of the ancestor Stack —
/// wrapping it inside `ValueListenableBuilder` / `AnimatedBuilder` silently
/// breaks positioning. That's why the bar sometimes rendered invisibly.
/// The fix is to put Positioned at the top of the returned tree and move
/// the listenable-rebuild inside its child.
// Plain StatefulWidget (NOT ConsumerStatefulWidget). On hot reload Riverpod
// 2.x sometimes blanks out `_ConsumerState.build` and crashes with
// "tried to call a non-function: 'this.widget.build'". Wrapping the body in
// a `Consumer` instead gives us the same `ref` access without that bug.
class MiniCallBar extends StatefulWidget {
  const MiniCallBar({super.key});

  @override
  State<MiniCallBar> createState() => _MiniCallBarState();
}

class _MiniCallBarState extends State<MiniCallBar>
    with SingleTickerProviderStateMixin {
  // Sentinel: null means "use default top placement". Once the user drags it,
  // we switch to absolute (top, leftAlignedToRight) coordinates so the bar
  // remembers where they put it across rebuilds.
  Offset? _offset;
  bool _collapsed = false;
  // Tracks the active drag delta so we can detect a "fast swipe up" gesture
  // and treat it as a quick collapse, even without changing screen position.
  double _dragVelocityY = 0;

  static const _expandedHeight = 56.0;
  static const _collapsedSize = 84.0;
  static const _edgePadding = 10.0;

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, _) {
        final call = ref.watch(activeCallProvider);
        if (call == null) return const SizedBox.shrink();
        return _buildBar(context, ref, call);
      },
    );
  }

  Widget _buildBar(BuildContext context, WidgetRef ref, ActiveCall call) {

    final media = MediaQuery.of(context);
    final screen = media.size;
    final safeTop = media.padding.top + 8;

    // Width of the floating piece — full bar vs collapsed circle.
    final width = _collapsed ? _collapsedSize : screen.width - 2 * _edgePadding;
    final height = _collapsed ? _collapsedSize : _expandedHeight;

    // Free-form placement — no clamping. The user asked to move the bubble
    // anywhere on screen, so we honor exactly the offset they dragged it to.
    final defaultLeft = _edgePadding;
    final defaultTop = safeTop;
    final left = _offset?.dx ?? defaultLeft;
    final top = _offset?.dy ?? defaultTop;

    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: AnimatedBuilder(
        animation: callScreenVisible,
        builder: (context, _) {
          if (callScreenVisible.value) return const SizedBox.shrink();
          // Defensive double-check: if for any reason
          // callScreenVisible got stuck on `false` (deactivate fired
          // but a route swap brought CallPage back without re-running
          // initState), look at the current location too. The user
          // reported the mini bar appearing on top of CallPage during
          // a screen-share — this hides it whenever the active route
          // is `/call/...` regardless of the flag.
          try {
            final ctx = rootNavigatorKey.currentContext;
            if (ctx != null && ctx.mounted) {
              final loc = GoRouterState.of(ctx).uri.toString();
              if (loc.startsWith('/call/') ||
                  loc.startsWith('/luci/test/')) {
                return const SizedBox.shrink();
              }
            }
          } catch (_) {
            // GoRouterState lookup can throw during very early
            // app boot; it's purely defensive so swallowing is fine.
          }
          return GestureDetector(
            // Drag to move freely.
            onPanUpdate: (d) {
              setState(() {
                _offset = Offset(left + d.delta.dx, top + d.delta.dy);
                _dragVelocityY = d.delta.dy;
              });
            },
            onPanEnd: (d) {
              // Fast upward swipe → collapse to a small circle. We no longer
              // snap to an edge — the user wants the bubble to stay exactly
              // where they release it.
              final flickedUp = d.velocity.pixelsPerSecond.dy < -700 ||
                  _dragVelocityY < -8;
              setState(() {
                _dragVelocityY = 0;
                if (flickedUp && !_collapsed) {
                  _collapsed = true;
                }
              });
            },
            // Horizontal flick on the bar (when expanded) → collapse too,
            // matching the "desliza a un lado para minimizar" UX.
            onHorizontalDragEnd: (d) {
              if (_collapsed) return;
              final fast = d.velocity.pixelsPerSecond.dx.abs() > 900;
              if (fast) setState(() => _collapsed = true);
            },
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              transitionBuilder: (child, anim) =>
                  ScaleTransition(scale: anim, child: child),
              child: _collapsed
                  ? _CollapsedBubble(
                      key: const ValueKey('collapsed'),
                      call: call,
                      onTap: () => setState(() => _collapsed = false),
                    )
                  : _MiniCallBarContent(
                      key: const ValueKey('expanded'),
                      call: call,
                      onCollapse: () => setState(() => _collapsed = true),
                    ),
            ),
          );
        },
      ),
    );
  }
}

class _MiniCallBarContent extends ConsumerWidget {
  const _MiniCallBarContent({
    super.key,
    required this.call,
    required this.onCollapse,
  });

  final ActiveCall call;
  final VoidCallback onCollapse;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final duration =
        ref.watch(callDurationProvider).valueOrNull ?? '00:00';
    final isConnecting = call.isConnecting;
    final name = call.remoteName.isEmpty ? 'Llamada' : call.remoteName;
    final image = call.remoteImage;
    final hasImg = image != null && image.isNotEmpty && image.startsWith('http');

    return GestureDetector(
      // Tap to reopen the full call screen — but only when the user taps; the
      // outer GestureDetector handles drag/swipe.
      onTap: () => ref.read(routerProvider).push('/call/${call.callId}'),
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [CkColors.info500, CkColors.primary500],
          ),
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: CkColors.info500.withValues(alpha: 0.35),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            // Avatar/inicial estático.
            //
            // NOTA: probé con un mini-RTCVideoView aquí compartiendo el
            // mismo renderer que el _PeerVideoTile de la CallPage —
            // pero eso causaba fugas de surface texture en Android
            // (el renderer no tolera dos widgets activos al mismo
            // tiempo) + un Timer.periodic(1s) corriendo desde el
            // primer build de la app. Total: bloqueo de la UI a los
            // pocos minutos. Por ahora mantenemos avatar estático;
            // PiP nativo de Android sí muestra el video correcto en
            // su propia ventana cuando el usuario sale de la app.
            CircleAvatar(
              radius: 18,
              backgroundColor: CkColors.white24,
              backgroundImage:
                  hasImg ? CachedNetworkImageProvider(image) : null,
              child: !hasImg
                  ? Text(
                      name.isNotEmpty ? name[0].toUpperCase() : '?',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.neutral0,
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    name,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.neutral0,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    isConnecting ? 'Conectando…' : duration,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.neutral0.withValues(alpha: 0.85),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            _CircleIconButton(
              icon: Icons.remove,
              tooltip: 'Minimizar',
              onTap: onCollapse,
            ),
            const SizedBox(width: 6),
            _CircleIconButton(
              icon: Icons.open_in_full,
              tooltip: 'Volver a la llamada',
              onTap: () =>
                  ref.read(routerProvider).push('/call/${call.callId}'),
            ),
            const SizedBox(width: 6),
            _CircleIconButton(
              icon: Icons.call_end,
              color: CkColors.error500,
              tooltip: 'Colgar',
              onTap: () =>
                  ref.read(activeCallProvider.notifier).endByUser(),
            ),
          ],
        ),
      ),
    );
  }
}

class _CollapsedBubble extends ConsumerWidget {
  const _CollapsedBubble({
    super.key,
    required this.call,
    required this.onTap,
  });

  final ActiveCall call;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = call.remoteName.isEmpty ? '?' : call.remoteName;
    final image = call.remoteImage;
    final hasImg =
        image != null && image.isNotEmpty && image.startsWith('http');
    final duration =
        ref.watch(callDurationProvider).valueOrNull ?? '00:00';
    final isConnecting = call.isConnecting;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            colors: [CkColors.info500, CkColors.primary500],
          ),
          boxShadow: [
            BoxShadow(
              color: CkColors.info500.withValues(alpha: 0.45),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        padding: const EdgeInsets.all(3),
        child: Container(
          decoration: const BoxDecoration(shape: BoxShape.circle),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Avatar background fills the bubble.
              if (hasImg)
                Image(
                  image: CachedNetworkImageProvider(image),
                  fit: BoxFit.cover,
                )
              else
                Container(color: CkColors.white24),
              // Subtle dark scrim so the timer stays readable on bright avatars.
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      CkColors.neutral1000.withValues(alpha: 0.0),
                      CkColors.neutral1000.withValues(alpha: 0.55),
                    ],
                    stops: const [0.45, 1.0],
                  ),
                ),
              ),
              if (!hasImg)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 18),
                    child: Text(
                      name[0].toUpperCase(),
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.neutral0,
                        fontWeight: FontWeight.w700,
                        fontSize: 26,
                      ),
                    ),
                  ),
                ),
              // Live timer pinned to the bottom of the bubble.
              Positioned(
                left: 0,
                right: 0,
                bottom: 8,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: CkColors.black45,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      isConnecting ? '…' : duration,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.neutral0,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.3,
                      ),
                    ),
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

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    // No Tooltip / InkWell / Material here — the MiniCallBar lives outside
    // the app's Overlay/Navigator (it's mounted in MaterialApp.builder), so
    // widgets that require an Overlay ancestor (Tooltip, InkWell ripples)
    // crash with "No Overlay widget found". Plain GestureDetector is safe.
    return Semantics(
      label: tooltip,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: color ?? CkColors.neutral0.withValues(alpha: 0.18),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 16, color: CkColors.neutral0),
        ),
      ),
    );
  }
}
