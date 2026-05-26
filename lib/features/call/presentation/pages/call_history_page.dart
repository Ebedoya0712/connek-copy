import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/core/ui/ui.dart';
import '../../../../features/auth/providers/accounts_provider.dart';
import '../../../../features/auth/providers/user_mode_provider.dart';
import '../../../../core/network/api_client.dart';
import '../../../chat/presentation/providers/chat_provider.dart';
import '../../../settings/providers/profile_provider.dart';
import '../../services/call_history_service.dart';
import '../providers/active_call_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

final callHistoryProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, ({int userId, String userType})>((
      ref,
      p,
    ) async {
      final service = ref.read(callHistoryServiceProvider);
      return service.getHistory(userId: p.userId, userType: p.userType);
    });

/// Upcoming calls scheduled by the given creator (client id). Sorted ascending
/// by start_time so the next appointment is at the top of the list.
final scheduledCallsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, int>((ref, creatorId) async {
  try {
    final res = await Supabase.instance.client
        .from('scheduled_calls')
        .select(
          'id, creator_id, contact_id, title, description, '
          'start_time, end_time, is_video, reminder_minutes',
        )
        .eq('creator_id', creatorId)
        .gte('start_time', DateTime.now().toUtc().toIso8601String())
        .order('start_time', ascending: true)
        .limit(20);
    final raw = (res as List)
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    // Fetch contact details explicitly to avoid relying solely on the chat cache
    final contactIds = raw.map((e) => e['contact_id'] as int?).where((id) => id != null).toSet();
    if (contactIds.isNotEmpty) {
      final clientsRes = await Supabase.instance.client
          .from('client')
          .select('id, first_name, last_name, photo_id')
          .filter('id', 'in', '(${contactIds.join(',')})');
          
      final clientsMap = { for (var e in clientsRes) e['id']: e };
      
      for (var row in raw) {
        final cid = row['contact_id'] as int?;
        if (cid != null && clientsMap.containsKey(cid)) {
          row['client_info'] = clientsMap[cid];
        }
      }
    }
    
    return raw;
  } catch (e) {
    debugPrint('Scheduled Calls Fetch Error: $e');
    return const [];
  }
});

class CallHistoryPage extends ConsumerStatefulWidget {
  final bool isEmbedded;
  const CallHistoryPage({super.key, this.isEmbedded = false});

  @override
  ConsumerState<CallHistoryPage> createState() => _CallHistoryPageState();
}

class _CallHistoryPageState extends ConsumerState<CallHistoryPage> {
  @override
  void initState() {
    super.initState();
    // When any call ends, invalidate the history & scheduled lists so the
    // row for the just-ended call appears without the user having to
    // pull-to-refresh.
    callHistoryRefreshTick.addListener(_refreshAfterCall);
  }

  @override
  void dispose() {
    callHistoryRefreshTick.removeListener(_refreshAfterCall);
    super.dispose();
  }

  void _refreshAfterCall() {
    if (!mounted) return;
    // Invalidating the families wipes every (userId, userType) cached entry,
    // so the next ref.watch triggers a fresh fetch.
    ref.invalidate(callHistoryProvider);
    ref.invalidate(scheduledCallsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(profileProvider);
    final isBusinessMode = ref.watch(userModeProvider);
    final activeBusiness = ref.watch(activeBusinessProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? CkBnk.bnk1 : CkColors.neutral0;

    final content = profileAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, s) => Center(child: Text('Error: $e')),
      data: (profile) {
        final clientId = profile?.id;
        final businessId = activeBusiness?.id;
        final userId = (isBusinessMode && businessId != null)
            ? businessId
            : (clientId ?? 0);
        final userType = (isBusinessMode && businessId != null)
            ? 'business'
            : 'client';
        if (userId == 0) {
          return const Center(
            child: Text('No se pudo identificar el usuario'),
          );
        }
        final historyAsync = ref.watch(
          callHistoryProvider((userId: userId, userType: userType)),
        );
        return historyAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, s) => Center(child: Text('Error: $e')),
          data: (items) {
            if (items.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: DsEmptyState.withIcon(
                    icon: HugeIcons.strokeRoundedCall,
                    text: 'Sin llamadas todavía',
                  ),
                ),
              );
            }
                return RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(callHistoryProvider(
                      (userId: userId, userType: userType),
                    ));
                    if (clientId != null) {
                      ref.invalidate(scheduledCallsProvider(clientId));
                    }
                    await ref.read(callHistoryProvider(
                      (userId: userId, userType: userType),
                    ).future);
                  },
                  child: CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(
                        child: _QuickActionsBar(isDark: isDark),
                      ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding:
                              const EdgeInsets.fromLTRB(16, 20, 16, 8),
                          child: Text(
                            'Historial',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.4,
                              color: isDark
                                  ? CkColors.white70
                                  : CkColors.black54,
                            ),
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: _CallHistoryList(
                          items: items,
                          currentUserId: userId,
                          isDark: isDark,
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );

    if (widget.isEmbedded) {
      return SafeArea(top: false, child: content);
    }

    return DsSafeScaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        elevation: 0,
        title: Text(
          'Llamadas',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            icon: const Icon(HugeIcons.strokeRoundedRefresh),
            onPressed: () {
              final profile = ref.read(profileProvider).valueOrNull;
              final biz = ref.read(activeBusinessProvider);
              final bmode = ref.read(userModeProvider);
              final uid = (bmode && biz != null) ? biz.id : (profile?.id ?? 0);
              final utype = (bmode && biz != null) ? 'business' : 'client';
              if (uid != 0) {
                ref.invalidate(
                  callHistoryProvider((userId: uid, userType: utype)),
                );
              }
            },
          ),
        ],
      ),
      child: content,
    );
  }
}

class _CallHistoryList extends StatelessWidget {
  final List<Map<String, dynamic>> items;
  final int currentUserId;
  final bool isDark;

  const _CallHistoryList({
    required this.items,
    required this.currentUserId,
    required this.isDark,
  });

  // Key used for grouping (start of day). Returns the epoch for calls with
  // no timestamp so they all bucket together at the bottom as "Sin fecha".
  DateTime _dayKey(Map<String, dynamic> call) {
    final t = DateTime.tryParse(call['start_time']?.toString() ?? '');
    if (t == null) return DateTime.fromMillisecondsSinceEpoch(0);
    return DateTime(t.year, t.month, t.day);
  }

  String _dayHeader(DateTime day) {
    if (day.millisecondsSinceEpoch == 0) return 'Sin fecha';
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final diff = startOfToday.difference(day).inDays;
    if (diff == 0) return 'Hoy';
    if (diff == 1) return 'Ayer';
    if (diff < 7) {
      return toBeginningOfSentenceCase(
            DateFormat('EEEE', 'es').format(day),
          ) ??
          DateFormat('EEEE', 'es').format(day);
    }
    return DateFormat('d MMMM y', 'es').format(day);
  }

