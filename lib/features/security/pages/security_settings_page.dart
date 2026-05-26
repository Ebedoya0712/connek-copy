import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/features/settings/providers/profile_provider.dart';
import '../models/user_session.dart';
import '../services/security_service.dart';
import '../widgets/two_factor_dialog.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class SecuritySettingsPage extends ConsumerStatefulWidget {
  const SecuritySettingsPage({super.key});

  @override
  ConsumerState<SecuritySettingsPage> createState() =>
      _SecuritySettingsPageState();
}

class _SecuritySettingsPageState extends ConsumerState<SecuritySettingsPage> {
  bool _toggling2fa = false;

  Future<void> _toggle2FA(bool newValue) async {
    if (_toggling2fa) return;
    setState(() => _toggling2fa = true);

    final svc = ref.read(securityServiceProvider);

    // Si ESTÁ activando 2FA, requerimos verificar el correo primero (security)
    if (newValue) {
      final verified = await TwoFactorDialog.show(
        context,
        title: 'Activar verificación 2 pasos',
        description:
            'Para activar esta función, primero verificaremos tu correo electrónico. Te enviaremos un código.',
      );
      if (!verified) {
        if (mounted) setState(() => _toggling2fa = false);
        return;
      }
    } else {
      // Desactivar también requiere reverificar identidad
      final verified = await TwoFactorDialog.show(
        context,
        title: 'Desactivar verificación 2 pasos',
        description:
            'Por seguridad, verifica tu identidad antes de desactivar esta protección.',
      );
      if (!verified) {
        if (mounted) setState(() => _toggling2fa = false);
        return;
      }
    }

    final ok = await svc.setTwoFactorEnabled(newValue);
    if (!mounted) return;
    setState(() => _toggling2fa = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? (newValue ? '2FA activado' : '2FA desactivado')
              : 'No se pudo cambiar 2FA',
        ),
        backgroundColor: ok ? CkColors.success500 : CkColors.error500,
      ),
    );
  }

  Future<void> _revokeSession(UserSession s) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Cerrar sesión',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
          ),
        ),
        content: Text(
          'Se cerrará la sesión en ${s.deviceName ?? "este dispositivo"}.',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 14,
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.75)
                : CkColors.neutral1000.withValues(alpha: 0.7),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: CkColors.error500,
              foregroundColor: CkColors.neutral0,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cerrar sesión'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    final svc = ref.read(securityServiceProvider);
    final success = await svc.revokeSession(s.id);
    if (!mounted) return;
    if (success) {
      ref.invalidate(userSessionsProvider);
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(success ? 'Sesión cerrada' : 'No se pudo cerrar'),
        backgroundColor: success ? CkColors.success500 : CkColors.error500,
      ),
    );
  }

  Future<void> _revokeAllOthers() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Cerrar todas las demás sesiones',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
          ),
        ),
        content: Text(
          'Se cerrará la sesión en todos los demás dispositivos. Tu sesión actual seguirá activa.',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 14,
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.75)
                : CkColors.neutral1000.withValues(alpha: 0.7),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: CkColors.error500,
              foregroundColor: CkColors.neutral0,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cerrar todo'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    final svc = ref.read(securityServiceProvider);
    final success = await svc.revokeAllOtherSessions();
    if (!mounted) return;
    if (success) {
      ref.invalidate(userSessionsProvider);
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(success
            ? 'Sesiones cerradas'
            : 'No se pudieron cerrar las sesiones'),
        backgroundColor: success ? CkColors.success500 : CkColors.error500,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final profile = ref.watch(profileProvider).value;
    final sessionsAsync = ref.watch(userSessionsProvider);

    final twoFactorEnabled = profile?.twoFactorEnabled ?? false;

    final topPad = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral50,
      // Sin AppBar y sin navbar — pantalla completa con back flotante
      body: Stack(
        children: [
          ListView(
            padding: EdgeInsets.fromLTRB(16, topPad + 70, 16, 32),
            children: [
              // Header inline en lugar de AppBar
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 18),
                child: Text(
                  'Seguridad',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                  ),
                ),
              ),
            // ── 2FA section ─────────────────────────────────────────────────
            _SectionHeader(label: 'Verificación en 2 pasos', isDark: isDark),
            const SizedBox(height: 10),
            _Card(
              isDark: isDark,
              child: SwitchListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                value: twoFactorEnabled,
                onChanged: _toggling2fa ? null : _toggle2FA,
                activeThumbColor: CkColors.primary500,
                title: Row(
                  children: [
                    const Icon(
                      HugeIcons.strokeRoundedShield01,
                      size: 20,
                      color: CkColors.primary500,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Código por correo',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                      ),
                    ),
                  ],
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 6, left: 30),
                  child: Text(
                    'Te pediremos un código enviado a tu correo cada vez que inicies sesión desde un dispositivo nuevo.',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12.5,
                      height: 1.4,
                      color: isDark
                          ? CkColors.neutral0.withValues(alpha: 0.55)
                          : CkColors.neutral1000.withValues(alpha: 0.55),
                    ),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 28),

            // ── Sesiones activas ────────────────────────────────────────────
            Row(
              children: [
                Expanded(
                  child: _SectionHeader(
                    label: 'Sesiones activas',
                    isDark: isDark,
                  ),
                ),
                TextButton.icon(
                  onPressed: _revokeAllOthers,
                  icon: const Icon(
                    HugeIcons.strokeRoundedLogout02,
                    size: 14,
                    color: CkColors.error500,
                  ),
                  label: Text(
                    'Cerrar todas',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: CkColors.error500,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            sessionsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'Error al cargar sesiones',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color:
                        isDark ? CkColors.white60 : CkColors.black54,
                    fontSize: 13,
                  ),
                ),
              ),
              data: (sessions) {
                final active = sessions.where((s) => s.isActive).toList()
                  ..sort((a, b) {
                    if (a.isCurrent != b.isCurrent) {
                      return a.isCurrent ? -1 : 1;
                    }
                    return (b.lastActiveAt ?? b.createdAt)
                        .compareTo(a.lastActiveAt ?? a.createdAt);
                  });
                final history = sessions.where((s) => !s.isActive).toList()
                  ..sort((a, b) =>
                      (b.revokedAt ?? b.createdAt)
                          .compareTo(a.revokedAt ?? a.createdAt));

                if (active.isEmpty && history.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'Sin sesiones registradas',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: isDark ? CkColors.white60 : CkColors.black54,
                        fontSize: 13,
                      ),
                    ),
                  );
                }

                return Column(
                  children: [
                    ...active.map((s) => _SessionCard(
                          session: s,
                          isDark: isDark,
                          onRevoke: s.isCurrent ? null : () => _revokeSession(s),
                        )),
                    if (history.isNotEmpty) ...[
                      const SizedBox(height: 28),
                      _SectionHeader(label: 'Historial', isDark: isDark),
                      const SizedBox(height: 10),
                      ...history.take(20).map((s) => _SessionCard(
                            session: s,
                            isDark: isDark,
                            onRevoke: null,
                          )),
                    ],
                  ],
                );
              },
            ),
          ],
        ),

          // Floating back button
          Positioned(
            top: topPad + 12,
            left: 16,
            child: GestureDetector(
              onTap: () => Navigator.maybePop(context),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: isDark
                      ? CkColors.white10
                      : CkColors.neutral1000.withValues(alpha: 0.06),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDark
                        ? CkColors.white10
                        : CkColors.neutral1000.withValues(alpha: 0.05),
                    width: 0.8,
                  ),
                ),
                child: Icon(
                  HugeIcons.strokeRoundedArrowLeft01,
                  size: 18,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String label;
  final bool isDark;
  const _SectionHeader({required this.label, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [CkColors.primary500, CkColors.primary700],
            ),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
          ),
        ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  final bool isDark;
  const _Card({required this.child, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.04)
            : CkColors.neutral0,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.06)
              : CkColors.neutral1000.withValues(alpha: 0.05),
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: CkColors.neutral1000.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: child,
    );
  }
}

