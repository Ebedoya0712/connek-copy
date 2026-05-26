import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/providers/accounts_provider.dart';
import '../chat/presentation/providers/chat_provider.dart';
import '../settings/providers/profile_provider.dart';
import 'employee_dashboard_tasks.dart';
import 'providers/employee_activity_provider.dart';
import 'providers/employee_session_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Vista del empleado: AppBar tappable + tareas a pantalla completa.
/// El header abre un sheet con opciones de configuración del perfil.
class EmployeePage extends ConsumerStatefulWidget {
  const EmployeePage({super.key});

  @override
  ConsumerState<EmployeePage> createState() => _EmployeePageState();
}

class _EmployeePageState extends ConsumerState<EmployeePage> {
  String? _overrideImageUrl;
  String? _overrideName;

  void _openOptionsSheet(BuildContext context, EmployeeSession session) {
    final clientPhoto = ref.read(profileProvider).valueOrNull?.photoId;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EmployeeOptionsSheet(
        session: session,
        currentImageUrl: _overrideImageUrl
            ?? session.employeeImageUrl
            ?? clientPhoto,
        currentName: _overrideName ?? session.employeeName,
        onPhotoUpdated: (url) {
          if (url != null && mounted) setState(() => _overrideImageUrl = url);
        },
        onNameUpdated: (name) {
          if (name != null && mounted) setState(() => _overrideName = name);
        },
        onExitEmployeeMode: () {
          ref.read(activeAccountProvider.notifier).selectClient();
          // Navegar directo a overview para saltar cualquier redirect
          // intermedio de /client.
          context.go('/client/overview');
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sessionAsync = ref.watch(employeeSessionProvider);
    final isDark = theme.brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral50;

    return sessionAsync.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(body: Center(child: Text('Error: $e'))),
      data: (session) {
        if (session == null) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('🔍', style: TextStyle(fontSize: 48)),
                    const SizedBox(height: 16),
                    Text('No se encontró tu perfil de empleado.',
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                        textAlign: TextAlign.center),
                    const SizedBox(height: 8),
                    Text('Pide a tu empleador que configure tu acceso en el módulo OPS.',
                        style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
                    const SizedBox(height: 24),
                    ElevatedButton.icon(
                      onPressed: () => context.go('/client'),
                      icon: const Icon(HugeIcons.strokeRoundedArrowLeft01),
                      label: const Text('Volver'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        // Fallback: foto empleado → foto cliente (ya cacheada) → iniciales
        final clientPhoto = ref.watch(profileProvider).valueOrNull?.photoId;
        final imageUrl = _overrideImageUrl
            ?? session.employeeImageUrl
            ?? clientPhoto;
        final displayName = _overrideName ?? session.employeeName;
        final initials = displayName.isNotEmpty
            ? displayName[0].toUpperCase()
            : '?';

        return Scaffold(
          backgroundColor: bg,
          appBar: AppBar(
            automaticallyImplyLeading: false,
            backgroundColor: bg,
            elevation: 0,
            surfaceTintColor: Colors.transparent,
            titleSpacing: 16,
            toolbarHeight: 96,
            title: Padding(
              padding: const EdgeInsets.only(top: 20),
              child: InkWell(
                onTap: () => _openOptionsSheet(context, session),
                borderRadius: BorderRadius.circular(40),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: Row(
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          // Avatar GRANDE: foto del negocio
                          CircleAvatar(
                            radius: 28,
                            backgroundImage: session.businessImageUrl != null
                                ? NetworkImage(session.businessImageUrl!)
                                : null,
                            backgroundColor:
                                theme.colorScheme.surfaceContainerHighest,
                            child: session.businessImageUrl == null
                                ? Icon(
                                    Icons.business,
                                    size: 28,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  )
                                : null,
                          ),
                          // Avatar CHIQUITO: mi foto en esquina inferior derecha
                          Positioned(
                            bottom: -2,
                            right: -2,
                            child: Container(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: bg, width: 2),
                              ),
                              child: CircleAvatar(
                                radius: 11,
                                backgroundColor:
                                    theme.colorScheme.primaryContainer,
                                backgroundImage: imageUrl != null
                                    ? NetworkImage(imageUrl)
                                    : null,
                                child: imageUrl == null
                                    ? Text(
                                        initials,
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: theme
                                              .colorScheme.onPrimaryContainer,
                                        ),
                                      )
                                    : null,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Eres empleado en',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              session.businessName != null &&
                                      session.businessName!.isNotEmpty
                                  ? session.businessName!
                                  : 'Negocio #${session.businessId}',
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                                fontSize: 18,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(top: 20),
                child: _HeaderIconButton(
                  icon: HugeIcons.strokeRoundedBubbleChat,
                  badgeCount: _unreadChatCount(ref),
                  onTap: () => context.push('/chats'),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 20, right: 4),
                child: _HeaderIconButton(
                  icon: HugeIcons.strokeRoundedNotification03,
                  // Solo contar actividad propia (bookings/tareas asignadas).
                  badgeCount: ref
                          .watch(employeeActivityProvider)
                          .valueOrNull
                          ?.where((it) => !it.isRead)
                          .length ??
                      0,
                  onTap: () => context.push('/notifications'),
                ),
              ),
            ],
          ),

          body: const EmployeeDashboardTasks(),
        );
      },
    );
  }

  int _unreadChatCount(WidgetRef ref) {
    final convs = ref.watch(chatProvider).valueOrNull ?? const [];
    var total = 0;
    for (final c in convs) {
      total += c.unreadCount;
    }
    return total;
  }
}

// ─── Botón circular de header con badge contador ─────────────────────────────

class _HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final int badgeCount;
  final VoidCallback onTap;

  const _HeaderIconButton({
    required this.icon,
    required this.onTap,
    this.badgeCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        IconButton(
          onPressed: onTap,
          icon: Icon(icon, size: 24, color: theme.colorScheme.onSurface),
          style: IconButton.styleFrom(
            backgroundColor:
                theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
            shape: const CircleBorder(),
            padding: const EdgeInsets.all(10),
          ),
        ),
        if (badgeCount > 0)
          Positioned(
            right: 2,
            top: 2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: CkColors.error500,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: theme.scaffoldBackgroundColor,
                  width: 1.5,
                ),
              ),
              constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
              child: Text(
                badgeCount > 99 ? '99+' : '$badgeCount',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: CkColors.neutral0,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// Sheet de opciones del empleado
// ════════════════════════════════════════════════════════════════════════════

class _EmployeeOptionsSheet extends StatefulWidget {
  final EmployeeSession session;
  final String? currentImageUrl;
  final String currentName;
  final void Function(String?) onPhotoUpdated;
  final void Function(String?) onNameUpdated;
  final VoidCallback onExitEmployeeMode;

  const _EmployeeOptionsSheet({
    required this.session,
    required this.currentName,
    required this.onPhotoUpdated,
    required this.onNameUpdated,
    required this.onExitEmployeeMode,
    this.currentImageUrl,
  });

  @override
  State<_EmployeeOptionsSheet> createState() => _EmployeeOptionsSheetState();
}

class _EmployeeOptionsSheetState extends State<_EmployeeOptionsSheet> {
  bool _notificationsEnabled = true;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk2 : CkColors.neutral0;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (_, scrollCtrl) => Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            // Drag handle
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 8),
              child: Container(
                width: 40, height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                controller: scrollCtrl,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  // Header con foto
                  Center(
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 36,
                          backgroundImage: widget.currentImageUrl != null
                              ? NetworkImage(widget.currentImageUrl!)
                              : null,
                          backgroundColor: theme.colorScheme.primaryContainer,
                          child: widget.currentImageUrl == null
                              ? Text(
                                  widget.currentName.isNotEmpty
                                      ? widget.currentName[0].toUpperCase()
                                      : '?',
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                    color: theme.colorScheme.onPrimaryContainer,
                                  ),
                                )
                              : null,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          widget.currentName,
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          Supabase.instance.client.auth.currentUser?.email ??
                              '',
                          style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  _SectionLabel('Mi cuenta'),
                  _OptionTile(
                    icon: HugeIcons.strokeRoundedCamera01,
                    title: 'Cambiar foto de perfil',
                    onTap: _editPhoto,
                  ),
                  _OptionTile(
                    icon: HugeIcons.strokeRoundedUserEdit01,
                    title: 'Editar mis datos',
                    subtitle: 'Nombre, teléfono, email',
                    onTap: _editProfile,
                  ),
                  _OptionTile(
                    icon: HugeIcons.strokeRoundedLockKey,
                    title: 'Cambiar contraseña',
                    onTap: _changePassword,
                  ),

                  const SizedBox(height: 8),
                  _SectionLabel('Preferencias'),
                  _SwitchTile(
                    icon: HugeIcons.strokeRoundedNotification03,
                    title: 'Notificaciones',
                    value: _notificationsEnabled,
                    onChanged: (v) {
                      setState(() => _notificationsEnabled = v);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(v
                              ? 'Notificaciones activadas'
                              : 'Notificaciones desactivadas'),
                          duration: const Duration(seconds: 1),
                        ),
                      );
                    },
                  ),

                  const SizedBox(height: 8),
                  _SectionLabel('Sesión'),
                  _OptionTile(
                    icon: HugeIcons.strokeRoundedExchange01,
                    title: 'Salir del modo empleado',
                    subtitle: 'Volver a tu cuenta personal',
                    iconColor: CkColors.info500,
                    onTap: () {
                      Navigator.pop(context);
                      widget.onExitEmployeeMode();
                    },
                  ),
                  _OptionTile(
                    icon: HugeIcons.strokeRoundedLogout01,
                    title: 'Cerrar sesión',
                    iconColor: CkColors.error500,
                    titleColor: CkColors.error500,
                    onTap: _signOut,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Acciones ──────────────────────────────────────────────────────────────

  Future<void> _editPhoto() async {
    final url = await showModalBottomSheet<String?>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _EditPhotoSheet(
        employeeId: widget.session.employeeId,
        currentImageUrl: widget.currentImageUrl,
        currentName: widget.currentName,
      ),
    );
    if (url != null) widget.onPhotoUpdated(url);
  }

  Future<void> _editProfile() async {
    final updatedName = await showModalBottomSheet<String?>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _EditDataSheet(
        employeeId: widget.session.employeeId,
        currentName: widget.currentName,
      ),
    );
    if (updatedName != null) widget.onNameUpdated(updatedName);
  }

  Future<void> _changePassword() async {
    final pwdCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Cambiar contraseña'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: pwdCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Nueva contraseña',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: confirmCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Confirmar contraseña',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Cambiar')),
        ],
      ),
    );