  @override
  Widget build(BuildContext context) {
    // Sort newest first so the chronological order matches what the user
    // expects — the backend route already tends to but we re-sort client-
    // side to be resilient to unordered responses.
    final sorted = [...items]..sort((a, b) {
      final ta = DateTime.tryParse(a['start_time']?.toString() ?? '');
      final tb = DateTime.tryParse(b['start_time']?.toString() ?? '');
      if (ta == null && tb == null) return 0;
      if (ta == null) return 1;
      if (tb == null) return -1;
      return tb.compareTo(ta);
    });

    // Flatten into a list of entries with optional day-header markers.
    final entries = <Object>[];
    DateTime? lastDay;
    for (final call in sorted) {
      final day = _dayKey(call);
      if (lastDay == null || day != lastDay) {
        entries.add(_DayHeader(_dayHeader(day)));
        lastDay = day;
      }
      entries.add(call);
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      itemCount: entries.length,
      separatorBuilder: (_, __) => const SizedBox(height: 2),
      itemBuilder: (ctx, i) {
        final entry = entries[i];
        if (entry is _DayHeader) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 6),
            child: Text(
              entry.label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
                color: isDark ? CkColors.white70 : CkColors.black54,
              ),
            ),
          );
        }
        final call = entry as Map<String, dynamic>;
        return _CallHistoryTile(
          call: call,
          currentUserId: currentUserId,
          isDark: isDark,
        );
      },
    );
  }
}

class _DayHeader {
  const _DayHeader(this.label);
  final String label;
}

class _CallHistoryTile extends ConsumerStatefulWidget {
  final Map<String, dynamic> call;
  final int currentUserId;
  final bool isDark;

  const _CallHistoryTile({
    required this.call,
    required this.currentUserId,
    required this.isDark,
  });

  @override
  ConsumerState<_CallHistoryTile> createState() => _CallHistoryTileState();
}

class _CallHistoryTileState extends ConsumerState<_CallHistoryTile> {
  Map<String, dynamic>? _contact;
  bool _loading = true;
  // Resolved peer type ("business" | "client") and signaling client_id —
  // captured during _loadContact so the trailing call/message buttons can
  // route the same way the chat header does.
  String? _otherType;
  bool _busyCall = false;

  @override
  void initState() {
    super.initState();
    _loadContact();
  }