class _SessionCard extends StatelessWidget {
  final UserSession session;
  final bool isDark;
  final VoidCallback? onRevoke;

  const _SessionCard({
    required this.session,
    required this.isDark,
    this.onRevoke,
  });

  IconData _deviceIcon() {
    switch (session.deviceType) {
      case 'ios':
      case 'android':
        return HugeIcons.strokeRoundedSmartPhone01;
      case 'web':
        return HugeIcons.strokeRoundedGlobe;
      case 'desktop':
      case 'macos':
      case 'windows':
      case 'linux':
        return HugeIcons.strokeRoundedComputer;
      default:
        return HugeIcons.strokeRoundedDeviceAccess;
    }
  }

  String _formatDate(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'ahora';
    if (diff.inMinutes < 60) return 'hace ${diff.inMinutes}m';
    if (diff.inHours < 24) return 'hace ${diff.inHours}h';
    if (diff.inDays < 30) return 'hace ${diff.inDays}d';
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final lastActive = session.lastActiveAt ?? session.createdAt;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? CkColors.neutral0.withValues(alpha: 0.04) : CkColors.neutral0,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: session.isCurrent
              ? CkColors.primary500.withValues(alpha: 0.3)
              : isDark
                  ? CkColors.neutral0.withValues(alpha: 0.06)
                  : CkColors.neutral1000.withValues(alpha: 0.05),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: session.isCurrent
                  ? CkColors.primary500.withValues(alpha: 0.12)
                  : isDark
                      ? CkColors.neutral0.withValues(alpha: 0.06)
                      : CkColors.neutral1000.withValues(alpha: 0.05),
              shape: BoxShape.circle,
            ),
            child: Icon(
              _deviceIcon(),
              size: 20,
              color: session.isCurrent
                  ? CkColors.primary500
                  : isDark
                      ? CkColors.neutral0.withValues(alpha: 0.6)
                      : CkColors.neutral1000.withValues(alpha: 0.55),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        session.deviceName ?? 'Dispositivo desconocido',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                        ),
                      ),
                    ),
                    if (session.isCurrent) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: CkColors.success500.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Esta sesión',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: CkColors.success500,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    if (session.location != null) session.location!,
                    if (session.ip != null) session.ip!,
                  ].join(' · '),
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 11.5,
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.5)
                        : CkColors.neutral1000.withValues(alpha: 0.5),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  session.isActive
                      ? 'Activo · ${_formatDate(lastActive)}'
                      : 'Cerrada · ${_formatDate(session.revokedAt ?? session.createdAt)}',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 11,
                    color: session.isActive
                        ? CkColors.success500
                        : (isDark
                            ? CkColors.neutral0.withValues(alpha: 0.4)
                            : CkColors.neutral1000.withValues(alpha: 0.4)),
                  ),
                ),
              ],
            ),
          ),
          if (onRevoke != null)
            IconButton(
              onPressed: onRevoke,
              icon: const Icon(
                HugeIcons.strokeRoundedLogout02,
                color: CkColors.error500,
                size: 18,
              ),
              tooltip: 'Cerrar esta sesión',
            ),
        ],
      ),
    );
  }
}
