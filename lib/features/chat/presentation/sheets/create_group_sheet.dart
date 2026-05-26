import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../features/auth/providers/accounts_provider.dart';
import '../providers/chat_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// WhatsApp-style group creation sheet:
///   1. Name the group
///   2. Pick contacts from your existing chats
///   3. Submit → creates `conversations` row with `is_group: true`,
///      generates an invite token, and copies the share link.
///
/// The actual fan-out of group messages to every member still requires
/// backend work (a `group_members` table + send-message logic that fans out
/// to all members instead of using `client2`). That migration lives at
/// `docs/migrations/20260424_group_chats.sql`.
class CreateGroupSheet extends ConsumerStatefulWidget {
  const CreateGroupSheet({super.key});

  @override
  ConsumerState<CreateGroupSheet> createState() => _CreateGroupSheetState();
}

class _CreateGroupSheetState extends ConsumerState<CreateGroupSheet> {
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  final Set<int> _selectedClientIds = {};
  bool _saving = false;

  // Inline error shown inside the sheet (SnackBars are covered by the sheet).
  String? _errorText;

  // Group image (optional). Picked locally first, uploaded on submit.
  Uint8List? _imageBytes;
  String? _imageExt;

  // After successful create — show the invite link with copy/share.
  String? _inviteLink;
  String? _createdGroupName;