  Future<void> _loadContact() async {
    final call = widget.call;
    final callerId = (call['caller_id'] as num?)?.toInt();
    final receiverId = (call['receiver_id'] as num?)?.toInt();
    final callerType = (call['caller_type'] as String?)?.toLowerCase();
    final receiverType = (call['receiver_type'] as String?)?.toLowerCase();
    final isOutgoing = callerId == widget.currentUserId;
    final otherId = isOutgoing ? receiverId : callerId;
    // The important bit: `otherType` tells us whether to query `business`
    // or `client`. Calls made to/from a business persist the business_id in
    // the id column, so looking it up in `client` returns null and we fall
    // back to "Usuario #<id>". That's why the history was showing the id
    // instead of the name for Align / Miguel / any other business.
    final otherType = isOutgoing ? receiverType : callerType;
    _otherType = otherType;
    final otherName = isOutgoing ? call['receiver_name'] : call['caller_name'];
    final otherAvatar =
        isOutgoing ? call['receiver_avatar'] : call['caller_avatar'];

    if (otherName != null || otherId == null) {
      if (!mounted) return;
      setState(() {
        _contact = {
          'id': otherId,
          'name': otherName,
          'image': otherAvatar,
        };
        _loading = false;
      });
      return;
    }

    try {
      final sb = Supabase.instance.client;
      if (otherType == 'business') {
        final res = await sb
            .from('business')
            .select('id, name, profile_image')
            .eq('id', otherId)
            .maybeSingle();
        if (!mounted) return;
        final name = (res?['name'] as String?)?.trim() ?? '';
        if (res != null && name.isNotEmpty) {
          setState(() {
            _contact = {
              'id': otherId,
              'name': name,
              'image': _resolveImage(
                res['profile_image'] as String?,
                bucket: 'business',
                ownerId: otherId,
              ),
            };
            _loading = false;
          });
          return;
        }
        // Primary business lookup returned null or empty name (RLS denial,
        // deleted row, or profile without a name). Try to rescue the name
        // from a related `conversations` row the current user can read —
        // those are filtered by RLS to rows the user participates in, so
        // they don't hit the same restriction.
        String? rescuedName;
        String? rescuedImage;
        final convId = (widget.call['conversation_id'] as num?)?.toInt();
        if (convId != null) {
          try {
            final conv = await sb
                .from('conversations')
                .select(
                  'business1:business1(id, name, profile_image),'
                  'business2:business2(id, name, profile_image)',
                )
                .eq('id', convId)
                .maybeSingle();
            final b1 = conv?['business1'] as Map<String, dynamic>?;
            final b2 = conv?['business2'] as Map<String, dynamic>?;
            final match = (b1 != null && (b1['id'] as num?) == otherId)
                ? b1
                : (b2 != null && (b2['id'] as num?) == otherId ? b2 : null);
            if (match != null) {
              rescuedName = (match['name'] as String?)?.trim();
              rescuedImage = match['profile_image'] as String?;
            }
          } catch (_) {}
        }
        setState(() {
          _contact = {
            'id': otherId,
            'name': (rescuedName != null && rescuedName.isNotEmpty)
                ? rescuedName
                : 'Empresa',
            'image': _resolveImage(
              rescuedImage,
              bucket: 'business',
              ownerId: otherId,
            ),
          };
          _loading = false;
        });
        return;
      }

      final res = await sb
          .from('client')
          .select('id, first_name, last_name, photo_id')
          .eq('id', otherId)
          .maybeSingle();
      if (!mounted) return;
      if (res != null) {
        final name = [
          res['first_name'],
          res['last_name'],
        ].whereType<String>().join(' ').trim();
        setState(() {
          _contact = {
            'id': otherId,
            'name': name.isEmpty ? 'Usuario' : name,
            'image': _resolveImage(
              res['photo_id'] as String?,
              bucket: 'client',
              ownerId: otherId,
            ),
          };
          _loading = false;
        });
      } else {
        setState(() {
          _contact = {'id': otherId, 'name': 'Usuario'};
          _loading = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _contact = {
          'id': otherId,
          'name': otherType == 'business' ? 'Empresa' : 'Usuario',
        };
        _loading = false;
      });
    }
  }

  /// Turns a Supabase storage reference into a URL the `CachedNetworkImage`
  /// can actually fetch. If the value is already an absolute URL we return
  /// it as-is; otherwise we resolve it via the given bucket (prepending
  /// `<ownerId>/` when the path is just a filename, mirroring how the
  /// rest of the app stores per-user uploads).
  String? _resolveImage(
    String? raw, {
    required String bucket,
    required int ownerId,
  }) {
    if (raw == null || raw.trim().isEmpty) return null;
    if (raw.startsWith('http')) return raw;
    try {
      final path = raw.contains('/') ? raw : '$ownerId/$raw';
      return Supabase.instance.client.storage
          .from(bucket)
          .getPublicUrl(path);
    } catch (_) {
      return null;
    }
  }

  String _relativeDate(DateTime? d) {
    if (d == null) return '';
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final startOfDate = DateTime(d.year, d.month, d.day);
    final diff = startOfToday.difference(startOfDate).inDays;
    final time = DateFormat('HH:mm').format(d);
    if (diff == 0) return 'Hoy, $time';
    if (diff == 1) return 'Ayer, $time';
    if (diff < 7) return '${DateFormat('EEEE', 'es').format(d)}, $time';
    return DateFormat('dd/MM/yy, HH:mm').format(d);
  }

  @override
  Widget build(BuildContext context) {
    final call = widget.call;
    final callerId = (call['caller_id'] as num?)?.toInt();
    final isOutgoing = callerId == widget.currentUserId;
    final status = (call['status'] ?? '').toString();
    final start = DateTime.tryParse(call['start_time']?.toString() ?? '');
    final end = DateTime.tryParse(call['end_time']?.toString() ?? '');
    final durationSec = (start != null && end != null)
        ? end.difference(start).inSeconds
        : 0;
    final missed = status == 'missed' || status == 'rejected' ||
        (durationSec == 0 && end != null);
    final isVideo = (call['is_video'] == true) ||
        (call['call_type']?.toString() == 'video');

    IconData dirIcon;
    Color dirColor;
    String dirLabel;
    if (missed) {
      dirIcon = HugeIcons.strokeRoundedArrowDownLeft01;
      dirColor = CkColors.error500;
      dirLabel = isVideo ? 'Videollamada perdida' : 'Llamada perdida';
    } else if (isOutgoing) {
      dirIcon = HugeIcons.strokeRoundedArrowUpRight01;
      dirColor = CkColors.info500;
      dirLabel = isVideo ? 'Videollamada saliente' : 'Llamada saliente';
    } else {
      dirIcon = HugeIcons.strokeRoundedArrowDownLeft01;
      dirColor = CkColors.success500;
      dirLabel = isVideo ? 'Videollamada entrante' : 'Llamada entrante';
    }

    final name = _loading
        ? 'Cargando...'
        : (_contact?['name'] as String? ?? 'Usuario');
    final image = _contact?['image'] as String?;
    final hasImage = image != null && image.startsWith('http');

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      leading: CircleAvatar(
        radius: 24,
        backgroundColor: CkBnk.bnk2,
        backgroundImage: hasImage ? CachedNetworkImageProvider(image) : null,
        child: !hasImage
            ? Text(
                name.isNotEmpty ? name[0].toUpperCase() : '?',
                style: const TextStyle(color: CkColors.neutral0),
              )
            : null,
      ),
      title: Text(
        name,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: missed
              ? CkColors.error500
              : (widget.isDark ? CkColors.neutral0 : CkColors.neutral1000),
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(dirIcon, size: 14, color: dirColor),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  dirLabel,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: dirColor,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            [
              _relativeDate(start),
              if (!missed && durationSec > 0) _formatDuration(durationSec),
            ].where((s) => s.isNotEmpty).join(' • '),
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: CkColors.neutral500),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Quick action — call back with the SAME modality as the last
          // entry (audio if it was an audio call, video if it was a video
          // call). Tapping initiates the call directly without going
          // through the chat first.
          IconButton(
            tooltip: isVideo ? 'Videollamar' : 'Llamar',
            visualDensity: VisualDensity.compact,
            icon: _busyCall
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    isVideo
                        ? HugeIcons.strokeRoundedVideo01
                        : HugeIcons.strokeRoundedCall,
                    color: CkColors.success500,
                  ),
            onPressed: _busyCall ? null : () => _quickCall(isVideo: isVideo),
          ),
          IconButton(
            tooltip: 'Mensaje',
            visualDensity: VisualDensity.compact,
            icon: const Icon(
              HugeIcons.strokeRoundedMessage01,
              color: CkColors.info500,
            ),
            onPressed: _openChat,
          ),
        ],
      ),
    );
  }

  /// Calls the peer from this history row. Mirrors the chat-header
  /// `_initiateCall` pattern: resolves business owner client_id when
  /// needed, then pushes `/call/<id>` with `isCaller=true`.
  Future<void> _quickCall({required bool isVideo}) async {
    final contact = _contact;
    if (contact == null) return;
    final receiverId = (contact['id'] as num?)?.toInt() ?? 0;
    if (receiverId == 0) return;

    final myClientId = ref.read(clientIdProvider) ?? 0;
    if (myClientId == 0) return;

    setState(() => _busyCall = true);
    try {
      final isBusiness = _otherType == 'business';
      int signalReceiverId = receiverId;
      if (isBusiness) {
        try {
          final res = await Supabase.instance.client
              .from('business')
              .select('owner_client_id')
              .eq('id', receiverId)
              .maybeSingle();
          if (res != null && res['owner_client_id'] != null) {
            signalReceiverId = (res['owner_client_id'] as num).toInt();
          }
        } catch (_) {}
      }
      if (signalReceiverId == myClientId) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No puedes llamarte a ti mismo')),
        );
        return;
      }

      final callId = DateTime.now().millisecondsSinceEpoch.toString();
      final convId = (widget.call['conversation_id'] as num?)?.toInt();
      if (!mounted) return;
      context.push(
        '/call/$callId?isCaller=true&isVideo=$isVideo&receiverId=$signalReceiverId',
        extra: {
          'name': contact['name'] ?? 'Usuario',
          'image': contact['image'],
          if (convId != null) 'conversationId': convId,
        },
      );
    } finally {
      if (mounted) setState(() => _busyCall = false);
    }
  }

  /// Opens the chat with this contact directly. Three resolution paths:
  ///   1. If the call row already has a `conversation_id`, jump straight in.
  ///   2. Otherwise, resolve the peer's client_id (mapping business →
  ///      owner_client_id when needed) and ask `getOrCreateConversation` for
  ///      an existing thread, or create one if none exists yet.
  ///   3. If even that fails (no peer id), fall back to the chat list.
  Future<void> _openChat() async {
    final contact = _contact;
    final name = contact?['name']?.toString() ?? 'Chat';

    // Path 1 — call row pinned a conversation_id, jump straight in.
    final convIdFromCall = (widget.call['conversation_id'] as num?)?.toInt();
    if (convIdFromCall != null && convIdFromCall > 0) {
      context.push('/chats/$convIdFromCall', extra: name);
      return;
    }

    // Path 2 — resolve the peer to a client_id and look up / create the
    // conversation. Show a brief busy spinner on the call icon slot so
    // double-taps don't fire two requests.
    setState(() => _busyCall = true);
    try {
      final peerId = (contact?['id'] as num?)?.toInt() ?? 0;
      if (peerId == 0) {
        if (!mounted) return;
        context.push('/chats');
        return;
      }

      // Map business → owner_client_id, since conversations are keyed by
      // client_id pairs (with business1/business2 as side metadata).
      int peerClientId = peerId;
      int? peerBusinessId;
      if (_otherType == 'business') {
        peerBusinessId = peerId;
        try {
          final res = await Supabase.instance.client
              .from('business')
              .select('owner_client_id')
              .eq('id', peerId)
              .maybeSingle();
          final owner = (res?['owner_client_id'] as num?)?.toInt();
          if (owner != null && owner > 0) peerClientId = owner;
        } catch (_) {/* fall through with peerId as-is */}
      }

      final myClientId = ref.read(clientIdProvider) ?? 0;
      final myBusinessId = ref.read(businessIdProvider);
      if (myClientId == 0) {
        if (!mounted) return;
        context.push('/chats');
        return;
      }

      final convId = await ref
          .read(chatProvider.notifier)
          .getOrCreateConversation(
            client1: myClientId,
            client2: peerClientId,
            business1: myBusinessId,
            business2: peerBusinessId,
          );
      if (!mounted) return;
      if (convId != null && convId > 0) {
        ref.invalidate(chatProvider);
        context.push('/chats/$convId', extra: name);
      } else {
        context.push('/chats');
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo abrir el chat: $e')),
      );
    } finally {
      if (mounted) setState(() => _busyCall = false);
    }
  }

  String _formatDuration(int seconds) {
    if (seconds <= 0) return '';
    final h = seconds ~/ 3600;
    final m = ((seconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    if (h > 0) return '$h:$m:$s';
    return '$m:$s';
  }
}

class _QuickActionsBar extends ConsumerWidget {
  final bool isDark;
  const _QuickActionsBar({required this.isDark});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _QuickActionButton(
            icon: HugeIcons.strokeRoundedCall,
            label: 'Llamar',
            isDark: isDark,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const _CallContactsPage(),
              ),
            ),
          ),
          _QuickActionButton(
            icon: HugeIcons.strokeRoundedCalendar03,
            label: 'Agendar',
            isDark: isDark,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const ScheduledCallsPage(),
              ),
            ),
          ),
          _QuickActionButton(
            icon: HugeIcons.strokeRoundedFavourite,
            label: 'Favoritos',
            isDark: isDark,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const _FavoriteContactsPage(),
              ),
            ),
          ),
        ],
      ),
    );
  }

}

