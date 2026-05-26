import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # ExpandableContactCard
///
/// Card de contacto (lead, cliente, prospect) con:
///
/// - Avatar circular + nombre + role/descripción.
/// - **Badges opcionales** a la derecha del nombre (`NEW LEAD`,
///   `REGISTERED`, `PROPOSAL`, etc.) — usar `ContactBadge` del DS.
/// - **Expand-on-tap**: el chevron rota 90° y se despliega abajo
///   una lista de acciones contextuales (`ExpandableContactAction`).
///
/// Reemplaza el patrón de "lista dividida en secciones por tipo"
/// (antiguos vs nuevos, registrados vs no, etc.) — el badge resuelve
/// la diferenciación visual y el expand muestra solo las acciones
/// relevantes para ese tipo.
///
/// ## Uso
///
/// ```dart
/// ExpandableContactCard(
///   name: 'Brooklyn Simmons',
///   role: 'App mobile development',
///   avatarUrl: '...',
///   badges: [
///     if (isNewLead) ContactBadge.newLead(),
///     if (isRegistered) ContactBadge.registered(),
///   ],
///   actions: [
///     ExpandableContactAction(
///       icon: HugeIcons.strokeRoundedMessage01,
///       label: 'Chat',
///       onTap: () => ...,
///     ),
///     ExpandableContactAction(
///       icon: HugeIcons.strokeRoundedCall,
///       label: 'Call',
///       onTap: () => ...,
///     ),
///     ExpandableContactAction(
///       icon: HugeIcons.strokeRoundedFile01,
///       label: 'Send proposal',
///       primary: true,
///       onTap: () => ...,
///     ),
///   ],
/// );
/// ```
class ExpandableContactCard extends StatefulWidget {
  final String name;
  final String? role;
  final String? avatarUrl;

  /// Badges a mostrar a la derecha del nombre (NEW LEAD, REGISTERED).
  /// Vacío = no badges.
  final List<Widget> badges;

  /// Acciones que aparecen al expandir. Si vacío, el card no expande
  /// y simplemente dispara `onPrimaryTap` al tocarlo.
  final List<ExpandableContactAction> actions;

  /// Callback opcional para el tap principal cuando el card NO tiene
  /// actions (modo simple). Si hay actions, se ignora.
  final VoidCallback? onPrimaryTap;

  /// Inicial expandido. Default `false`.
  final bool initiallyExpanded;

  /// Avatar size. Default 44.
  final double avatarSize;

  const ExpandableContactCard({
    super.key,
    required this.name,
    this.role,
    this.avatarUrl,
    this.badges = const [],
    this.actions = const [],
    this.onPrimaryTap,
    this.initiallyExpanded = false,
    this.avatarSize = 44,
  });

  @override
  State<ExpandableContactCard> createState() => _ExpandableContactCardState();
}

class _ExpandableContactCardState extends State<ExpandableContactCard>
    with SingleTickerProviderStateMixin {
  late bool _expanded = widget.initiallyExpanded;
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: widget.initiallyExpanded ? 1 : 0,
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _toggle() {
    if (widget.actions.isEmpty) {
      widget.onPrimaryTap?.call();
      return;
    }
    setState(() => _expanded = !_expanded);
    if (_expanded) {
      _ctrl.forward();
    } else {
      _ctrl.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasActions = widget.actions.isNotEmpty;
    final outerBg = isDark
        ? CkColors.neutral0.withValues(alpha: 0.04)
        : CkColors.neutral50;
    final innerBg = AppColors.surface(context);

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: outerBg,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Material(
        color: innerBg,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: _toggle,
          borderRadius: BorderRadius.circular(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Header row (siempre visible) ────────────────────
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(
                  children: [
                    _Avatar(
                      name: widget.name,
                      url: widget.avatarUrl,
                      size: widget.avatarSize,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.name.isEmpty
                                ? 'Client'
                                : widget.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              color: AppColors.primary(context),
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              height: 1.2,
                            ),
                          ),
                          if (widget.role != null &&
                              widget.role!.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              widget.role!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                color: AppColors.muted(context),
                                fontSize: 12,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                          ],
                          if (widget.badges.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              children: widget.badges,
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (hasActions)
                      RotationTransition(
                        turns: Tween<double>(begin: 0, end: 0.25)
                            .animate(_ctrl),
                        child: Icon(
                          HugeIcons.strokeRoundedArrowRight01,
                          color: AppColors.muted(context),
                          size: 20,
                        ),
                      )
                    else if (widget.onPrimaryTap != null)
                      Icon(
                        HugeIcons.strokeRoundedArrowRight01,
                        color: AppColors.muted(context),
                        size: 18,
                      ),
                  ],
                ),
              ),
              // ── Expanded actions (visible solo al expandir) ──────
              if (hasActions)
                SizeTransition(
                  sizeFactor: CurvedAnimation(
                    parent: _ctrl,
                    curve: Curves.easeOutCubic,
                  ),
                  child: FadeTransition(
                    opacity: _ctrl,
                    child: Column(
                      children: [
                        Padding(
                          padding:
                              const EdgeInsets.symmetric(horizontal: 12),
                          child: Container(
                            height: 1,
                            color: AppColors.outline(context)
                                .withValues(alpha: 0.4),
                          ),
                        ),
                        const SizedBox(height: 6),
                        for (final a in widget.actions)
                          _ActionRow(action: a),
                        const SizedBox(height: 6),
                      ],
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

class ExpandableContactAction {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// Variante destacada (texto en accent color en vez de primary).
  final bool primary;

  /// Variante destructiva (texto en rojo).
  final bool destructive;

  const ExpandableContactAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
    this.destructive = false,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// Sub-widgets internos
// ─────────────────────────────────────────────────────────────────────────────

class _ActionRow extends StatelessWidget {
  final ExpandableContactAction action;
  const _ActionRow({required this.action});

  @override
  Widget build(BuildContext context) {
    final color = action.destructive
        ? CkColors.error500
        : (action.primary
            ? CkColors.info500
            : AppColors.primary(context));
    return InkWell(
      onTap: action.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Icon(action.icon, color: color, size: 18),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                action.label,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: color,
                  fontSize: 13.5,
                  fontWeight: action.primary
                      ? FontWeight.w600
                      : FontWeight.w500,
                ),
              ),
            ),
            Icon(
              HugeIcons.strokeRoundedArrowRight01,
              color: AppColors.muted(context).withValues(alpha: 0.6),
              size: 14,
            ),
          ],
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final String name;
  final String? url;
  final double size;
  const _Avatar({required this.name, this.url, this.size = 44});

  @override
  Widget build(BuildContext context) {
    final hasUrl = url != null && url!.isNotEmpty;
    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.outline(context).withValues(alpha: 0.4),
        border: Border.all(
          color: AppColors.outline(context).withValues(alpha: 0.6),
          width: 1,
        ),
      ),
      child: hasUrl
          ? CachedNetworkImage(
              imageUrl: url!,
              fit: BoxFit.cover,
              errorWidget: (_, _, _) => _Initials(initial: initial),
            )
          : _Initials(initial: initial),
    );
  }
}

class _Initials extends StatelessWidget {
  final String initial;
  const _Initials({required this.initial});

  @override
  Widget build(BuildContext context) {
    // Inverso del tema: light -> bg negro + letra blanca; dark -> bg
    // blanco + letra negra. Uniforme cross-feature, sin colores
    // hashed por nombre (mas limpio y predecible).
    return Container(
      alignment: Alignment.center,
      color: AppColors.primary(context),
      child: Text(
        initial,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          color: AppColors.onPrimary(context),
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
