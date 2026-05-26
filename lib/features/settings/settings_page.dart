import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/locale_provider.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/services/biometric_service.dart';
import '../settings/providers/profile_provider.dart';
import '../../core/utils/display_name.dart';
import 'widgets/edit_client_profile_sheet.dart';
import '../../features/auth/providers/accounts_provider.dart';
import '../../core/models/user_model.dart';
import '../../core/ui/componentes/widgets/empty_space.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  // Local biometric state so the switch updates without a full rebuild
  bool? _biometricEnabled;

  @override
  void initState() {
    super.initState();
    ref
        .read(biometricServiceProvider)
        .isBiometricEnabled()
        .then((v) => mounted ? setState(() => _biometricEnabled = v) : null);
  }

  // ── Design tokens ──────────────────────────────────────────────────────────
  static const _kIndigo = CkColors.primary500;
  static const _kViolet = CkColors.secondary500;
  static const _kGreen = CkColors.success500;
  static const _kAmber = CkColors.warning500;
  static const _kRed = CkColors.error500;
  static const _kBlue = CkColors.info500;
  static const _kSlate = CkColors.neutral500;

  void _showInfoSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openPrivacyPolicy() async {
    if (!mounted) return;
    context.push('/legal/privacy');
  }

  Future<void> _openTermsOfService() async {
    if (!mounted) return;
    context.push('/legal/terms');
  }

  Future<void> _rateApp() async {
    final androidStore = Uri.parse(
      'market://details?id=com.connek.app',
    );
    final androidWeb = Uri.parse(
      'https://play.google.com/store/apps/details?id=com.connek.app',
    );
    final iosStore = Uri.parse('itms-apps://itunes.apple.com/app/id0000000000');
    final iosWeb = Uri.parse('https://apps.apple.com/app/id0000000000');
    final feedbackMail = Uri.parse(
      'mailto:support@connek.com?subject=Rate%20Connek&body=Quiero%20dejar%20mi%20valoraci%C3%B3n%20de%20la%20app',
    );

    try {
      bool launched = false;
      if (!kIsWeb && Platform.isAndroid) {
        launched = await launchUrl(
          androidStore,
          mode: LaunchMode.externalApplication,
        );
        if (!launched) {
          launched = await launchUrl(
            androidWeb,
            mode: LaunchMode.externalApplication,
          );
        }
      } else if (!kIsWeb && Platform.isIOS) {
        launched = await launchUrl(
          iosStore,
          mode: LaunchMode.externalApplication,
        );
        if (!launched) {
          launched = await launchUrl(
            iosWeb,
            mode: LaunchMode.externalApplication,
          );
        }
      } else {
        launched = await launchUrl(
          androidWeb,
          mode: LaunchMode.externalApplication,
        );
      }

      if (!launched) {
        await launchUrl(feedbackMail, mode: LaunchMode.externalApplication);
      }
    } catch (_) {
      _showInfoSnack('No se pudo abrir la valoración. Inténtalo de nuevo.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final t = ref.watch(translationProvider).value ?? {};
    final currentLocale = ref.watch(localeProvider);
    final currentTheme = ref.watch(themeProvider);
    final profileAsync = ref.watch(profileProvider);
    final isBusinessMode = ref.watch(isBusinessAccountActiveProvider);
    final activeBiz = ref.watch(activeBusinessProvider);

    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral100;
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final border = isDark
        ? CkColors.neutral0.withValues(alpha: 0.07)
        : CkColors.neutral1000.withValues(alpha: 0.06);
    final divider = isDark
        ? CkColors.neutral0.withValues(alpha: 0.05)
        : CkColors.neutral1000.withValues(alpha: 0.05);
    final labelClr = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final mutedClr = isDark
        ? CkColors.neutral0.withValues(alpha: 0.42)
        : CkColors.neutral1000.withValues(alpha: 0.42);
    final sectionHeaderClr = isDark
        ? CkColors.neutral0.withValues(alpha: 0.35)
        : CkColors.neutral1000.withValues(alpha: 0.35);

    return Scaffold(
      backgroundColor: bg,
      body: Column(
        children: [
            Expanded(
              child: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 60),
        children: [
          const EmptySpace(),
          // ── Profile summary card ──────────────────────────────────────────
          _profileCard(
            context,
            profileAsync: profileAsync,
            isBusinessMode: isBusinessMode,
            activeBizName: activeBiz?.name,
            activeBizImage: activeBiz?.profileImage,
            isDark: isDark,
            cardBg: cardBg,
            border: border,
            labelClr: labelClr,
            mutedClr: mutedClr,
          ),

          const SizedBox(height: 28),

          // ── Appearance ────────────────────────────────────────────────────
          _sectionHeader(
            t['settings_appearance'] ?? 'Appearance',
            sectionHeaderClr,
          ),
          const SizedBox(height: 8),
          _card(
            isDark: isDark,
            cardBg: cardBg,
            border: border,
            children: [
              // Theme segment
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _iconPill(HugeIcons.strokeRoundedBrush, _kViolet),
                        const SizedBox(width: 12),
                        Text(
                          t['settings_theme'] ?? 'Theme',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: labelClr,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _ThemeSegment(
                      current: currentTheme,
                      isDark: isDark,
                      border: border,
                      labels: [
                        t['settings_theme_light'] ?? 'Light',
                        t['settings_theme_dark'] ?? 'Dark',
                        t['settings_theme_system'] ?? 'System',
                      ],
                      onSelect: (mode) =>
                          ref.read(themeProvider.notifier).setTheme(mode),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // ── Language ──────────────────────────────────────────────────────
          _sectionHeader(
            t['settings_language'] ?? 'Language',
            sectionHeaderClr,
          ),
          const SizedBox(height: 8),
          _card(
            isDark: isDark,
            cardBg: cardBg,
            border: border,
            children: [
              _langRow(
                context,
                ref,
                'English',
                'en',
                '🇺🇸',
                currentLocale,
                isDark,
                labelClr,
                divider,
                isLast: false,
              ),
              _langRow(
                context,
                ref,
                'Español',
                'es',
                '🇪🇸',
                currentLocale,
                isDark,
                labelClr,
                divider,
                isLast: false,
              ),
              _langRow(
                context,
                ref,
                'Français',
                'fr',
                '🇫🇷',
                currentLocale,
                isDark,
                labelClr,
                divider,
                isLast: false,
              ),
              _langRow(
                context,
                ref,
                'Русский',
                'ru',
                '🇷🇺',
                currentLocale,
                isDark,
                labelClr,
                divider,
                isLast: true,
              ),
            ],
          ),

          const SizedBox(height: 20),

          // ── Security ─────────────────────────────────────────────────────
          _sectionHeader(
            t['settings_security'] ?? 'Security',
            sectionHeaderClr,
          ),
          const SizedBox(height: 8),
          _card(
            isDark: isDark,
            cardBg: cardBg,
            border: border,
            children: [
              _switchRow(
                icon: HugeIcons.strokeRoundedFingerPrint,
                iconColor: _kBlue,
                label: t['settings_biometric'] ?? 'Biometric Login',
                subtitle:
                    t['settings_biometric_sub'] ?? 'Use Face ID or fingerprint',
                value: _biometricEnabled ?? false,
                isDark: isDark,
                labelClr: labelClr,
                mutedClr: mutedClr,
                divider: divider,
                isLast: true,
                onChanged: (v) async {
                  final biometricService = ref.read(biometricServiceProvider);

                  if (!v) {
                    await biometricService.setBiometricEnabled(false);
                    if (mounted) setState(() => _biometricEnabled = false);
                    return;
                  }

                  final available = await biometricService
                      .isBiometricAvailable();
                  if (!available) {
                    await biometricService.setBiometricEnabled(false);
                    if (mounted) setState(() => _biometricEnabled = false);
                    _showInfoSnack(
                      'Tu dispositivo no tiene biometría disponible.',
                    );
                    return;
                  }

                  final authenticated = await biometricService.authenticate();
                  if (!authenticated) {
                    if (mounted) setState(() => _biometricEnabled = false);
                    _showInfoSnack('No se pudo verificar la biometría.');
                    return;
                  }

                  await biometricService.setBiometricEnabled(true);
                  if (mounted) setState(() => _biometricEnabled = true);
                  _showInfoSnack('Inicio biométrico activado.');
                },
              ),
            ],
          ),

          const SizedBox(height: 20),

          // ── Notifications ─────────────────────────────────────────────────
          _sectionHeader(
            t['settings_notifications'] ?? 'Notifications',
            sectionHeaderClr,
          ),
          const SizedBox(height: 8),
          _card(
            isDark: isDark,
            cardBg: cardBg,
            border: border,
            children: [
              _switchRow(
                icon: HugeIcons.strokeRoundedNotification01,
                iconColor: _kAmber,
                label: t['settings_notif_push'] ?? 'Push Notifications',
                subtitle:
                    t['settings_notif_push_sub'] ??
                    'Bookings, messages & offers',
                value: true,
                isDark: isDark,
                labelClr: labelClr,
                mutedClr: mutedClr,
                divider: divider,
                isLast: false,
                onChanged: (_) {},
              ),
              _switchRow(
                icon: HugeIcons.strokeRoundedMail01,
                iconColor: _kGreen,
                label: t['settings_notif_email'] ?? 'Email Notifications',
                subtitle:
                    t['settings_notif_email_sub'] ?? 'Receipts, updates & news',
                value: true,
                isDark: isDark,
                labelClr: labelClr,
                mutedClr: mutedClr,
                divider: divider,
                isLast: true,
                onChanged: (_) {},
              ),
            ],
          ),

          const SizedBox(height: 20),

          // ── About ────────────────────────────────────────────────────────
          _sectionHeader(t['settings_about'] ?? 'About', sectionHeaderClr),
          const SizedBox(height: 8),
          _card(
            isDark: isDark,
            cardBg: cardBg,
            border: border,
            children: [
              _navRow(
                icon: HugeIcons.strokeRoundedShield01,
                iconColor: _kIndigo,
                label: t['settings_privacy'] ?? 'Privacy Policy',
                isDark: isDark,
                labelClr: labelClr,
                mutedClr: mutedClr,
                divider: divider,
                isLast: false,
                onTap: _openPrivacyPolicy,
              ),
              _navRow(
                icon: HugeIcons.strokeRoundedFile01,
                iconColor: _kSlate,
                label: t['settings_terms'] ?? 'Terms of Service',
                isDark: isDark,
                labelClr: labelClr,
                mutedClr: mutedClr,
                divider: divider,
                isLast: false,
                onTap: _openTermsOfService,
              ),
              _navRow(
                icon: HugeIcons.strokeRoundedStarOff,
                iconColor: _kAmber,
                label: t['settings_rate'] ?? 'Rate the App',
                isDark: isDark,
                labelClr: labelClr,
                mutedClr: mutedClr,
                divider: divider,
                isLast: false,
                onTap: _rateApp,
              ),
              _infoRow(
                icon: HugeIcons.strokeRoundedInformationCircle,
                iconColor: _kSlate,
                label: t['settings_version'] ?? 'App Version',
                value: '1.0.0',
                isDark: isDark,
                labelClr: labelClr,
                mutedClr: mutedClr,
                isLast: true,
              ),
            ],
          ),

          const SizedBox(height: 32),

          // ── Danger zone ───────────────────────────────────────────────────
          _card(
            isDark: isDark,
            cardBg: cardBg,
            border: _kRed.withValues(alpha: 0.18),
            children: [
              _navRow(
                icon: HugeIcons.strokeRoundedDelete01,
                iconColor: _kRed,
                label: t['settings_delete_account'] ?? 'Delete Account',
                isDark: isDark,
                labelClr: _kRed,
                mutedClr: mutedClr,
                divider: divider,
                isLast: true,
                onTap: () => _confirmDeleteAccount(context, t),
              ),
            ],
          ),
        ],
      ),
            ),
          ],
        ),
    );
  }

  // ── Profile summary ───────────────────────────────────────────────────────

  Widget _profileCard(
    BuildContext context, {
    required AsyncValue profileAsync,
    required bool isBusinessMode,
    required String? activeBizName,
    required String? activeBizImage,
    required bool isDark,
    required Color cardBg,
    required Color border,
    required Color labelClr,
    required Color mutedClr,
  }) {
    return profileAsync.when(
      data: (user) {
        final String name;
        final String? avatarUrl;
        final String email;

        if (isBusinessMode && activeBizName != null) {
          name = activeBizName;
          avatarUrl = activeBizImage;
          email = user?.email ?? '';
        } else {
          // Centralised resolver — same chain everywhere in the app.
          name = resolveDisplayName(profile: user);
          avatarUrl = user?.photoId;
          email = user?.email ?? Supabase.instance.client.auth.currentUser?.email ?? '';
        }
        final initials = name.isNotEmpty ? name[0].toUpperCase() : '?';

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [CkColors.primary500, CkColors.primary700],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: CkColors.primary500.withValues(alpha: 0.3),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: CkColors.neutral0.withValues(alpha: 0.3),
                    width: 2,
                  ),
                ),
                child: ClipOval(
                  child: avatarUrl != null && avatarUrl.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: avatarUrl,
                          fit: BoxFit.cover,
                          errorWidget: (_, _, _) => _initialsCircle(initials),
                        )
                      : _initialsCircle(initials),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? 'Tú' : name,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: CkColors.neutral0,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (email.isNotEmpty)
                      Text(
                        email,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 13,
                          color: CkColors.neutral0.withValues(alpha: 0.65),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: () => _showEditProfileSheet(context, user),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: CkColors.neutral0.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: CkColors.neutral0.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Text(
                    'Edit',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: CkColors.neutral0,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
      loading: () => const SizedBox(height: 86),
      error: (_, _) => const SizedBox.shrink(),
    );
  }

  // ── Edit Profile Sheet ─────────────────────────────────────────────────────

  void _showEditProfileSheet(BuildContext context, UserProfile? user) {
    if (user == null) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const EditClientProfileSheet(),
    );
  }

  Widget _tabBtn(
    String label,
    int index,
    int selected,
    bool isDark,
    VoidCallback onTap,
  ) {
    final isSelected = index == selected;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          margin: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: isSelected
                ? (index == 0 ? _kIndigo : _kViolet)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isSelected
                  ? CkColors.neutral0
                  : (isDark ? CkColors.white54 : CkColors.black45),
            ),
          ),
        ),
      ),
    );
  }

  Widget _initialsCircleColor(String initial) {
    return Container(
      color: _kIndigo.withValues(alpha: 0.3),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          color: CkColors.neutral0,
          fontSize: 22,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _initialsCircle(String initial) {
    return Container(
      color: CkColors.neutral0.withValues(alpha: 0.2),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          color: CkColors.neutral0,
          fontSize: 22,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  // ── Section header ────────────────────────────────────────────────────────

  Widget _sectionHeader(String title, Color color) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
          letterSpacing: 1.1,
        ),
      ),
    );
  }

  // ── Card wrapper ──────────────────────────────────────────────────────────

  Widget _card({
    required bool isDark,
    required Color cardBg,
    required Color border,
    required List<Widget> children,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: isDark ? 0.18 : 0.04),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(children: children),
    );
  }

  // ── Icon pill ─────────────────────────────────────────────────────────────

  Widget _iconPill(IconData icon, Color color) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: color, size: 18),
    );
  }

  // ── Language row ──────────────────────────────────────────────────────────

  Widget _langRow(
    BuildContext context,
    WidgetRef ref,
    String label,
    String code,
    String flag,
    String current,
    bool isDark,
    Color labelClr,
    Color divider, {
    required bool isLast,
  }) {
    final isSelected = code == current;
    return Column(
      children: [
        InkWell(
          onTap: () => ref.read(localeProvider.notifier).setLocale(code),
          borderRadius: BorderRadius.circular(isLast ? 0 : 0).copyWith(
            bottomLeft: isLast ? const Radius.circular(18) : Radius.zero,
            bottomRight: isLast ? const Radius.circular(18) : Radius.zero,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Text(flag, style: const TextStyle(fontSize: 22)),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 15,
                      fontWeight: isSelected
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: labelClr,
                    ),
                  ),
                ),
                if (isSelected)
                  Container(
                    width: 22,
                    height: 22,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: CkColors.primary500,
                    ),
                    child: const Icon(
                      HugeIcons.strokeRoundedCheckmarkCircle01,
                      size: 13,
                      color: CkColors.neutral0,
                    ),
                  )
                else
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: divider, width: 1.5),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (!isLast)
          Divider(height: 1, thickness: 0.5, indent: 16, color: divider),
      ],
    );
  }

  // ── Switch row ────────────────────────────────────────────────────────────

  Widget _switchRow({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String subtitle,
    required bool value,
    required bool isDark,
    required Color labelClr,
    required Color mutedClr,
    required Color divider,
    required bool isLast,
    required ValueChanged<bool> onChanged,
  }) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: Row(
            children: [
              _iconPill(icon, iconColor),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: labelClr,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: mutedClr),
                    ),
                  ],
                ),
              ),
              Transform.scale(
                scale: 0.85,
                child: Switch(
                  value: value,
                  onChanged: onChanged,
                  activeThumbColor: CkColors.primary500,
                ),
              ),
            ],
          ),
        ),
        if (!isLast)
          Divider(height: 1, thickness: 0.5, indent: 16, color: divider),
      ],
    );
  }

  // ── Nav row ───────────────────────────────────────────────────────────────

  Widget _navRow({
    required IconData icon,
    required Color iconColor,
    required String label,
    required bool isDark,
    required Color labelClr,
    required Color mutedClr,
    required Color divider,
    required bool isLast,
    required VoidCallback onTap,
  }) {
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                _iconPill(icon, iconColor),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: labelClr,
                    ),
                  ),
                ),
                Icon(HugeIcons.strokeRoundedArrowRight01, size: 20, color: mutedClr),
              ],
            ),
          ),
        ),
        if (!isLast)
          Divider(height: 1, thickness: 0.5, indent: 16, color: divider),
      ],
    );
  }

  // ── Info row (no tap) ─────────────────────────────────────────────────────

  Widget _infoRow({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
    required bool isDark,
    required Color labelClr,
    required Color mutedClr,
    required bool isLast,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          _iconPill(icon, iconColor),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: labelClr,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14,
              color: mutedClr,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  // ── Delete account dialog ─────────────────────────────────────────────────

  void _confirmDeleteAccount(BuildContext context, Map<String, dynamic> t) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          t['settings_delete_account'] ?? 'Delete Account',
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.bold),
        ),
        content: Text(
          t['settings_delete_account_confirm'] ??
              'This action is permanent and cannot be undone. All your data will be deleted.',
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t['wallet_cancel'] ?? 'Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: CkColors.error500,
              foregroundColor: CkColors.neutral0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(t['settings_delete_confirm_btn'] ?? 'Delete'),
          ),
        ],
      ),
    );
  }
}