class _QuickActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isDark;
  final VoidCallback onTap;

  const _QuickActionButton({
    required this.icon,
    required this.label,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.08)
                  : CkColors.neutral1000.withValues(alpha: 0.05),
            ),
            child: Icon(
              icon,
              color: isDark ? CkColors.neutral0 : CkColors.black87,
              size: 24,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 12,
              color: isDark ? CkColors.white70 : CkColors.black87,
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactPickerSheet extends StatelessWidget {
  final String title;
  final List<ChatConversation> chats;
  final bool isDark;

  const _ContactPickerSheet({
    required this.title,
    required this.chats,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.75,
      child: Column(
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
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              title,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
              ),
            ),
          ),
          Expanded(
            child: chats.isEmpty
                ? Center(
                    child: Text(
                      'Sin contactos',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500),
                    ),
                  )
                : ListView.builder(
                    itemCount: chats.length,
                    itemBuilder: (_, i) {
                      final c = chats[i];
                      final img = c.displayImage;
                      final hasImg =
                          img != null && img.isNotEmpty && img.startsWith('http');
                      return ListTile(
                        leading: CircleAvatar(
                          radius: 22,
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
                        onTap: () => Navigator.pop(context, c),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _FavoriteContactsPage extends ConsumerWidget {
  const _FavoriteContactsPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final chatsAsync = ref.watch(chatProvider);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        elevation: 0,
        title: Text(
          'Favoritos',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
          ),
        ),
      ),
      body: chatsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (chats) {
          if (chats.isEmpty) {
            return Center(
              child: Text(
                'Sin contactos',
                style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500),
              ),
            );
          }
          return ListView.builder(
            itemCount: chats.length,
            itemBuilder: (ctx, i) {
              final c = chats[i];
              return _FavoriteContactTile(chat: c, isDark: isDark);
            },
          );
        },
      ),
    );
  }
}

class _FavoriteContactTile extends ConsumerStatefulWidget {
  final ChatConversation chat;
  final bool isDark;

  const _FavoriteContactTile({required this.chat, required this.isDark});

  @override
  ConsumerState<_FavoriteContactTile> createState() =>
      _FavoriteContactTileState();
}

class _FavoriteContactTileState extends ConsumerState<_FavoriteContactTile> {
  bool _isFav = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final clientId = ref.read(clientIdProvider);
    if (clientId == null) {
      setState(() => _loading = false);
      return;
    }
    try {
      final res = await Supabase.instance.client
          .from('chat_favorites')
          .select('conversation_id')
          .eq('client_id', clientId)
          .eq('conversation_id', widget.chat.id)
          .maybeSingle();
      if (!mounted) return;
      setState(() {
        _isFav = res != null;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _toggle() async {
    final clientId = ref.read(clientIdProvider);
    if (clientId == null) return;
    final newVal = !_isFav;
    setState(() => _isFav = newVal);
    try {
      final sb = Supabase.instance.client;
      if (newVal) {
        await sb.from('chat_favorites').upsert({
          'client_id': clientId,
          'conversation_id': widget.chat.id,
        });
      } else {
        await sb
            .from('chat_favorites')
            .delete()
            .eq('client_id', clientId)
            .eq('conversation_id', widget.chat.id);
      }
    } catch (_) {
      if (mounted) setState(() => _isFav = !newVal);
    }
  }

  @override
  Widget build(BuildContext context) {
    final img = widget.chat.displayImage;
    final hasImg = img != null && img.isNotEmpty && img.startsWith('http');
    return ListTile(
      leading: CircleAvatar(
        radius: 22,
        backgroundColor: CkBnk.bnk2,
        backgroundImage: hasImg ? CachedNetworkImageProvider(img) : null,
        child: !hasImg
            ? Text(
                widget.chat.displayName.isNotEmpty
                    ? widget.chat.displayName[0].toUpperCase()
                    : '?',
                style: const TextStyle(color: CkColors.neutral0),
              )
            : null,
      ),
      title: Text(
        widget.chat.displayName,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          color: widget.isDark ? CkColors.neutral0 : CkColors.neutral1000,
          fontWeight: FontWeight.w500,
        ),
      ),
      trailing: _loading
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : IconButton(
              icon: Icon(
                _isFav
                    ? HugeIcons.strokeRoundedFavourite
                    : HugeIcons.strokeRoundedFavourite,
                color: _isFav ? CkColors.error500 : CkColors.neutral500,
              ),
              onPressed: _toggle,
            ),
      onTap: () {
        Navigator.pop(context);
        context.push('/chats/${widget.chat.id}', extra: widget.chat.displayName);
      },
    );
  }
}

class _ScheduleCallPage extends ConsumerStatefulWidget {
  final ChatConversation contact;
  const _ScheduleCallPage({required this.contact});

  @override
  ConsumerState<_ScheduleCallPage> createState() => _ScheduleCallPageState();
}

class _ScheduleCallPageState extends ConsumerState<_ScheduleCallPage> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  DateTime _start = DateTime.now().add(const Duration(minutes: 30));
  DateTime? _end;
  bool _isVideo = true;
  int _reminderMinutes = 15;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _titleCtrl.text = 'Llamada con ${widget.contact.displayName}';
    _end = _start.add(const Duration(minutes: 30));
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime({required bool forEnd}) async {
    final initial = forEnd ? (_end ?? _start) : _start;
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null) return;
    final picked = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    setState(() {
      if (forEnd) {
        _end = picked;
      } else {
        _start = picked;
        if (_end != null && _end!.isBefore(picked)) {
          _end = picked.add(const Duration(minutes: 30));
        }
      }
    });
  }

