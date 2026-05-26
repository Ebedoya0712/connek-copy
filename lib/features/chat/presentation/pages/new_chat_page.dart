import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:cached_network_image/cached_network_image.dart';

import '../providers/chat_provider.dart';
import '../../../../features/auth/providers/accounts_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class NewChatPage extends ConsumerStatefulWidget {
  final Object? extra;
  const NewChatPage({this.extra, super.key});

  @override
  ConsumerState<NewChatPage> createState() => _NewChatPageState();
}

class _NewChatPageState extends ConsumerState<NewChatPage> {
  final TextEditingController _searchController = TextEditingController();
  /// Full dataset loaded once from backend (all my contacts)
  List<Map<String, dynamic>> _allContacts = [];
  /// Filtered results shown in the list
  List<Map<String, dynamic>> _searchResults = [];
  bool _isLoading = false;
  String _activeFilter = 'all'; // 'all', 'clients', 'team'

  void _showSnackBar(String message) {
    if (!mounted) return;
    try {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      debugPrint('NewChatPage snack: $message');
    }
  }

  @override
  void initState() {
    super.initState();
    _loadAllContacts();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _handleExtraData();
    });
  }

  void _handleExtraData() {
    if (widget.extra is Map) {
      final data = widget.extra as Map;
      final businessId = data['businessId'];
      final businessName = data['businessName'] ?? 'Negocio';
      final initialMessage = data['initialMessage'];

      if (businessId != null) {
        // Construct a user map similar to what search results return
        final user = <String, dynamic>{
          'id': businessId is String ? int.tryParse(businessId) : businessId,
          'name': businessName,
          'is_business': true,
          'initialMessage': initialMessage,
        };

        if (user['id'] != null) {
          _startChat(user);
        }
      }
    }
  }

  /// Load contacts from the already-fetched chatProvider (backed by /messages/contacts).
  void _loadAllContacts() {
    final conversationsState = ref.read(chatProvider);
    final conversations = conversationsState.valueOrNull ?? [];

    final contacts = <Map<String, dynamic>>[];
    for (final conv in conversations) {
      final cId = conv.contactId;
      if (cId == 0) continue;
      contacts.add({
        'id': cId,
        'client_id': conv.contact['client_id'],
        'business_id': conv.contact['business_id'],
        'name': conv.displayName,
        'image': conv.displayImage,
        'is_business': conv.isBusiness,
        'tag': conv.isBusiness ? 'negocio' : 'contacto',
        'conversation_id': conv.id,
      });
    }

    setState(() {
      _allContacts = contacts;
    });
    _applyLocalFilter();
  }

  /// Instant local filter — no backend call, autocomplete feel
  void _applyLocalFilter() {
    final query = _searchController.text.trim().toLowerCase();

    setState(() {
      _searchResults = _allContacts.where((user) {
        // Filter by tab
        if (_activeFilter == 'clients') {
          final tag = user['tag'] as String? ?? '';
          // Show clients, leads, and general contacts (from conversations)
          if (tag != 'cliente' && tag != 'lead' && tag != 'contacto' && tag != 'negocio') return false;
        } else if (_activeFilter == 'team') {
          final tag = user['tag'] as String? ?? '';
          if (tag == 'cliente' || tag == 'lead' || tag == 'contacto' || tag == 'negocio') return false;
        }

        // Filter by search text
        if (query.isEmpty) return true;
        final name = (user['name'] as String? ?? '').toLowerCase();
        return name.contains(query);
      }).toList();
    });
  }

  void _performSearch(String query) {
    _applyLocalFilter();
  }

  void _startChat(Map<String, dynamic> user) async {
    setState(() => _isLoading = true);

    try {
      final accounts = ref.read(accountsProvider).valueOrNull;
      final myClientId = accounts?.clientId;
      final myBusinessId = accounts?.businessId;
      if (myClientId == null) {
        if (mounted) {
          setState(() => _isLoading = false);
          _showSnackBar('Error identifying user');
        }
        return;
      }

      // If user already has a conversation_id (from contacts list), go directly
      final existingConvId = user['conversation_id'] as int?;
      if (existingConvId != null && existingConvId > 0) {
        if (mounted) {
          setState(() => _isLoading = false);
          final route = '/chats/$existingConvId';
          if (widget.extra != null) {
            context.pushReplacement(route, extra: user['name']);
          } else {
            context.push(route, extra: user['name']);
          }
        }
        return;
      }

      // Create or find conversation via chatProvider util
      final targetClientId = (user['client_id'] as num?)?.toInt() ?? (user['id'] as num).toInt();
      final targetBusinessId = (user['business_id'] as num?)?.toInt();

      final conversationId = await ref.read(chatProvider.notifier).getOrCreateConversation(
        client1: myClientId,
        client2: targetClientId,
        business1: myBusinessId,
        business2: targetBusinessId,
      );

      // Send initial message if provided
      if (conversationId != null && user['initialMessage'] != null) {
        final String msg = user['initialMessage'];
        if (msg.trim().isNotEmpty) {
          await ref
              .read(chatProvider.notifier)
              .sendMessage(conversationId, msg.trim());
        }
      }

      if (mounted) {
        setState(() => _isLoading = false);
        if (conversationId != null) {
          ref.invalidate(chatProvider);
          final route = '/chats/$conversationId';
          if (widget.extra != null) {
            context.pushReplacement(route, extra: user['name']);
          } else {
            context.push(route, extra: user['name']);
          }
        } else {
          _showSnackBar('Failed to start chat');
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        _showSnackBar('Error: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final onBg = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final fieldFill = isDark ? CkBnk.bnk1 : CkColors.neutral100;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        title: Text('Nuevo Chat', style: TextStyle(fontFamily: 'GoogleSansFlex', color: onBg)),
        backgroundColor: bgColor,
        elevation: 0,
        iconTheme: IconThemeData(color: onBg),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            children: [
              // Search Bar
              TextField(
                controller: _searchController,
                style: TextStyle(color: onBg),
                decoration: InputDecoration(
                  hintText: 'Buscar en mi entorno...',
                  hintStyle: TextStyle(color: CkColors.neutral500),
                  prefixIcon: Icon(HugeIcons.strokeRoundedSearch01, color: CkColors.neutral500),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: Icon(Icons.clear, color: CkColors.neutral500),
                          onPressed: () {
                            _searchController.clear();
                            _applyLocalFilter();
                          },
                        )
                      : null,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  filled: true,
                  fillColor: fieldFill,
                ),
                onChanged: _performSearch,
              ),
              const SizedBox(height: 12),

              // Filters
              Row(
                children: [
                  _buildFilterChip('Todos', 'all'),
                  const SizedBox(width: 8),
                  _buildFilterChip('Clientes', 'clients'),
                  const SizedBox(width: 8),
                  _buildFilterChip('Equipo', 'team'),
                ],
              ),
              const SizedBox(height: 16),

              if (_isLoading) const LinearProgressIndicator(),

              Expanded(
                child: _searchResults.isEmpty && !_isLoading
                    ? Center(
                        child: Text(
                          _searchController.text.isEmpty
                              ? 'No hay contactos disponibles'
                              : 'Sin resultados para "${_searchController.text}"',
                          style: TextStyle(color: CkColors.neutral500),
                        ),
                      )
                    : ListView.builder(
                  itemCount: _searchResults.length,
                  itemBuilder: (context, index) {
                    final user = _searchResults[index];
                    return ListTile(
                      leading: Container(
                        width: 40,
                        height: 40,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.blueGrey,
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: user['image'] != null
                            ? CachedNetworkImage(
                                imageUrl: user['image'],
                                fit: BoxFit.cover,
                                placeholder: (context, url) => Center(
                                  child: Text(
                                    user['name'].isNotEmpty
                                        ? user['name'][0]
                                        : '?',
                                    style: const TextStyle(color: CkColors.neutral0),
                                  ),
                                ),
                                errorWidget: (context, url, error) => Center(
                                  child: Text(
                                    user['name'].isNotEmpty
                                        ? user['name'][0]
                                        : '?',
                                    style: const TextStyle(color: CkColors.neutral0),
                                  ),
                                ),
                              )
                            : Center(
                                child: Text(
                                  user['name'].isNotEmpty
                                      ? user['name'][0]
                                      : '?',
                                  style: const TextStyle(color: CkColors.neutral0),
                                ),
                              ),
                      ),
                      title: Text(
                        user['name'],
                        style: TextStyle(
                          color: isDark ? CkColors.neutral0 : CkColors.black87,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        _tagLabel(user['tag']),
                        style: TextStyle(
                          color: isDark ? CkColors.white54 : CkColors.neutral600,
                        ),
                      ),
                      onTap: () => _startChat(user),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _tagLabel(dynamic tag) {
    switch (tag) {
      case 'cliente':
        return 'Mi Cliente';
      case 'lead':
        return 'Mi Lead';
      case 'equipo':
        return 'Mi Equipo';
      case 'contacto':
        return 'Contacto';
      case 'negocio':
        return 'Negocio';
      default:
        if (tag is String && tag.isNotEmpty) {
          return tag[0].toUpperCase() + tag.substring(1);
        }
        return 'Contacto';
    }
  }

  Widget _buildFilterChip(String label, String value) {
    final isSelected = _activeFilter == value;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: () {
        setState(() => _activeFilter = value);
        _applyLocalFilter();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? CkColors.info500
              : (isDark ? CkBnk.bnk1 : CkColors.neutral200),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected
                ? CkColors.neutral0
                : (isDark ? CkColors.white70 : CkColors.black87),
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