// ── Theme Segment Control ─────────────────────────────────────────────────────

class _ThemeSegment extends StatelessWidget {
  final ThemeMode current;
  final bool isDark;
  final Color border;
  final List<String> labels;
  final ValueChanged<ThemeMode> onSelect;

  const _ThemeSegment({
    required this.current,
    required this.isDark,
    required this.border,
    required this.labels,
    required this.onSelect,
  });

  static const _modes = [ThemeMode.light, ThemeMode.dark, ThemeMode.system];
  static const _icons = [
    HugeIcons.strokeRoundedSun01,
    HugeIcons.strokeRoundedMoon01,
    HugeIcons.strokeRoundedSettings01,
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.05)
            : CkColors.neutral1000.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Row(
        children: List.generate(3, (i) {
          final isSelected = current == _modes[i];
          return Expanded(
            child: GestureDetector(
              onTap: () => onSelect(_modes[i]),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: isSelected
                      ? CkColors.primary500
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(11),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: CkColors.primary500.withValues(alpha: 0.35),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      _icons[i],
                      size: 14,
                      color: isSelected
                          ? CkColors.neutral0
                          : isDark
                          ? CkColors.neutral0.withValues(alpha: 0.45)
                          : CkColors.neutral1000.withValues(alpha: 0.4),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      labels[i],
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 12,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: isSelected
                            ? CkColors.neutral0
                            : isDark
                            ? CkColors.neutral0.withValues(alpha: 0.45)
                            : CkColors.neutral1000.withValues(alpha: 0.4),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}