  Future<void> _submit() async {
    final creatorId = ref.read(clientIdProvider);
    if (creatorId == null) return;
    
    // Resolve to the underlying client_id if this is a business, 
    // because scheduled_calls.contact_id requires a public.client(id).
    final contactMap = widget.contact.contact;
    final contactId = (contactMap['client_id'] as num?)?.toInt() ??
                      (contactMap['id'] as num?)?.toInt();
                      
    if (contactId == null) return;
    setState(() => _saving = true);
    try {
      // Conflict check — two scheduled calls by the same creator cannot
      // overlap in time. We pull all future calls and compute the overlap
      // client-side because Supabase's filter syntax can't express a true
      // interval overlap in one call.
      final newEnd = _end ?? _start.add(const Duration(minutes: 30));
      final existing = await Supabase.instance.client
          .from('scheduled_calls')
          .select('id, title, start_time, end_time')
          .eq('creator_id', creatorId)
          .gte('end_time', _start.toUtc().toIso8601String());

      for (final row in (existing as List)) {
        final cs = DateTime.tryParse(row['start_time']?.toString() ?? '');
        final ce = DateTime.tryParse(row['end_time']?.toString() ?? '') ??
            cs?.add(const Duration(minutes: 30));
        if (cs == null || ce == null) continue;
        final overlaps = cs.isBefore(newEnd) && ce.isAfter(_start);
        if (overlaps) {
          if (!mounted) return;
          final fmt = DateFormat('d MMM, HH:mm', 'es');
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: CkColors.error500,
              content: Text(
                'Choque de horario con "${row['title'] ?? 'otra llamada'}" '
                '(${fmt.format(cs.toLocal())}).',
              ),
            ),
          );
          setState(() => _saving = false);
          return;
        }
      }

      await Supabase.instance.client.from('scheduled_calls').insert({
        'creator_id': creatorId,
        'contact_id': contactId,
        'title': _titleCtrl.text.trim().isEmpty
            ? 'Llamada'
            : _titleCtrl.text.trim(),
        'description': _descCtrl.text.trim().isEmpty
            ? null
            : _descCtrl.text.trim(),
        'start_time': _start.toUtc().toIso8601String(),
        'end_time': newEnd.toUtc().toIso8601String(),
        'is_video': _isVideo,
        'reminder_minutes': _reminderMinutes,
      });

      // Send a notification message to the chat
      final df = DateFormat('dd MMM yyyy, HH:mm', 'es');
      final msg = 'He agendado una llamada contigo para el ${df.format(_start.toLocal())}.';
      try {
        await ref.read(chatProvider.notifier).sendMessage(widget.contact.id, msg);
      } catch (e) {
        debugPrint('Failed to send notification message: $e');
      }

