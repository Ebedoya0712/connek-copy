import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';

import '../providers/chat_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class NewGroupChatPage extends ConsumerStatefulWidget {
  const NewGroupChatPage({super.key});

  @override
  ConsumerState<NewGroupChatPage> createState() => _NewGroupChatPageState();
}

class _NewGroupChatPageState extends ConsumerState<NewGroupChatPage> {
  final _nameController = TextEditingController();
  final _searchController = TextEditingController();
  String _searchText = '';
  final Set<int> _selectedIds = {};
  final Map<int, Map<String, dynamic>> _selectedUsers = {};
  bool _isCreating = false;

  @override
  void dispose() {
    _nameController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _createGroup() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Escribe un nombre para el grupo')),
      );
      return;
    }
    if (_selectedIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selecciona al menos un participante')),
      );
      return;
    }

    setState(() => _isCreating = true);
    try {
      final convId = await ref.read(chatProvider.notifier).createGroupConversation(
        groupName: name,
        memberClientIds: _selectedIds.toList(),
      );
      if (!mounted) return;
      if (convId != null) {
        Navigator.of(context).pop();
        context.push('/chats/$convId', extra: name);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error al crear el grupo')),
        );
      }
    } finally {
      if (mounted) setState(() => _isCreating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? CkBnk.bnk1 : CkColors.neutral0;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        elevation: 0,
        title: Text(
          'Nuevo Grupo',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontWeight: FontWeight.bold,
            fontSize: 20,
            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
          ),
        ),
        iconTheme: IconThemeData(
          color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
        ),
        actions: [
          TextButton(
            onPressed: _isCreating ? null : _createGroup,
            child: _isCreating
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    'Crear',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.info500,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Group name input
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: TextField(
              controller: _nameController,
              style: TextStyle(
                color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                fontSize: 16,
              ),
              decoration: InputDecoration(
                hintText: 'Nombre del grupo',
                hintStyle: TextStyle(color: CkColors.neutral500),
                prefixIcon: const Icon(HugeIcons.strokeRoundedUserGroup, color: CkColors.info500),
                filled: true,
                fillColor: isDark ? CkBnk.bnk1 : CkColors.neutral100,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Selected members chips
          if (_selectedUsers.isNotEmpty) ...[
            SizedBox(
              height: 56,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: _selectedUsers.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (ctx, i) {
                  final entry = _selectedUsers.entries.elementAt(i);
                  final user = entry.value;
                  return Chip(
                    avatar: CircleAvatar(
                      backgroundImage: user['image'] != null
                          ? CachedNetworkImageProvider(user['image'])
                          : null,
                      backgroundColor: CkColors.info500,
                      child: user['image'] == null
                          ? Text(
                              (user['name'] as String).isNotEmpty
                                  ? (user['name'] as String)[0].toUpperCase()
                                  : 'U',
                              style: const TextStyle(
                                color: CkColors.neutral0,
                                fontSize: 12,
                              ),
                            )
                          : null,
                    ),
                    label: Text(
                      (user['name'] as String).split(' ').first,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13),
                    ),
                    deleteIcon: const Icon(HugeIcons.strokeRoundedCancel01, size: 16),
                    onDeleted: () {
                      setState(() {
                        _selectedIds.remove(entry.key);
                        _selectedUsers.remove(entry.key);
                      });
                    },
                    backgroundColor: isDark ? CkBnk.bnk1
                        : CkColors.neutral200,
                    labelStyle: TextStyle(
                      color: isDark ? CkColors.neutral0 : CkColors.black87,
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
          ],
          // Search bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: TextField(
              controller: _searchController,
              style: TextStyle(
                color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
              ),
              onChanged: (v) => setState(() => _searchText = v),
              decoration: InputDecoration(
                hintText: 'Buscar contactos...',
                hintStyle: TextStyle(color: CkColors.neutral500),
                prefixIcon: Icon(HugeIcons.strokeRoundedSearch01, color: CkColors.neutral500),
                filled: true,
                fillColor: isDark ? CkBnk.bnk1 : CkColors.neutral100,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${_selectedIds.length} participante(s) seleccionado(s)',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 12,
                  color: CkColors.neutral500,
                ),
              ),
            ),
          ),
          // Contact list
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: ref.read(chatProvider.notifier).searchUsers(
                _searchText.isEmpty ? ' ' : _searchText,
                filter: 'client',
              ),
              builder: (ctx, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final users = snap.data ?? [];
                if (users.isEmpty) {
                  return Center(
                    child: Text(
                      'No se encontraron contactos',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500),
                    ),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  itemCount: users.length,
                  itemBuilder: (ctx2, idx) {
                    final user = users[idx];
                    final id = user['id'] as int;
                    final name = user['name'] as String? ?? 'Unknown';
                    final image = user['image'] as String?;
                    final isSelected = _selectedIds.contains(id);

                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      leading: CircleAvatar(
                        radius: 24,
                        backgroundColor:
                            isSelected ? CkColors.info500 : CkColors.neutral700,
                        backgroundImage: image != null && !isSelected
                            ? CachedNetworkImageProvider(image)
                            : null,
                        child: isSelected
                            ? const Icon(HugeIcons.strokeRoundedCheckmarkCircle01, color: CkColors.neutral0)
                            : (image == null
                                ? Text(
                                    name.isNotEmpty ? name[0].toUpperCase() : 'U',
                                    style: const TextStyle(
                                      color: CkColors.neutral0,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  )
                                : null),
                      ),
                      title: Text(
                        name,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                        ),
                      ),
                      trailing: isSelected
                          ? const Icon(
                              HugeIcons.strokeRoundedCheckmarkCircle01,
                              color: CkColors.info500,
                            )
                          : Icon(
                              HugeIcons.strokeRoundedCircle,
                              color: CkColors.neutral400,
                            ),
                      onTap: () {
                        setState(() {
                          if (isSelected) {
                            _selectedIds.remove(id);
                            _selectedUsers.remove(id);
                          } else {
                            _selectedIds.add(id);
                            _selectedUsers[id] = user;
                          }
                        });
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
