import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/features/buy/pages/business_profile/shared_widgets.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Layout compartido para perfiles tipo "social" (cliente / business).
///
/// Estructura:
///   - Banner fijo arriba (300px) con imagen + vignette + fade.
///   - Card flotante con avatar (en negative offset), nombre, subtítulo,
///     bio y un slot de acciones a la derecha del nombre.
///   - Body opcional (about, posts, lo que sea) debajo.
///
/// Es framework-agnostic respecto al modelo: recibe primitivas (strings y
/// callbacks). Cliente y business le pasan los datos ya resueltos.
class ProfileShell extends StatelessWidget {
  final String bannerUrl;
  final String avatarUrl;
  final String name;
  final String? subtitle;
  final String? bio;
  final bool isVerified;

  /// Acciones a la derecha del nombre (chat, llamar, editar, etc).
  /// Cada cliente arma sus propios botones.
  final List<Widget> headerActions;

  /// Contenido principal debajo del card (about section, lista de posts, etc).
  final Widget? body;

  /// Top-left back button. Se muestra si `onBack != null`.
  final VoidCallback? onBack;

  /// Top-right actions (compartir, editar, etc).
  final List<Widget> topRightActions;

  /// Color de fondo del scaffold (lo elige el caller para coherencia).
  final Color backgroundColor;

  /// Fallback icon when avatar fails to load.
  final IconData avatarFallbackIcon;

  const ProfileShell({
    super.key,
    required this.bannerUrl,
    required this.avatarUrl,
    required this.name,
    required this.backgroundColor,
    this.subtitle,
    this.bio,
    this.isVerified = false,
    this.headerActions = const [],
    this.body,
    this.onBack,
    this.topRightActions = const [],
    this.avatarFallbackIcon = HugeIcons.strokeRoundedUser,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: backgroundColor),

        // Fixed banner
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 300,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (bannerUrl.isNotEmpty)
                CachedNetworkImage(
                  imageUrl: bannerUrl,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => const _BannerFallback(),
                  errorWidget: (_, __, ___) => const _BannerFallback(),
                )
              else
                const _BannerFallback(),
              // Top dark vignette
              Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xCC000000), Colors.transparent],
                    stops: [0.0, 0.55],
                  ),
                ),
              ),
              // Bottom fade to bg
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      backgroundColor.withValues(alpha: 0.7),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.4],
                  ),
                ),
              ),
            ],
          ),
        ),

        // Scrollable content
        SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 220),
              _ProfileCard(
                avatarUrl: avatarUrl,
                name: name,
                subtitle: subtitle,
                bio: bio,
                isVerified: isVerified,
                isDark: isDark,
                headerActions: headerActions,
                avatarFallbackIcon: avatarFallbackIcon,
              ),
              if (body != null) body!,
              const SizedBox(height: 32),
            ],
          ),
        ),

        // Top nav overlay
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Row(
                children: [
                  if (onBack != null)
                    _GlassIconButton(
                      icon: HugeIcons.strokeRoundedArrowLeft01,
                      onTap: onBack!,
                      tooltip: 'Volver',
                    ),
                  const Spacer(),
                  for (int i = 0; i < topRightActions.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    topRightActions[i],
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BannerFallback extends StatelessWidget {
  const _BannerFallback();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [kBpIndigo, kBpViolet],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  final String avatarUrl;
  final String name;
  final String? subtitle;
  final String? bio;
  final bool isVerified;
  final bool isDark;
  final List<Widget> headerActions;
  final IconData avatarFallbackIcon;

  const _ProfileCard({
    required this.avatarUrl,
    required this.name,
    required this.subtitle,
    required this.bio,
    required this.isVerified,
    required this.isDark,
    required this.headerActions,
    required this.avatarFallbackIcon,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: CkColors.black12,
            blurRadius: 24,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Avatar offset out of the card top
          Stack(
            clipBehavior: Clip.none,
            children: [
              const SizedBox(height: 56, width: double.infinity),
              Positioned(
                top: -46,
                left: 20,
                child: _Avatar(
                  url: avatarUrl,
                  fallbackIcon: avatarFallbackIcon,
                  isVerified: isVerified,
                ),
              ),
            ],
          ),

          // Name + actions
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  name,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontWeight: FontWeight.bold,
                                    fontSize: 22,
                                    color: isDark
                                        ? CkColors.neutral0
                                        : CkColors.neutral1000,
                                    height: 1.1,
                                  ),
                                ),
                              ),
                              if (isVerified) ...[
                                const SizedBox(width: 6),
                                const Icon(
                                  HugeIcons.strokeRoundedCheckmarkBadge01,
                                  size: 18,
                                  color: kBpIndigo,
                                ),
                              ],
                            ],
                          ),
                          if (subtitle != null && subtitle!.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              subtitle!,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                color: kBpIndigo,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (headerActions.isNotEmpty) ...[
                      const SizedBox(width: 12),
                      for (int i = 0; i < headerActions.length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        headerActions[i],
                      ],
                    ],
                  ],
                ),
                if (bio != null && bio!.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    bio!,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 14,
                      height: 1.5,
                      color: isDark
                          ? CkColors.neutral0.withValues(alpha: 0.7)
                          : CkColors.neutral1000.withValues(alpha: 0.65),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final String url;
  final IconData fallbackIcon;
  final bool isVerified;

  const _Avatar({
    required this.url,
    required this.fallbackIcon,
    required this.isVerified,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 92,
      height: 92,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: theme.scaffoldBackgroundColor, width: 4),
        boxShadow: [
          BoxShadow(
            color: kBpIndigo.withValues(alpha: 0.25),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Container(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: kBpGradient,
        ),
        padding: const EdgeInsets.all(2.5),
        child: ClipOval(
          child: url.isEmpty
              ? _avatarFallback(context)
              : CachedNetworkImage(
                  imageUrl: url,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => const ColoredBox(
                    color: CkColors.neutral100,
                    child: Center(
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: CkColors.neutral0,
                      ),
                    ),
                  ),
                  errorWidget: (_, __, ___) => _avatarFallback(context),
                ),
        ),
      ),
    );
  }

  Widget _avatarFallback(BuildContext context) {
    return ColoredBox(
      color: CkColors.neutral100,
      child: Icon(fallbackIcon, color: CkColors.neutral400, size: 38),
    );
  }
}

class _GlassIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;

  const _GlassIconButton({
    required this.icon,
    required this.onTap,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: CkColors.neutral1000.withValues(alpha: 0.32),
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: tooltip,
        icon: Icon(icon, size: 18, color: CkColors.neutral0),
        onPressed: onTap,
      ),
    );
  }
}

/// Helper para que el caller arme botones de header con el mismo estilo
/// glass que usa la app, sin que tenga que conocer los detalles.
class ProfileHeaderActionButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final bool primary;
  final String? tooltip;

  const ProfileHeaderActionButton({
    super.key,
    required this.icon,
    this.onTap,
    this.primary = false,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (primary) {
      return Container(
        decoration: BoxDecoration(
          gradient: kBpGradient,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Icon(icon, color: CkColors.neutral0, size: 20),
            ),
          ),
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.05)
            : CkColors.neutral1000.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? CkColors.white12 : CkColors.black12,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Tooltip(
            message: tooltip ?? '',
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Icon(
                icon,
                color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                size: 20,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