      // Refresh the agendadas list for the current user.
      ref.invalidate(scheduledCallsProvider(creatorId));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Llamada agendada')),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al agendar: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final accent = CkColors.info500;
    final df = DateFormat('dd MMM yyyy', 'es');
    final tf = DateFormat('h:mm a', 'es');

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Programa la llamada',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 160),
        children: [
          TextField(
            controller: _titleCtrl,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
            ),
            decoration: const InputDecoration(
              border: InputBorder.none,
              hintText: 'Título',
            ),
          ),
          TextField(
            controller: _descCtrl,
            style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500),
            decoration: const InputDecoration(
              border: InputBorder.none,
              hintText: 'Descripción (opcional)',
            ),
          ),
          const SizedBox(height: 24),
          ListTile(
            leading: const Icon(HugeIcons.strokeRoundedCalendar03),
            title: Text(df.format(_start)),
            trailing: Text(
              tf.format(_start),
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 16),
            ),
            onTap: () => _pickDateTime(forEnd: false),
          ),
          if (_end != null)
            ListTile(
              leading: const Icon(HugeIcons.strokeRoundedCalendar03),
              title: Text(df.format(_end!)),
              trailing: Text(
                tf.format(_end!),
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 16),
              ),
              onTap: () => _pickDateTime(forEnd: true),
            ),
          TextButton(
            onPressed: () => setState(() {
              _end = _end == null ? _start.add(const Duration(minutes: 30)) : null;
            }),
            child: Text(
              _end == null ? 'Agregar hora de finalización' : 'Quitar hora de finalización',
              style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500),
            ),
          ),
          const Divider(),
          ListTile(
            leading: Icon(
              _isVideo
                  ? HugeIcons.strokeRoundedVideo01
                  : HugeIcons.strokeRoundedCall,
            ),
            title: const Text('Tipo de llamada'),
            subtitle: Text(_isVideo ? 'Video' : 'Audio'),
            trailing: Switch(
              value: _isVideo,
              activeColor: accent,
              onChanged: (v) => setState(() => _isVideo = v),
            ),
          ),
          ListTile(
            leading: const Icon(HugeIcons.strokeRoundedNotification01),
            title: const Text('Recordatorio'),
            subtitle: Text('$_reminderMinutes minutos antes'),
            onTap: () async {
              final picked = await showModalBottomSheet<int>(
                context: context,
                builder: (ctx) => SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [5, 10, 15, 30, 60]
                        .map(
                          (m) => ListTile(
                            title: Text('$m minutos antes'),
                            onTap: () => Navigator.pop(ctx, m),
                          ),
                        )
                        .toList(),
                  ),
                ),
              );
              if (picked != null) {
                setState(() => _reminderMinutes = picked);
              }
            },
          ),
        ],
      ),
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 80.0),
        child: FloatingActionButton.extended(
          backgroundColor: accent,
          onPressed: _saving ? null : _submit,
          icon: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: CkColors.neutral0,
                  ),
                )
              : const Icon(Icons.event_available, color: CkColors.neutral0),
          label: Text(
            _saving ? 'Agendando…' : 'Agendar llamada',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              color: CkColors.neutral0,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _CallContactsPage extends ConsumerStatefulWidget {
  const _CallContactsPage();

  @override
  ConsumerState<_CallContactsPage> createState() => _CallContactsPageState();
}

class _CallContactsPageState extends ConsumerState<_CallContactsPage> {
  String _query = '';
  String? _busyContactKey;

  Future<void> _initiateCall(ChatConversation chat, {required bool isVideo}) async {
    final myClientId = ref.read(clientIdProvider);
    final myBusinessId = ref.read(businessIdProvider);
    final isBusinessMode = ref.read(userModeProvider);
    if (myClientId == null) return;

    final contactInfo = chat.contact;
    int receiverId = (contactInfo['id'] as num?)?.toInt() ?? 0;
    if (receiverId == 0) return;

    final contactIsBusiness = contactInfo['is_business'] == true;
    final sb = Supabase.instance.client;

    // If receiver is a business, resolve to owner client_id for signaling.
    int signalReceiverId = receiverId;
    if (contactIsBusiness) {
      try {
        final res = await sb
            .from('business')
            .select('owner_client_id')
            .eq('id', receiverId)
            .maybeSingle();
        if (res != null && res['owner_client_id'] != null) {
          signalReceiverId = (res['owner_client_id'] as num).toInt();
        }
      } catch (_) {}
    }

    if (signalReceiverId == myClientId || receiverId == myBusinessId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No puedes llamarte a ti mismo')),
      );
      return;
    }

    setState(() => _busyContactKey = '${chat.id}-$isVideo');

    String myName = 'Usuario';
    String? myImage;
    try {
      final res = await sb
          .from('client')
          .select('first_name, last_name, photo_id')
          .eq('id', myClientId)
          .single();
      final fName = res['first_name'] ?? '';
      final lName = res['last_name'] ?? '';
      myName = '$fName $lName'.trim();
      if (myName.isEmpty) myName = 'Usuario';
      final p = res['photo_id'];
      if (p != null && p.toString().startsWith('http')) myImage = p.toString();
    } catch (_) {}

    final callId = DateTime.now().millisecondsSinceEpoch.toString();

    final payload = {
      'call_id': callId,
      'conversation_id': chat.id,
      'caller': {
        'id': myClientId,
        'name': myName,
        'profile_image': myImage,
        'isVideo': isVideo,
        'is_video': isVideo,
      },
    };

    // 1. /calls/start FIRST con timeout 3 s para detectar handoff
    //    a Luci. Si el negocio receptor tiene auto_answer_with_luci
    //    el backend ya minteó la sesión y nos devuelve signed_url —
    //    en ese caso saltamos directo a LuciCallPage.
    Map<String, dynamic>? handoff;
    try {
      final callIdInt = int.tryParse(callId);
      final callerId = (isBusinessMode && myBusinessId != null)
          ? myBusinessId
          : myClientId;
      final callerType =
          (isBusinessMode && myBusinessId != null) ? 'business' : 'client';
      final receiverType = contactIsBusiness ? 'business' : 'client';
      final res = await ref
          .read(apiClientProvider)
          .post(
            '/calls/start',
            body: {
              'id': callIdInt ?? callId,
              'caller_id': callerId,
              'receiver_id': receiverId,
              'caller_type': callerType,
              'receiver_type': receiverType,
              'is_video': isVideo,
            },
          )
          .timeout(const Duration(seconds: 3));
      if (res is Map && res['handoff'] == true) {
        handoff = Map<String, dynamic>.from(res);
      }
    } catch (e) {
      debugPrint('⚠️ /calls/start failed (non-fatal): $e');
    }

    if (!mounted) return;
    setState(() => _busyContactKey = null);

    if (handoff != null && (handoff['signed_url'] as String?)?.isNotEmpty == true) {
      final biz = (handoff['business'] as Map?) ?? const {};
      final agent = (handoff['agent'] as Map?) ?? const {};
      context.push(
        '/luci-call/$callId',
        extra: {
          'signed_url': handoff['signed_url'],
          'business_name': biz['name'] ?? chat.displayName,
          'business_avatar': biz['profile_url'] ?? chat.displayImage,
          'agent_name': agent['name'] ?? 'Asistente',
          'session_id': handoff['session_id'],
          'conversation_id': handoff['conversation_id'] ?? chat.id,
          'is_video': handoff['is_video'] ?? isVideo,
        },
      );
      return;
    }

    context.push(
      '/call/$callId?isCaller=true&isVideo=$isVideo&receiverId=$signalReceiverId',
      extra: {
        'name': chat.displayName,
        'image': chat.displayImage,
        'conversationId': chat.id,
      },
    );

    // Realtime broadcast, fire-and-forget. Two sends 600 ms apart.
    // ignore: discarded_futures
    () async {
      final receiverChannel = sb.channel('user:$signalReceiverId');
      try {
        final ack = Completer<void>();
        receiverChannel.subscribe((status, [error]) {
          if (status == RealtimeSubscribeStatus.subscribed && !ack.isCompleted) {
            ack.complete();
          }
        });
        await ack.future.timeout(
          const Duration(seconds: 4),
          onTimeout: () {},
        );
        try {
          await receiverChannel.sendBroadcastMessage(
            event: 'incoming_call',
            payload: payload,
          );
        } catch (_) {}
        await Future<void>.delayed(const Duration(milliseconds: 600));
        try {
          await receiverChannel.sendBroadcastMessage(
            event: 'incoming_call',
            payload: payload,
          );
        } catch (_) {}
      } finally {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        try {
          await sb.removeChannel(receiverChannel);
        } catch (_) {}
      }
    }();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final chatsAsync = ref.watch(chatProvider);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        elevation: 0,
        title: TextField(
          autofocus: false,
          onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
          ),
          decoration: InputDecoration(
            hintText: 'Buscar nombre o número',
            hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500),
            border: InputBorder.none,
          ),
        ),
      ),
      body: chatsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (chats) {
          final filtered = _query.isEmpty
              ? chats
              : chats
                  .where((c) =>
                      c.displayName.toLowerCase().contains(_query))
                  .toList();
          if (filtered.isEmpty) {
            return Center(
              child: Text(
                'Sin contactos',
                style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: filtered.length + 1,
            itemBuilder: (ctx, i) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Text(
                    'Contactos frecuentes',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: CkColors.neutral500,
                    ),
                  ),
                );
              }
              final c = filtered[i - 1];
              final img = c.displayImage;
              final hasImg =
                  img != null && img.isNotEmpty && img.startsWith('http');
              final audioBusy = _busyContactKey == '${c.id}-false';
              final videoBusy = _busyContactKey == '${c.id}-true';
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                leading: CircleAvatar(
                  radius: 24,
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
                    fontWeight: FontWeight.w600,
                  ),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: videoBusy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(
                              HugeIcons.strokeRoundedVideo01,
                              color: CkColors.success500,
                            ),
                      onPressed: _busyContactKey != null
                          ? null
                          : () => _initiateCall(c, isVideo: true),
                    ),
                    IconButton(
                      icon: audioBusy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(
                              HugeIcons.strokeRoundedCall,
                              color: CkColors.success500,
                            ),
                      onPressed: _busyContactKey != null
                          ? null
                          : () => _initiateCall(c, isVideo: false),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}