  SupabaseClient get _supabase => Supabase.instance.client;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _errorText = 'Ponle un nombre al grupo');
      return;
    }
    // No required-member check — a creator-only group is valid; people
    // join later via the invite link. WhatsApp / Slack work the same way.
    final myClientId = ref.read(clientIdProvider);
    if (myClientId == null) {
      setState(() => _errorText = 'No se pudo identificar tu usuario');
      return;
    }

    setState(() {
      _saving = true;
      _errorText = null;
    });
    try {
      debugPrint('[CreateGroup] step 1: insert conversation '
          'name="$name" client1=$myClientId members=${_selectedClientIds.length}');

      // 1. Insert the conversation row marked as a group.
      // client1 / client2 are NOT NULL in the legacy schema — for groups we
      // store the creator in both, and the real membership lives in
      // `group_members`. See migration 20260424_group_chats.sql.
      final desc = _descCtrl.text.trim();
      final conv = await _supabase
          .from('conversations')
          .insert({
            'is_group': true,
            'group_name': name,
            if (desc.isNotEmpty) 'group_description': desc,
            'client1': myClientId,
            'client2': myClientId,
          })
          .select('id, invite_token')
          .single()
          .timeout(const Duration(seconds: 15), onTimeout: () {
        throw TimeoutException('La creación de la conversación tardó demasiado');
      });

      final convId = conv['id'] as int;
      final token = conv['invite_token']?.toString();
      debugPrint('[CreateGroup] step 1 done: convId=$convId token=$token');

      // 1b. Upload the group image (if user picked one) and patch the
      // conversation row with the public URL. Done here — after the
      // conversation row exists — so the storage path can include the
      // conversation id, and so the cleanup is straightforward if the
      // member-insert below fails.
      if (_imageBytes != null) {
        debugPrint('[CreateGroup] step 1b: upload group image');
        final url = await _uploadGroupImage(convId);
        if (url != null) {
          await _supabase
              .from('conversations')
              .update({'group_image': url})
              .eq('id', convId);
          debugPrint('[CreateGroup] step 1b done: group_image=$url');
        }
      }

      // 2a. Insert the CREATOR as admin first.
      // This must be a separate statement (not a batch with the member rows)
      // because the RLS INSERT policy for non-self rows requires the caller
      // to already be an admin of the conversation, and the admin row isn't
      // visible within the same INSERT statement.
      debugPrint('[CreateGroup] step 2a: insert admin row');
      await _supabase.from('group_members').insert({
        'conversation_id': convId,
        'client_id': myClientId,
        'role': 'admin',
      }).timeout(const Duration(seconds: 10), onTimeout: () {
        throw TimeoutException('La inserción del admin tardó demasiado');
      });
      debugPrint('[CreateGroup] step 2a done');

      // 2b. Insert the selected contacts as members.
      // Exclude the creator from the member list — they already went in as
      // admin in step 2a, and group_members has a unique (conv_id, client_id)
      // constraint that would reject a duplicate row.
      final memberIds = _selectedClientIds.where((id) => id != myClientId).toList();
      if (memberIds.isNotEmpty) {
        debugPrint('[CreateGroup] step 2b: insert ${memberIds.length} member rows (excluded self if selected)');
        final memberRows = memberIds.map((id) => {
          'conversation_id': convId,
          'client_id': id,
          'role': 'member',
        }).toList();
        await _supabase
            .from('group_members')
            .insert(memberRows)
            .timeout(const Duration(seconds: 15), onTimeout: () {
          throw TimeoutException('La inserción de los miembros tardó demasiado');
        });
        debugPrint('[CreateGroup] step 2b done');
      }

      if (!mounted) return;
      setState(() {
        _saving = false;
        _createdGroupName = name;
        _inviteLink = token == null
            ? null
            : 'https://connek.app/join/$token';
      });
      // Invalidate the chat list so the new group shows up immediately when
      // the user closes this sheet (instead of having to pull-to-refresh).
      ref.invalidate(chatProvider);
      debugPrint('[CreateGroup] success — link=$_inviteLink');
    } catch (e, st) {
      debugPrint('[CreateGroup] FAILED: $e\n$st');
      if (!mounted) return;
      // Translate the postgrest error into something useful to the user.
      final msg = e.toString();
      String friendly;
      if (msg.contains('group_members_client_id_fkey')) {
        friendly =
            'Uno de los contactos no es un usuario válido. Elige solo personas (no negocios).';
      } else if (msg.contains('group_members_conversation_id_client_id_key')) {
        friendly =
            'Seleccionaste un contacto duplicado. Revisa la lista e inténtalo de nuevo.';
      } else if (msg.contains('row-level security') || msg.contains('policy')) {
        friendly =
            'No tienes permiso para crear este grupo. Cierra sesión y vuelve a entrar.';
      } else if (msg.contains('TimeoutException')) {
        friendly =
            'La conexión tardó demasiado. Revisa tu internet e inténtalo de nuevo.';
      } else {
        friendly = msg.replaceFirst('Exception: ', '');
      }
      setState(() {
        _saving = false;
        _errorText = friendly;
      });
    }
  }

  Future<void> _pickImage() async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 80,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final ext = (picked.name.contains('.')
              ? picked.name.split('.').last
              : 'jpg')
          .toLowerCase();
      if (!mounted) return;
      setState(() {
        _imageBytes = bytes;
        _imageExt = ext;
      });
    } catch (e) {
      debugPrint('[CreateGroup] image pick failed: $e');
      if (mounted) {
        setState(() => _errorText = 'No se pudo cargar la imagen: $e');
      }
    }
  }

  /// Uploads `_imageBytes` to the `client` storage bucket under
  /// `groups/<convId>_<ts>.<ext>` and returns the public URL. Reuses the
  /// `client` bucket since there's no dedicated `groups` bucket and creating
  /// one requires extra setup.
  Future<String?> _uploadGroupImage(int convId) async {
    final bytes = _imageBytes;
    final ext = _imageExt ?? 'jpg';
    if (bytes == null) return null;
    try {
      final path = 'groups/${convId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      await _supabase.storage.from('client').uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: 'image/$ext', upsert: true),
          );
      return _supabase.storage.from('client').getPublicUrl(path);
    } catch (e) {
      debugPrint('[CreateGroup] image upload failed: $e');
      return null;
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _copyLink() async {
    if (_inviteLink == null) return;
    await Clipboard.setData(ClipboardData(text: _inviteLink!));
    _snack('Enlace copiado');
  }

  Future<void> _shareLink() async {
    if (_inviteLink == null) return;
    await SharePlus.instance.share(
      ShareParams(
        text: 'Únete al grupo "$_createdGroupName" en Connek: $_inviteLink',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final media = MediaQuery.of(context);
    final chatsAsync = ref.watch(chatProvider);

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.85),
        decoration: BoxDecoration(
          color: bg,
          borderRadius:
              const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: CkColors.neutral500.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Text(
                    _inviteLink == null ? 'Crear grupo' : 'Grupo creado',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    ),
                  ),
                  const Spacer(),
                  // Primary action: tap to create. Replaces the old big
                  // bottom button — feels lighter and lives next to the X.
                  if (_inviteLink == null)
                    IconButton(
                      tooltip: 'Crear grupo',
                      onPressed: _saving ? null : _create,
                      icon: _saving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: CkColors.info500,
                              ),
                            )
                          : const Icon(
                              HugeIcons.strokeRoundedCheckmarkCircle01,
                              color: CkColors.info500,
                            ),
                    ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    color: isDark ? CkColors.white70 : CkColors.black54,
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _inviteLink != null
                  ? _buildSuccessView(isDark)
                  : _buildFormView(isDark, chatsAsync),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFormView(bool isDark, AsyncValue<List<ChatConversation>> chatsAsync) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Group avatar picker — tap to choose an image. Optional; if
          // skipped, the group falls back to a tinted initial like 1:1 chats.
          Center(
            child: GestureDetector(
              onTap: _saving ? null : _pickImage,
              child: Stack(
                children: [
                  Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: CkColors.info500.withValues(alpha: 0.15),
                      border: Border.all(
                        color: CkColors.info500.withValues(alpha: 0.4),
                        width: 1.5,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: _imageBytes != null
                        ? Image.memory(_imageBytes!, fit: BoxFit.cover)
                        : Icon(
                            HugeIcons.strokeRoundedUserGroup,
                            size: 36,
                            color: CkColors.info500.withValues(alpha: 0.8),
                          ),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: CkColors.info500,
                        border: Border.all(
                          color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
                          width: 2,
                        ),
                      ),
                      child: const Icon(
                        Icons.camera_alt_rounded,
                        size: 16,
                        color: CkColors.neutral0,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_imageBytes != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: TextButton(
                  onPressed: _saving
                      ? null
                      : () => setState(() {
                            _imageBytes = null;
                            _imageExt = null;
                          }),
                  child: Text(
                    'Quitar imagen',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 16),
          TextField(
            controller: _nameCtrl,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
            ),
            decoration: InputDecoration(
              labelText: 'Nombre del grupo',
              hintText: 'Ej: Equipo de marketing',
              prefixIcon: const Icon(HugeIcons.strokeRoundedUserGroup),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _descCtrl,
            maxLines: 2,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
            ),
            decoration: InputDecoration(
              labelText: 'Descripción (opcional)',
              hintText: '¿De qué trata el grupo?',
              prefixIcon: const Icon(Icons.description_outlined),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Agregar miembros',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: isDark ? CkColors.white70 : CkColors.black87,
            ),
          ),
          const SizedBox(height: 8),
          // Search bar — filters the candidate list as the user types.
          Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.06)
                  : CkColors.neutral100,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(HugeIcons.strokeRoundedSearch01,
                    size: 16, color: CkColors.neutral500),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (v) =>
                        setState(() => _searchQuery = v.trim().toLowerCase()),
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 13,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                      border: InputBorder.none,
                      hintText: 'Buscar contacto',
                      hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 13,
                        color: CkColors.neutral500,
                      ),
                    ),
                  ),
                ),
                if (_searchQuery.isNotEmpty)
                  GestureDetector(
                    onTap: () {
                      _searchCtrl.clear();
                      setState(() => _searchQuery = '');
                    },
                    child: Icon(Icons.close_rounded,
                        size: 16, color: CkColors.neutral500),
                  ),
              ],
            ),
          ),
          if (_selectedClientIds.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '${_selectedClientIds.length} seleccionado(s)',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 12,
                  color: CkColors.info500,
                ),
              ),
            ),
          const SizedBox(height: 8),
          chatsAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Error cargando contactos: $e',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.error500)),
            ),
            data: (chats) {
              final myClientId = ref.read(clientIdProvider);
              // Only individual chats with a real `client_id` can be added to
              // a group — businesses don't have a `client.id` FK target, so
              // including them would violate group_members_client_id_fkey.
              // Also exclude the current user (no self-add) and dedupe by
              // client_id so the same person doesn't appear twice (the chat
              // list can have two rows for the same partner — e.g. personal
              // and business-context conversations).
              // For business contacts the backend returns the OWNER's client.id
              // in `contact['client_id']`, so adding a business actually adds
              // the owner (who is a real `client` row → satisfies the FK on
              // group_members). The dedupe by client_id below means if you
              // also have a personal chat with the same owner, only one row
              // appears in the list.
              final seen = <int>{};
              final candidates = <ChatConversation>[];
              final rejected = <String>[];
              for (final c in chats) {
                if (c.isGroup) {
                  rejected.add('${c.displayName} (es grupo)');
                  continue;
                }
                final clientId = (c.contact['client_id'] as num?)?.toInt() ?? c.contactId;
                if (clientId <= 0) {
                  rejected.add('${c.displayName} (sin client_id)');
                  continue;
                }
                if (clientId == myClientId) {
                  rejected.add('${c.displayName} (eres tú)');
                  continue;
                }
                if (seen.contains(clientId)) {
                  rejected.add('${c.displayName} (duplicado de $clientId)');
                  continue;
                }
                // Apply search filter (case-insensitive contains on name).
                if (_searchQuery.isNotEmpty &&
                    !c.displayName.toLowerCase().contains(_searchQuery)) {
                  continue;
                }
                seen.add(clientId);
                candidates.add(c);
              }
              debugPrint('[CreateGroup] chats=${chats.length} '
                  'candidates=${candidates.length} rejected=${rejected.length}');
              for (final r in rejected) {
                debugPrint('[CreateGroup]   skip: $r');
              }
              if (candidates.isEmpty) {
                // Two distinct empty states: search returned nothing vs. the
                // user genuinely has no contactable individuals.
                if (_searchQuery.isNotEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(HugeIcons.strokeRoundedSearch01,
                              size: 32, color: CkColors.neutral500),
                          const SizedBox(height: 8),
                          Text(
                            'No se encontró este contacto',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 14,
                              color: isDark ? CkColors.white70 : CkColors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                return Container(
                  margin: const EdgeInsets.symmetric(vertical: 8),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: CkColors.info500.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: CkColors.info500.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.info_outline,
                              color: CkColors.info500, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'No hay contactos personales para invitar',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontWeight: FontWeight.w600,
                                color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Tus chats actuales son con negocios — no se pueden '
                        'agregar como miembros. Crea el grupo de todos modos: '
                        'al final obtienes un enlace de invitación que puedes '
                        'compartir con cualquier persona por WhatsApp, email '
                        'o donde quieras.',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 13,
                          color: isDark ? CkColors.white70 : CkColors.black54,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                );
              }
              return Column(
                children: candidates.map((c) {
                  final id = (c.contact['client_id'] as num?)?.toInt() ?? c.contactId;
                  final selected = _selectedClientIds.contains(id);
                  final img = c.displayImage;
                  final hasImg = img != null && img.startsWith('http');
                  return CheckboxListTile(
                    value: selected,
                    onChanged: (v) => setState(() {
                      if (v == true) {
                        _selectedClientIds.add(id);
                      } else {
                        _selectedClientIds.remove(id);
                      }
                    }),
                    secondary: CircleAvatar(
                      radius: 20,
                      backgroundColor: CkBnk.bnk2,
                      backgroundImage:
                          hasImg ? CachedNetworkImageProvider(img) : null,
                      child: !hasImg
                          ? Text(
                              c.displayName.isNotEmpty
                                  ? c.displayName[0].toUpperCase()
                                  : '?',
                              style: const TextStyle(color: CkColors.neutral0),
                            )
                          : null,
                    ),
                    title: Text(
                      c.displayName,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    subtitle: c.isBusiness
                        ? Text(
                            'Negocio · se invita al dueño',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 11,
                              color: CkColors.info500,
                            ),
                          )
                        : null,
                    activeColor: CkColors.info500,
                    controlAffinity: ListTileControlAffinity.trailing,
                    contentPadding: EdgeInsets.zero,
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: 16),
          if (_errorText != null)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: CkColors.error500.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: CkColors.error500.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline,
                      color: Colors.redAccent, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _errorText!,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 13,
                        color: Colors.redAccent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          // Bottom action button removed — the create action lives in the
          // header next to the close button (lighter UI, less crowding).
        ],
      ),
    );
  }

  Widget _buildSuccessView(bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: CkColors.info500.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: CkColors.info500.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.check_circle,
                  color: CkColors.success500,
                  size: 24,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Grupo "$_createdGroupName" creado.',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Comparte este enlace para que otras personas se unan',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 13,
              color: isDark ? CkColors.white70 : CkColors.black54,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            decoration: BoxDecoration(
              color: isDark ? CkColors.white10 : CkColors.neutral100,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _inviteLink ?? '',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.copy, size: 18),
                  color: CkColors.info500,
                  tooltip: 'Copiar',
                  onPressed: _copyLink,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _copyLink,
                  icon: const Icon(Icons.copy, size: 16),
                  label: const Text('Copiar'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _shareLink,
                  icon: const Icon(Icons.share, size: 16),
                  label: const Text('Compartir'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: CkColors.info500,
                    foregroundColor: CkColors.neutral0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text(
            'Nota: el envío de mensajes al grupo se habilita una vez '
            'que el backend incluya el fan-out a los miembros.',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 11,
              color: CkColors.neutral500,
              fontStyle: FontStyle.italic,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
