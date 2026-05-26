import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../models/post_model.dart';
import 'package:connek_frontend/core/network/api_client.dart';
import 'package:connek_frontend/core/services/realtime_events_service.dart';
import 'package:connek_frontend/features/chat/presentation/providers/greg_provider.dart'
    show currentBusinessIdProvider;

// ─────────────────────────────────────────────────────────────────────────────
// Helpers de parsing
// ─────────────────────────────────────────────────────────────────────────────

List<Post> _parsePostsFromResponse(dynamic res) {
  if (res == null) return const [];
  // El backend puede responder { success, data: [...] } o lista directa
  final raw = (res is Map && res['data'] != null) ? res['data'] : res;
  if (raw is! List) return const [];
  return raw.whereType<Map>().map((e) => Post.fromJson(Map<String, dynamic>.from(e))).toList();
}

Post? _parseSinglePost(dynamic res) {
  if (res == null) return null;
  final raw = (res is Map && res['data'] != null) ? res['data'] : res;
  if (raw is Map) return Post.fromJson(Map<String, dynamic>.from(raw));
  return null;
}

// ─────────────────────────────────────────────────────────────────────────────
// Discover feed (todos los posts visibles globalmente)
// ─────────────────────────────────────────────────────────────────────────────

/// Discover feed reactivo. Escucha eventos `post_*` del bus realtime para
/// invalidar el feed automáticamente — sin polling, sin refetch manual.
final discoverFeedProvider = FutureProvider.autoDispose<List<Post>>((ref) async {
  // Suscribir a eventos realtime — cualquier cambio de post invalida el feed
  final rt = ref.watch(realtimeEventsProvider);
  final sub = rt.postEvents.listen((event) {
    debugPrint('🎯 discoverFeed: ${event.kind.name} → invalidate');
    ref.invalidateSelf();
  });
  ref.onDispose(sub.cancel);

  final api = ref.read(apiClientProvider);
  try {
    final res = await api.get('/posts/feed', queryParameters: {'limit': '100'});
    return _parsePostsFromResponse(res);
  } catch (e) {
    debugPrint('discoverFeedProvider error: $e');
    return const <Post>[];
  }
});

// ─────────────────────────────────────────────────────────────────────────────
// Posts del negocio actual (vista de gestión: Mis publicaciones)
// ─────────────────────────────────────────────────────────────────────────────

class MyBusinessPostsNotifier extends AutoDisposeAsyncNotifier<List<Post>> {
  StreamSubscription<RealtimePostEvent>? _eventSub;

  @override
  Future<List<Post>> build() async {
    final businessId = await ref.watch(currentBusinessIdProvider.future);
    if (businessId == null) return const [];

    // Max-V-Sockets — eventos push del backend, mutación local INSTANTÁNEA
    final rt = ref.watch(realtimeEventsProvider);
    _eventSub = rt.postEvents.listen((event) {
      if (event.businessId != null && event.businessId != businessId) return;
      _applyEvent(event);
    });

    ref.onDispose(() {
      _eventSub?.cancel();
      _eventSub = null;
    });

    return _fetch(businessId);
  }

  Future<List<Post>> _fetch(int businessId) async {
    final api = ref.read(apiClientProvider);
    try {
      final res = await api.get('/posts',
          queryParameters: {'business_id': businessId.toString()});
      return _parsePostsFromResponse(res);
    } catch (e) {
      debugPrint('myBusinessPosts fetch error: $e');
      return const [];
    }
  }

  /// Aplica un evento push del backend al estado local sin refetch.
  void _applyEvent(RealtimePostEvent event) {
    state.whenData((list) {
      switch (event.kind) {
        case PostEventKind.created:
          final newPost = Post.fromJson(event.data);
          if (!list.any((p) => p.id == newPost.id)) {
            state = AsyncData([newPost, ...list]);
          }
          break;
        case PostEventKind.updated:
          state = AsyncData([
            for (final p in list)
              if (p.id == event.postId)
                Post.fromJson({
                  ...event.data,
                  if (event.data['business'] == null && p.businessName != null)
                    'business': {
                      'id': p.businessId,
                      'name': p.businessName,
                      'profile_image': p.businessImageUrl,
                      'validated': p.businessVerified,
                    },
                })
              else
                p,
          ]);
          break;
        case PostEventKind.deleted:
          state = AsyncData(list.where((p) => p.id != event.postId).toList());
          break;
        case PostEventKind.liked:
          state = AsyncData([
            for (final p in list)
              if (p.id == event.postId)
                p.copyWith(
                    likesCount: (event.data['likes_count'] as num?)?.toInt() ??
                        (p.likesCount + 1))
              else
                p,
          ]);
          break;
        case PostEventKind.commented:
          ref.invalidateSelf();
          break;
      }
    });
  }