/// Full-screen page listing the user's upcoming scheduled calls with a
/// circular `+` FAB. Tapping the FAB opens the contact picker; picking a
/// contact pushes the `_ScheduleCallPage` form. Added when the user asked
/// for "cuando le de click te lleve a otra pagina que tenga un historial
/// de llamadas agendadas con un boton de + circular".
class ScheduledCallsPage extends ConsumerStatefulWidget {
  const ScheduledCallsPage({super.key});

  @override
  ConsumerState<ScheduledCallsPage> createState() =>
      _ScheduledCallsPageState();
}

class _ScheduledCallsPageState extends ConsumerState<ScheduledCallsPage> {
  String? _busyCallId;

  Future<void> _pickContactAndSchedule() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final chats = ref.read(chatProvider).maybeWhen(
          data: (d) => d,
          orElse: () => const <ChatConversation>[],
        );
    final contact = await showModalBottomSheet<ChatConversation>(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _ContactPickerSheet(
        title: 'Agendar con...',
        chats: chats,
        isDark: isDark,
      ),
    );
    if (contact == null || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _ScheduleCallPage(contact: contact),
      ),
    );
    final clientId = ref.read(clientIdProvider);
    if (clientId != null) {
      ref.invalidate(scheduledCallsProvider(clientId));
    }
  }

  String _relativeLabel(DateTime d) {
    final now = DateTime.now();
    final sameDay =
        d.year == now.year && d.month == now.month && d.day == now.day;
    final tomorrow = now.add(const Duration(days: 1));
    final isTomorrow = d.year == tomorrow.year &&
        d.month == tomorrow.month &&
        d.day == tomorrow.day;
    final t = DateFormat('HH:mm').format(d);
    if (sameDay) return 'Hoy · $t';
    if (isTomorrow) return 'Mañana · $t';
    return DateFormat("EEEE d MMM · HH:mm", 'es').format(d);
  }

  Future<void> _startScheduledCall(String scheduledId, ChatConversation chat, bool isVideo) async {
    final myClientId = ref.read(clientIdProvider);
    final myBusinessId = ref.read(businessIdProvider);
    final isBusinessMode = ref.read(userModeProvider);
    if (myClientId == null) return;

    final contactInfo = chat.contact;
    int receiverId = (contactInfo['id'] as num?)?.toInt() ?? 0;
    if (receiverId == 0) return;

    final contactIsBusiness = contactInfo['is_business'] == true;
    final sb = Supabase.instance.client;

    int signalReceiverId = receiverId;
    if (contactIsBusiness) {
      try {
        final res = await sb.from('business').select('owner_client_id').eq('id', receiverId).maybeSingle();
        if (res != null && res['owner_client_id'] != null) {
          signalReceiverId = (res['owner_client_id'] as num).toInt();
        }
      } catch (_) {}
    }

    if (signalReceiverId == myClientId || receiverId == myBusinessId) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No puedes llamarte a ti mismo')));
      return;
    }

    setState(() => _busyCallId = scheduledId);

    String myName = 'Usuario';
    String? myImage;
    try {
      final res = await sb.from('client').select('first_name, last_name, photo_id').eq('id', myClientId).single();
      final fName = res['first_name'] ?? '';
      final lName = res['last_name'] ?? '';
      myName = '$fName $lName'.trim();
      if (myName.isEmpty) myName = 'Usuario';
      final p = res['photo_id'];
      if (p != null && p.toString().startsWith('http')) myImage = p.toString();
    } catch (_) {}

    final callId = DateTime.now().millisecondsSinceEpoch.toString();

    final payload = {
      'call_id': callId,
      'conversation_id': chat.id,
      'caller': {
        'id': myClientId,
        'name': myName,
        'profile_image': myImage,
        'isVideo': isVideo,
        'is_video': isVideo,
      },
    };

    // Navigate first, fan out backend + realtime in parallel. Same
    // reasoning as _startCall above — awaiting the WS subscribe was
    // wedging the redial flow when the realtime layer was saturated.
    if (mounted) {
      setState(() => _busyCallId = null);
      context.push(
        '/call/$callId?isCaller=true&isVideo=$isVideo&receiverId=$signalReceiverId',
        extra: {
          'name': chat.displayName,
          'image': chat.displayImage,
          'conversationId': chat.id,
        },
      );
    }

    // Backend persist + push fan-out, fire-and-forget with 5 s cap.
    // ignore: discarded_futures
    () async {
      try {
        final callIdInt = int.tryParse(callId);
        final callerId = (isBusinessMode && myBusinessId != null)
            ? myBusinessId
            : myClientId;
        final callerType = (isBusinessMode && myBusinessId != null)
            ? 'business'
            : 'client';
        final receiverType = contactIsBusiness ? 'business' : 'client';
        await ref
            .read(apiClientProvider)
            .post(
              '/calls/start',
              body: {
                'id': callIdInt ?? callId,
                'caller_id': callerId,
                'receiver_id': receiverId,
                'caller_type': callerType,
                'receiver_type': receiverType,
                'is_video': isVideo,
              },
            )
            .timeout(const Duration(seconds: 5));
      } catch (e) {
        debugPrint('⚠️ /calls/start failed (non-fatal): $e');
      }
    }();

    // Realtime broadcast, fire-and-forget. Two sends 600 ms apart.
    // ignore: discarded_futures
    () async {
      final receiverChannel = sb.channel('user:$signalReceiverId');
      try {
        final ack = Completer<void>();
        receiverChannel.subscribe((status, [error]) {
          if (status == RealtimeSubscribeStatus.subscribed && !ack.isCompleted) {
            ack.complete();
          }
        });
        await ack.future.timeout(
          const Duration(seconds: 4),
          onTimeout: () {},
        );
        try {
          await receiverChannel.sendBroadcastMessage(
            event: 'incoming_call',
            payload: payload,
          );
        } catch (_) {}
        await Future<void>.delayed(const Duration(milliseconds: 600));
        try {
          await receiverChannel.sendBroadcastMessage(
            event: 'incoming_call',
            payload: payload,
          );
        } catch (_) {}
      } finally {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        try {
          await sb.removeChannel(receiverChannel);
        } catch (_) {}
      }
    }();

    // Cleanup: delete the scheduled-call row that triggered this dial.
    // Runs in the background; no need to block UI on it.
    // ignore: discarded_futures
    () async {
      try {
        await sb.from('scheduled_calls').delete().eq('id', scheduledId);
        ref.invalidate(scheduledCallsProvider(myClientId));
      } catch (_) {}
    }();
  }

  Future<void> _cancelScheduled(String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Cancelar llamada?'),
        content: const Text(
          'La llamada agendada se eliminará. Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Mantener'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: CkColors.error500),
            child: const Text('Cancelar llamada'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    try {
      await Supabase.instance.client
          .from('scheduled_calls')
          .delete()
          .eq('id', id);
      final clientId = ref.read(clientIdProvider);
      if (clientId != null) {
        ref.invalidate(scheduledCallsProvider(clientId));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al cancelar: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final accent = CkColors.info500;
    final profileAsync = ref.watch(profileProvider);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        title: Text(
          'Llamadas agendadas',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
          ),
        ),
      ),
      body: profileAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (profile) {
          final clientId = profile?.id;
          if (clientId == null) {
            return const Center(child: Text('No se pudo identificar al usuario'));
          }
          final async = ref.watch(scheduledCallsProvider(clientId));
          final chatsAsync = ref.watch(chatProvider);
          final chats = chatsAsync.valueOrNull ?? <ChatConversation>[];
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(scheduledCallsProvider(clientId));
              await ref.read(scheduledCallsProvider(clientId).future);
            },
            child: async.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Error: $e')),
              data: (rows) {
                if (rows.isEmpty) {
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const SizedBox(height: 80),
                      Icon(
                        HugeIcons.strokeRoundedCalendar03,
                        size: 64,
                        color: CkColors.neutral700,
                      ),
                      const SizedBox(height: 16),
                      Center(
                        child: Text(
                          'Sin llamadas agendadas',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: CkColors.neutral500,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Center(
                        child: Text(
                          'Toca el botón + para crear una.',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500),
                        ),
                      ),
                    ],
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (ctx, i) {
                    final row = rows[i];
                    final id = row['id'] as String? ?? '';
                    final title = (row['title'] as String?) ?? 'Llamada';
                    final desc = row['description'] as String?;
                    final start = DateTime.tryParse(
                        row['start_time']?.toString() ?? '');
                    final isVideo = row['is_video'] == true;
                    final contactId = row['contact_id'] as int?;
                    final chat = chats.where((c) {
                      final cId = (c.contact['client_id'] as num?)?.toInt() ??
                                  (c.contact['id'] as num?)?.toInt();
                      return cId == contactId;
                    }).firstOrNull;
                    
                    final clientInfo = row['client_info'] as Map<String, dynamic>?;
                    
                    String contactName = chat?.displayName ?? 'Contacto';
                    String? img = chat?.displayImage;

                    // Fallback to directly fetched client info if chat is missing or lacks an image
                    if (clientInfo != null) {
                      if (chat == null) {
                        final fName = clientInfo['first_name'] ?? '';
                        final lName = clientInfo['last_name'] ?? '';
                        final fullName = '$fName $lName'.trim();
                        if (fullName.isNotEmpty) contactName = fullName;
                      }

                      if (img == null || img.isEmpty) {
                        final pId = clientInfo['photo_id']?.toString();
                        if (pId != null && pId.isNotEmpty) {
                          if (pId.startsWith('http')) {
                            img = pId;
                          } else {
                            final path = pId.contains('/') ? pId : '$contactId/$pId';
                            img = Supabase.instance.client.storage.from('client').getPublicUrl(path);
                          }
                        }
                      }
                    }

                    final hasImg = img != null && img.isNotEmpty && img.startsWith('http');

                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? CkColors.neutral0.withValues(alpha: 0.05)
                            : CkColors.neutral1000.withValues(alpha: 0.03),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isDark
                              ? CkColors.neutral0.withValues(alpha: 0.08)
                              : CkColors.neutral1000.withValues(alpha: 0.06),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              CircleAvatar(
                                radius: 22,
                                backgroundColor: CkBnk.bnk2,
                                backgroundImage: hasImg ? CachedNetworkImageProvider(img) : null,
                                child: !hasImg
                                    ? Text(
                                        contactName.isNotEmpty ? contactName[0].toUpperCase() : '?',
                                        style: const TextStyle(color: CkColors.neutral0),
                                      )
                                    : null,
                              ),
                              Positioned(
                                bottom: -4,
                                right: -4,
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    color: bg,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    isVideo
                                        ? HugeIcons.strokeRoundedVideo01
                                        : HugeIcons.strokeRoundedCall,
                                    color: accent,
                                    size: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  contactName,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? CkColors.neutral0
                                        : CkColors.black87,
                                  ),
                                ),
                                if (title.isNotEmpty && title != 'Llamada')
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      title,
                                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                        color: CkColors.neutral600,
                                      ),
                                    ),
                                  ),
                                const SizedBox(height: 2),
                                if (start != null)
                                  Text(
                                    _relativeLabel(start.toLocal()),
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: 12,
                                      color: accent,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                if (desc != null && desc.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    desc,
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: 12,
                                      color: CkColors.neutral500,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (chat != null)
                            IconButton(
                              tooltip: 'Iniciar llamada',
                              icon: _busyCallId == id 
                                  ? const SizedBox(
                                      width: 18, 
                                      height: 18, 
                                      child: CircularProgressIndicator(strokeWidth: 2)
                                    )
                                  : Icon(
                                      isVideo ? HugeIcons.strokeRoundedVideo01 : HugeIcons.strokeRoundedCall,
                                      color: CkColors.success500,
                                      size: 18,
                                    ),
                              onPressed: (_busyCallId != null || id.isEmpty)
                                  ? null
                                  : () => _startScheduledCall(id, chat, isVideo),
                            ),
                          IconButton(
                            tooltip: 'Cancelar',
                            icon: Icon(
                              HugeIcons.strokeRoundedDelete02,
                              color: CkColors.neutral600,
                              size: 18,
                            ),
                            onPressed: id.isEmpty ? null : () => _cancelScheduled(id),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          );
        },
      ),
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 80.0),
        child: FloatingActionButton(
          backgroundColor: accent,
          shape: const CircleBorder(),
          onPressed: _pickContactAndSchedule,
          tooltip: 'Agendar llamada',
          child: const Icon(Icons.add, color: CkColors.neutral0, size: 28),
        ),
      ),
    );
  }
}