    if (ok != true) return;
    if (pwdCtrl.text.length < 6) {
      _snack('La contraseña debe tener al menos 6 caracteres', isError: true);
      return;
    }
    if (pwdCtrl.text != confirmCtrl.text) {
      _snack('Las contraseñas no coinciden', isError: true);
      return;
    }

    try {
      await Supabase.instance.client.auth
          .updateUser(UserAttributes(password: pwdCtrl.text));
      _snack('Contraseña actualizada');
    } catch (e) {
      _snack('Error: $e', isError: true);
    }
  }

  Future<void> _signOut() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Cerrar sesión'),
        content: const Text('¿Seguro que quieres cerrar sesión?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(
                  backgroundColor: CkColors.error500),
              child: const Text('Cerrar sesión')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Supabase.instance.client.auth.signOut();
      if (!mounted) return;
      Navigator.pop(context);
      // El router redirigirá automáticamente a /login.
    } catch (e) {
      _snack('Error: $e', isError: true);
    }
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? CkColors.error700 : null,
      ),
    );
  }
}

// ─── Tiles auxiliares ────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final String text;
  // ignore: unused_element_parameter
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? iconColor;
  final Color? titleColor;
  final VoidCallback onTap;

  const _OptionTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.iconColor,
    this.titleColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final tileColor = isDark ? CkBnk.bnk2 : CkColors.neutral100;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: tileColor,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 36, height: 36,
                  decoration: BoxDecoration(
                    color: (iconColor ?? theme.colorScheme.primary)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon,
                      size: 18,
                      color: iconColor ?? theme.colorScheme.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: titleColor ?? theme.colorScheme.onSurface,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(
                  HugeIcons.strokeRoundedArrowRight01,
                  size: 16,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SwitchTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SwitchTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final tileColor = isDark ? CkBnk.bnk2 : CkColors.neutral100;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: tileColor,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              Container(
                width: 36, height: 36,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: theme.colorScheme.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
              Switch(value: value, onChanged: onChanged),
            ],
          ),
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// Sheet: editar foto
// Devuelve la nueva URL via Navigator.pop, o null si se cancela.
// ════════════════════════════════════════════════════════════════════════════

class _EditPhotoSheet extends StatefulWidget {
  final int employeeId;
  final String? currentImageUrl;
  final String currentName;

  const _EditPhotoSheet({
    required this.employeeId,
    required this.currentName,
    this.currentImageUrl,
  });

  @override
  State<_EditPhotoSheet> createState() => _EditPhotoSheetState();
}

class _EditPhotoSheetState extends State<_EditPhotoSheet> {
  Uint8List? _bytes;
  String? _fileName;
  bool _loading = false;

  Future<void> _pick(ImageSource source) async {
    final picked = await ImagePicker().pickImage(
        source: source, maxWidth: 600, maxHeight: 600, imageQuality: 80);
    if (picked == null) return;
    final b = await picked.readAsBytes();
    setState(() {
      _bytes = b;
      _fileName = picked.name;
    });
  }

  void _showOptions() {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Tomar foto'),
              onTap: () {
                Navigator.pop(context);
                _pick(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Galería'),
              onTap: () {
                Navigator.pop(context);
                _pick(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (_bytes == null) {
      Navigator.pop(context);
      return;
    }
    setState(() => _loading = true);
    try {
      final db = Supabase.instance.client;
      final ext = _fileName?.split('.').last.toLowerCase() ?? 'jpg';
      final path =
          'employees/${widget.employeeId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      // Reusamos el bucket "client" (el bucket "employees" no existe en Storage).
      await db.storage.from('client').uploadBinary(path, _bytes!,
          fileOptions:
              FileOptions(contentType: 'image/$ext', upsert: true));
      final url = db.storage.from('client').getPublicUrl(path);
      await db
          .from('employees')
          .update({'image': url}).eq('id', widget.employeeId);
      if (!mounted) return;
      Navigator.pop(context, url);
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Foto actualizada.')));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: $e'), backgroundColor: CkColors.error700));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(
          left: 24,
          right: 24,
          top: 24,
          bottom: MediaQuery.of(context).viewInsets.bottom + 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            const Expanded(
                child: Text('Mi foto de perfil',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
            IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close)),
          ]),
          const SizedBox(height: 20),
          GestureDetector(
            onTap: _showOptions,
            child: Stack(children: [
              CircleAvatar(
                radius: 54,
                backgroundImage: _bytes != null
                    ? MemoryImage(_bytes!) as ImageProvider
                    : (widget.currentImageUrl != null
                        ? NetworkImage(widget.currentImageUrl!)
                        : null),
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                child: (_bytes == null && widget.currentImageUrl == null)
                    ? Text(
                        widget.currentName.isNotEmpty
                            ? widget.currentName[0].toUpperCase()
                            : '?',
                        style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurfaceVariant))
                    : null,
              ),
              Positioned(
                bottom: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                      color: theme.colorScheme.primary, shape: BoxShape.circle),
                  child: Icon(Icons.camera_alt_outlined,
                      size: 16, color: theme.colorScheme.onPrimary),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          Text('Toca para cambiar la foto',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _loading ? null : _save,
              child: _loading
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(_bytes != null ? 'Guardar foto' : 'Cerrar'),
            ),
          ),
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// Sheet: editar datos del empleado (nombre, teléfono, email)
// Devuelve el nuevo nombre via Navigator.pop, o null si no hubo cambios.
// ════════════════════════════════════════════════════════════════════════════

class _EditDataSheet extends StatefulWidget {
  final int employeeId;
  final String currentName;

  const _EditDataSheet({
    required this.employeeId,
    required this.currentName,
  });

  @override
  State<_EditDataSheet> createState() => _EditDataSheetState();
}

class _EditDataSheetState extends State<_EditDataSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _emailCtrl;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.currentName);
    _phoneCtrl = TextEditingController();
    _emailCtrl = TextEditingController();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final res = await Supabase.instance.client
          .from('employees')
          .select('name, phone, email')
          .eq('id', widget.employeeId)
          .maybeSingle();
      if (!mounted) return;
      setState(() {
        _nameCtrl.text = (res?['name'] as String?) ?? widget.currentName;
        _phoneCtrl.text = (res?['phone'] as String?) ?? '';
        _emailCtrl.text = (res?['email'] as String?) ?? '';
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El nombre no puede estar vacío')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await Supabase.instance.client.from('employees').update({
        'name': name,
        'phone': _phoneCtrl.text.trim(),
        'email': _emailCtrl.text.trim(),
      }).eq('id', widget.employeeId);
      if (!mounted) return;
      Navigator.pop(context, name);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Datos actualizados.')),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: CkColors.error700),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
          left: 24,
          right: 24,
          top: 24,
          bottom: MediaQuery.of(context).viewInsets.bottom + 32),
      child: _loading
          ? const SizedBox(
              height: 200,
              child: Center(child: CircularProgressIndicator()),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(children: [
                  const Expanded(
                      child: Text('Editar mis datos',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
                  IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close)),
                ]),
                const SizedBox(height: 16),
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nombre',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Teléfono',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Guardar cambios'),
                  ),
                ),
              ],
            ),
    );
  }
}