  /// Crea un post — todo via backend. Si hay media se sube como multipart.
  /// El backend se encarga de:
  /// - Subir el archivo al bucket de Supabase Storage
  /// - Insertar la fila en la tabla posts
  /// - Emitir el evento `post_created` por max-v-sockets
  Future<Post?> createPost({
    required String caption,
    required PostType postType,
    Uint8List? imageBytes,
    String? imageFileName,
    Uint8List? videoBytes,
    String? videoFileName,
    int? referenceId,
  }) async {
    final businessId = await ref.read(currentBusinessIdProvider.future);
    if (businessId == null) {
      debugPrint('createPost: no businessId — abort');
      return null;
    }

    final api = ref.read(apiClientProvider);

    try {
      dynamic res;
      // Si hay media: multipart
      if (imageBytes != null || videoBytes != null) {
        final files = <http.MultipartFile>[];
        if (imageBytes != null) {
          final name = imageFileName ?? 'image.jpg';
          files.add(http.MultipartFile.fromBytes(
            'image',
            imageBytes,
            filename: name,
            contentType: MediaType.parse(_guessContentType(name, 'image')),
          ));
        }
        if (videoBytes != null) {
          final name = videoFileName ?? 'video.mp4';
          files.add(http.MultipartFile.fromBytes(
            'video',
            videoBytes,
            filename: name,
            contentType: MediaType.parse(_guessContentType(name, 'video')),
          ));
        }
        res = await api.postForm(
          '/posts',
          fields: {
            'caption': caption,
            'business_id': businessId,
            'post_type': postType.apiValue,
            if (referenceId != null) 'reference_id': referenceId,
          },
          files: files,
        );
      } else {
        // Sin media: JSON normal
        res = await api.post('/posts', body: {
          'caption': caption,
          'business_id': businessId,
          'post_type': postType.apiValue,
          if (referenceId != null) 'reference_id': referenceId,
        });
      }

      final post = _parseSinglePost(res);
      if (post != null) {
        // Update optimista — el evento push del backend confirmará luego
        state.whenData((list) {
          if (!list.any((p) => p.id == post.id)) {
            state = AsyncData([post, ...list]);
          }
        });
      }
      return post;
    } catch (e, st) {
      debugPrint('createPost error: $e\n$st');
      return null;
    }
  }

  Future<bool> updatePost(int id,
      {String? caption,
      PostType? postType,
      String? imageUrl,
      String? videoUrl}) async {
    final api = ref.read(apiClientProvider);
    try {
      await api.patch('/posts/$id', body: {
        if (caption != null) 'caption': caption,
        if (postType != null) 'post_type': postType.apiValue,
        if (imageUrl != null) 'image_url': imageUrl,
        if (videoUrl != null) 'video_url': videoUrl,
      });
      // Optimistic local
      state.whenData((list) {
        state = AsyncData([
          for (final p in list)
            if (p.id == id)
              p.copyWith(
                caption: caption ?? p.caption,
                postType: postType ?? p.postType,
                imageUrl: imageUrl ?? p.imageUrl,
                videoUrl: videoUrl ?? p.videoUrl,
              )
            else
              p,
        ]);
      });
      return true;
    } catch (e) {
      debugPrint('updatePost error: $e');
      return false;
    }
  }

  Future<bool> deletePost(int id) async {
    final api = ref.read(apiClientProvider);
    try {
      await api.delete('/posts/$id');
      state.whenData((list) {
        state = AsyncData(list.where((p) => p.id != id).toList());
      });
      return true;
    } catch (e) {
      debugPrint('deletePost error: $e');
      return false;
    }
  }

  Future<void> likePost(int id) async {
    final api = ref.read(apiClientProvider);
    try {
      await api.post('/posts/$id/like', body: {});
      // El evento push actualizará el contador real
    } catch (e) {
      debugPrint('likePost error: $e');
    }
  }

  String _guessContentType(String filename, String kind) {
    final ext = filename.contains('.')
        ? filename.split('.').last.toLowerCase()
        : (kind == 'video' ? 'mp4' : 'jpg');
    switch (ext) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      case 'mp4':
        return 'video/mp4';
      case 'mov':
        return 'video/quicktime';
      case 'webm':
        return 'video/webm';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      default:
        return kind == 'video' ? 'video/mp4' : 'image/jpeg';
    }
  }
}

final myBusinessPostsProvider =
    AutoDisposeAsyncNotifierProvider<MyBusinessPostsNotifier, List<Post>>(
        MyBusinessPostsNotifier.new);

// ─────────────────────────────────────────────────────────────────────────────
// Posts de un negocio específico (para mostrar en su perfil público)
// ─────────────────────────────────────────────────────────────────────────────

final businessPostsProvider =
    FutureProvider.autoDispose.family<List<Post>, int>((ref, businessId) async {
  // Reactivo: si el backend emite un evento de post para este business,
  // refrescamos automáticamente.
  final rt = ref.watch(realtimeEventsProvider);
  final sub = rt.postEvents.listen((event) {
    if (event.businessId == businessId) {
      ref.invalidateSelf();
    }
  });
  ref.onDispose(sub.cancel);

  final api = ref.read(apiClientProvider);
  try {
    final res = await api.get('/posts',
        queryParameters: {'business_id': businessId.toString()});
    return _parsePostsFromResponse(res);
  } catch (e) {
    debugPrint('businessPostsProvider($businessId) error: $e');
    return const <Post>[];
  }
});
