import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/core/utils/display_name.dart';
import 'package:connek_frontend/features/auth/providers/accounts_provider.dart';
import 'package:connek_frontend/features/auth/providers/user_mode_provider.dart';
import 'package:connek_frontend/features/buy/providers/client_dashboard_provider.dart';
import 'package:connek_frontend/features/buy/providers/wallet_provider.dart';

import 'providers/profile_provider.dart';

/// # ProfilePage — "My account"
///
/// Pantalla de perfil del usuario. Composicion limpia con DS:
///
/// - Header: titulo "My account" + boton hamburguesa (abre Options sheet).
/// - Avatar circular centrado + nombre + ubicacion + link "Edit Profile".
/// - Card "Switch to Business" con toggle — usa `userModeProvider`.
/// - Card "Create a Business" outline (solo si no tiene negocios).
/// - Mini stats: Spending this month / Active request / Upcoming bookings.
///
/// Light/dark mode adaptativo via tokens Ck.
class ProfilePage extends ConsumerWidget {
  final String? initialTab;
  const ProfilePage({super.key, this.initialTab});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final profile = ref.watch(profileProvider).value;
    final isBusinessActive = ref.watch(isBusinessAccountActiveProvider);
    final canSwitchToBusiness = ref.watch(canSwitchToBusinessProvider);
    final activeBusiness = ref.watch(activeBusinessProvider);
    final dashboard = ref.watch(clientDashboardProvider).valueOrNull;

    final bg = isDark ? CkColors.neutral900 : CkColors.neutral100;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final mutedColor =
        isDark ? CkColors.neutral0.withValues(alpha: 0.5) : CkColors.neutral500;

    // Display data adaptado al modo activo.
    final String displayName;
    final String? avatarUrl;
    final String location;
    if (isBusinessActive && activeBusiness != null) {
      displayName = activeBusiness.name;
      avatarUrl = activeBusiness.profileImage;
      location = profile?.email ?? '';
    } else {
      displayName = resolveDisplayName(profile: profile);
      avatarUrl = profile?.photoId;
      location = _resolveLocation(profile);
    }

    final monthlySpentCents = dashboard?.profile.monthlySpentCents ?? 0;
    final activeReq = dashboard?.stats.activeRequestsCount ?? 0;
    final upcomingBookings = dashboard?.stats.pendingBookingsCount ?? 0;
    final walletBalance =
        ref.watch(walletProvider).valueOrNull?.balance ?? 0.0;

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            CkSpacing.sp6,
            CkSpacing.sp5,
            CkSpacing.sp6,
            100,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header: titulo "My account" (sin hamburger — las
              //    opciones viven inline abajo) ──────────────────────
              Text(
                'My account',
                style: TextStyle(
                  fontFamily: 'GoogleSansFlex',
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: CkSpacing.sp7),

              // ── Avatar + nombre + ubicacion + edit profile ───────────
              _ProfileHero(
                displayName: displayName,
                avatarUrl: avatarUrl,
                subtitle: location,
                textColor: textColor,
                mutedColor: mutedColor,
                onEditProfile: () =>
                    context.push('/client/profile/me'),
              ),
              const SizedBox(height: CkSpacing.sp7),

              // ── Switch to Business (toggle) ──────────────────────────
              _SwitchToBusinessCard(
                isOn: isBusinessActive,
                enabled: canSwitchToBusiness,
                onToggle: (v) {
                  if (v) {
                    final biz = ref
                        .read(userBusinessesProvider)
                        .firstOrNull;
                    if (biz != null) {
                      ref
                          .read(activeAccountProvider.notifier)
                          .selectBusiness(biz);
                    }
                  } else {
                    ref.read(activeAccountProvider.notifier).selectClient();
                  }
                },
              ),
              const SizedBox(height: CkSpacing.sp4),

              // ── Create a Business (outline) ──────────────────────────
              _CreateBusinessCard(
                isDark: isDark,
                onTap: () => context.push('/business/create/step1'),
              ),
              const SizedBox(height: CkSpacing.sp7),

              // ── Stats ─────────────────────────────────────────────────
              _StatCard(
                icon: HugeIcons.strokeRoundedCreditCard,
                value: _formatCurrency(monthlySpentCents),
                label: 'Spending this month',
                isDark: isDark,
                onTap: () => context.push('/client/wallet'),
              ),
              const SizedBox(height: CkSpacing.sp4),
              Row(
                children: [
                  Expanded(
                    child: _StatCard(
                      icon: HugeIcons.strokeRoundedFlash,
                      value: '$activeReq',
                      label: 'Active request',
                      isDark: isDark,
                      onTap: () => context.go('/client/requests'),
                    ),
                  ),
                  const SizedBox(width: CkSpacing.sp4),
                  Expanded(
                    child: _StatCard(
                      icon: HugeIcons.strokeRoundedCalendar03,
                      value: '$upcomingBookings',
                      label: 'Upcoming bookings',
                      isDark: isDark,
                      onTap: () => context.go('/client/booking'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: CkSpacing.sp8),

              // ── Options inline (antes vivian en un bottom sheet) ─────
              Text(
                'Options',
                style: TextStyle(
                  fontFamily: 'GoogleSansFlex',
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
              const SizedBox(height: CkSpacing.sp4),
              _OptionsList(
                isDark: isDark,
                walletBalance: walletBalance,
                textColor: textColor,
              ),
              const SizedBox(height: CkSpacing.sp5),

              // ── Logout ───────────────────────────────────────────────
              DsOptionRow(
                icon: HugeIcons.strokeRoundedLogout01,
                label: 'Logout',
                destructive: true,
                showLeading: false,
                showChevron: false,
                onTap: () async {
                  await Supabase.instance.client.auth.signOut();
                  if (context.mounted) context.go('/login');
                },
              ),
              const SizedBox(height: CkSpacing.sp5),

              // ── Footer version ───────────────────────────────────────
              Center(
                child: Text(
                  'v1.0.2  •  Connek Inc.',
                  style: TextStyle(
                    fontFamily: 'GoogleSansFlex',
                    fontSize: 11,
                    color: mutedColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Helpers ────────────────────────────────────────────────────────

  String _formatCurrency(int cents) {
    final amount = cents / 100;
    return NumberFormat.currency(symbol: '\$', decimalDigits: 2).format(amount);
  }

  String _resolveLocation(dynamic profile) {
    // Si el modelo de perfil tiene city/region/country, las concatena.
    // Fallback: email. Esto evita crash si el modelo no tiene esos campos.
    try {
      final city = profile?.city as String?;
      final region = profile?.region as String?;
      final country = profile?.country as String?;
      final parts = [city, region, country]
          .where((s) => s != null && s.trim().isNotEmpty)
          .toList();
      if (parts.isNotEmpty) return parts.join(', ');
    } catch (_) {}
    return profile?.email as String? ?? '';
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _OptionsList — lista inline con Settings, Wallet, Favorites, Connektions,
// Help & Support. Reemplaza al viejo bottom sheet de Options. Cada fila usa
// el componente reusable DsOptionRow.
// ─────────────────────────────────────────────────────────────────────────────

class _OptionsList extends StatelessWidget {
  final bool isDark;
  final double walletBalance;
  final Color textColor;

  const _OptionsList({
    required this.isDark,
    required this.walletBalance,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    final balanceLabel = NumberFormat.currency(
      symbol: '\$ ',
      decimalDigits: 2,
    ).format(walletBalance);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DsOptionRow(
          icon: HugeIcons.strokeRoundedSettings01,
          label: 'Settings',
          iconColor: CkColors.info500,
          onTap: () => context.push('/settings'),
        ),
        const SizedBox(height: CkSpacing.sp3),
        DsOptionRow(
          icon: HugeIcons.strokeRoundedWallet01,
          label: 'Wallet',
          iconColor: CkColors.info500,
          trailing: Text(
            balanceLabel,
            style: TextStyle(
              fontFamily: 'GoogleSansFlex',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: textColor,
            ),
          ),
          onTap: () => context.push('/client/wallet'),
        ),
        const SizedBox(height: CkSpacing.sp3),
        DsOptionRow(
          icon: HugeIcons.strokeRoundedFavourite,
          label: 'Favorites',
          iconColor: CkColors.error500,
          onTap: () => context.push('/client/bookmarks'),
        ),
        const SizedBox(height: CkSpacing.sp3),
        DsOptionRow(
          icon: HugeIcons.strokeRoundedUserMultiple,
          label: 'Connektions',
          iconColor: CkColors.secondary500,
          onTap: () => context.push('/chats'),
        ),
        const SizedBox(height: CkSpacing.sp3),
        DsOptionRow(
          icon: HugeIcons.strokeRoundedHelpCircle,
          label: 'Help & Support',
          iconColor: isDark ? CkColors.neutral400 : CkColors.neutral500,
          onTap: () => context.push('/client/support'),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _ProfileHero — avatar circular + nombre + ubicacion + Edit Profile link.
// ─────────────────────────────────────────────────────────────────────────────

class _ProfileHero extends StatelessWidget {
  final String displayName;
  final String? avatarUrl;
  final String subtitle;
  final Color textColor;
  final Color mutedColor;
  final VoidCallback onEditProfile;

  const _ProfileHero({
    required this.displayName,
    required this.avatarUrl,
    required this.subtitle,
    required this.textColor,
    required this.mutedColor,
    required this.onEditProfile,
  });

  bool get _hasUsablePhoto =>
      avatarUrl != null &&
      avatarUrl!.isNotEmpty &&
      (avatarUrl!.startsWith('http://') || avatarUrl!.startsWith('https://'));

  String get _initial {
    final clean = displayName.trim();
    return clean.isNotEmpty ? clean[0].toUpperCase() : 'U';
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        children: [
          // Avatar grande centrado.
          Container(
            width: 110,
            height: 110,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [CkColors.primary500, CkColors.secondary500],
              ),
            ),
            padding: const EdgeInsets.all(3),
            child: ClipOval(
              child: SizedBox(
                width: 104,
                height: 104,
                child: _hasUsablePhoto
                    ? CachedNetworkImage(
                        imageUrl: avatarUrl!,
                        fit: BoxFit.cover,
                        placeholder: (_, _) =>
                            Container(color: CkColors.neutral100),
                        errorWidget: (_, _, _) => _initialsFallback(),
                      )
                    : _initialsFallback(),
              ),
            ),
          ),
          const SizedBox(height: CkSpacing.sp4),

          // Nombre.
          Text(
            displayName.isEmpty ? 'Welcome' : displayName,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'GoogleSansFlex',
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: textColor,
              height: 1.1,
            ),
          ),
          if (subtitle.isNotEmpty) ...[
            const SizedBox(height: CkSpacing.sp2),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'GoogleSansFlex',
                fontSize: 13,
                color: mutedColor,
              ),
            ),
          ],
          const SizedBox(height: CkSpacing.sp3),

          // Edit Profile link en azul brand.
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onEditProfile,
              borderRadius: BorderRadius.circular(CkRadius.full),
              child: const Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: CkSpacing.sp3,
                  vertical: CkSpacing.sp2,
                ),
                child: Text(
                  'Edit Profile',
                  style: TextStyle(
                    fontFamily: 'GoogleSansFlex',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: CkColors.info500,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _initialsFallback() {
    return Container(
      color: CkColors.secondary500,
      alignment: Alignment.center,
      child: Text(
        _initial,
        style: const TextStyle(
          fontFamily: 'GoogleSansFlex',
          fontSize: 40,
          fontWeight: FontWeight.w700,
          color: CkColors.neutral0,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _SwitchToBusinessCard — card azul con toggle a la derecha.
// ─────────────────────────────────────────────────────────────────────────────

class _SwitchToBusinessCard extends StatelessWidget {
  final bool isOn;
  final bool enabled;
  final ValueChanged<bool> onToggle;

  const _SwitchToBusinessCard({
    required this.isOn,
    required this.enabled,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final opacity = enabled ? 1.0 : 0.55;
    return Opacity(
      opacity: opacity,
      child: Material(
        color: CkColors.info500,
        borderRadius: BorderRadius.circular(CkRadius.rs6),
        child: InkWell(
          onTap: enabled ? () => onToggle(!isOn) : null,
          borderRadius: BorderRadius.circular(CkRadius.rs6),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              CkSpacing.sp5,
              CkSpacing.sp5,
              CkSpacing.sp4,
              CkSpacing.sp5,
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: CkColors.neutral0.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(CkRadius.rs5),
                  ),
                  child: const Icon(
                    HugeIcons.strokeRoundedBriefcase01,
                    color: CkColors.neutral0,
                    size: 20,
                  ),
                ),
                const SizedBox(width: CkSpacing.sp4),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Switch to Business',
                        style: TextStyle(
                          fontFamily: 'GoogleSansFlex',
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: CkColors.neutral0,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Manage your services & bookings',
                        style: TextStyle(
                          fontFamily: 'GoogleSansFlex',
                          fontSize: 12,
                          color: CkColors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch.adaptive(
                  value: isOn,
                  onChanged: enabled ? onToggle : null,
                  activeThumbColor: CkColors.neutral0,
                  activeTrackColor: CkColors.info700,
                  inactiveThumbColor: CkColors.neutral0,
                  inactiveTrackColor:
                      CkColors.neutral0.withValues(alpha: 0.25),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _CreateBusinessCard — card outline con icono + "Create a Business" + "+".
// ─────────────────────────────────────────────────────────────────────────────

class _CreateBusinessCard extends StatelessWidget {
  final bool isDark;
  final VoidCallback onTap;

  const _CreateBusinessCard({required this.isDark, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? CkColors.neutral900 : CkColors.neutral0;
    final borderClr = isDark
        ? CkColors.neutral0.withValues(alpha: 0.10)
        : CkColors.neutral1000.withValues(alpha: 0.08);
    final iconBg = isDark
        ? CkColors.neutral0.withValues(alpha: 0.06)
        : CkColors.neutral100;
    final titleColor = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final mutedColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.5)
        : CkColors.neutral500;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(CkRadius.rs6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(CkRadius.rs6),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(CkRadius.rs6),
            border: Border.all(color: borderClr, width: 1),
          ),
          padding: const EdgeInsets.fromLTRB(
            CkSpacing.sp5,
            CkSpacing.sp5,
            CkSpacing.sp4,
            CkSpacing.sp5,
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(CkRadius.rs5),
                ),
                child: Icon(
                  HugeIcons.strokeRoundedStore01,
                  color: titleColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: CkSpacing.sp4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Create a Business',
                      style: TextStyle(
                        fontFamily: 'GoogleSansFlex',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: titleColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Manage your services & bookings',
                      style: TextStyle(
                        fontFamily: 'GoogleSansFlex',
                        fontSize: 12,
                        color: mutedColor,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                HugeIcons.strokeRoundedAdd01,
                color: titleColor,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _StatCard — card pequena con icon-square + value grande + label.
// ─────────────────────────────────────────────────────────────────────────────

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final bool isDark;
  final VoidCallback? onTap;

  const _StatCard({
    required this.icon,
    required this.value,
    required this.label,
    required this.isDark,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? CkColors.neutral900 : CkColors.neutral0;
    final borderClr = isDark
        ? CkColors.neutral0.withValues(alpha: 0.06)
        : CkColors.neutral1000.withValues(alpha: 0.05);
    final iconBg = CkColors.info500.withValues(alpha: isDark ? 0.18 : 0.10);
    final titleColor = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final mutedColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.5)
        : CkColors.neutral500;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(CkRadius.rs5),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(CkRadius.rs5),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(CkRadius.rs5),
            border: Border.all(color: borderClr, width: 1),
          ),
          padding: const EdgeInsets.all(CkSpacing.sp4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(CkRadius.rs4),
                ),
                child: Icon(icon, color: CkColors.info500, size: 18),
              ),
              const SizedBox(width: CkSpacing.sp4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'GoogleSansFlex',
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: titleColor,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      style: TextStyle(
                        fontFamily: 'GoogleSansFlex',
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: mutedColor,
                        letterSpacing: 0.4,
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
