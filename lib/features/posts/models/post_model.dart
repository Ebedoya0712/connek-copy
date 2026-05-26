import 'dart:convert';

/// Tipos de publicación que se pueden crear desde un negocio.
/// Mapea con la columna `post_type` (text) en la tabla `posts`.
enum PostType {
  post,        // Publicación libre (texto + imagen/video)
  servicio,    // Anuncia un servicio
  evento,      // Anuncia un evento
  promocion,   // Oferta / descuento
  portfolio,   // Trabajo realizado
  trabajo,     // Vacante
}

extension PostTypeX on PostType {
  String get apiValue {
    switch (this) {
      case PostType.post: return 'post';
      case PostType.servicio: return 'servicio';
      case PostType.evento: return 'evento';
      case PostType.promocion: return 'promocion';
      case PostType.portfolio: return 'portfolio';
      case PostType.trabajo: return 'trabajo';
    }
  }

  String get label {
    switch (this) {
      case PostType.post: return 'Publicación';
      case PostType.servicio: return 'Servicio';
      case PostType.evento: return 'Evento';
      case PostType.promocion: return 'Promoción';
      case PostType.portfolio: return 'Portafolio';
      case PostType.trabajo: return 'Trabajo';
    }
  }

  static PostType fromString(String? raw) {
    switch (raw?.toLowerCase()) {
      case 'servicio':
      case 'service':
        return PostType.servicio;
      case 'evento':
      case 'event':
        return PostType.evento;
      case 'promocion':
      case 'promo':
        return PostType.promocion;
      case 'portfolio':
        return PostType.portfolio;
      case 'trabajo':
      case 'job':
        return PostType.trabajo;
      case 'post':
      default:
        return PostType.post;
    }
  }
}

/// Modelo de una publicación en el feed Discover.
///
/// Refleja una fila de la tabla `posts` de Supabase con (opcionalmente) la
/// información del negocio dueño embebida vía JOIN.
class Post {
  final int id;
  final String caption;
  final String? imageUrl;
  final String? videoUrl;
  final int? businessId;
  final String? userId;
  final int? referenceId;
  final PostType postType;
  final int likesCount;
  final int commentsCount;
  final int sharesCount;
  final DateTime? createdAt;

  // Datos del negocio dueño (cuando vienen por JOIN)
  final String? businessName;
  final String? businessImageUrl;
  final bool businessVerified;

  const Post({
    required this.id,
    required this.caption,
    this.imageUrl,
    this.videoUrl,
    this.businessId,
    this.userId,
    this.referenceId,
    this.postType = PostType.post,
    this.likesCount = 0,
    this.commentsCount = 0,
    this.sharesCount = 0,
    this.createdAt,
    this.businessName,
    this.businessImageUrl,
    this.businessVerified = false,
  });

  bool get isVideo => (videoUrl ?? '').isNotEmpty;
  bool get hasMedia => isVideo || (imageUrl ?? '').isNotEmpty;

  factory Post.fromJson(Map<String, dynamic> json) {
    // El JOIN en supabase devuelve la relación como objeto anidado
    final biz = json['business'];
    Map<String, dynamic>? bizMap;
    if (biz is Map<String, dynamic>) {
      bizMap = biz;
    } else if (biz is List && biz.isNotEmpty && biz.first is Map) {
      bizMap = biz.first as Map<String, dynamic>;
    }

    return Post(
      id: (json['id'] as num).toInt(),
      caption: (json['caption'] ?? '').toString(),
      imageUrl: _stringOrNull(json['image_url']),
      videoUrl: _stringOrNull(json['video_url']),
      businessId: (json['business_id'] as num?)?.toInt(),
      userId: _stringOrNull(json['user_id']),
      referenceId: (json['reference_id'] as num?)?.toInt(),
      postType: PostTypeX.fromString(json['post_type']?.toString()),
      likesCount: (json['likes_count'] as num?)?.toInt() ?? 0,
      commentsCount: (json['comments_count'] as num?)?.toInt() ?? 0,
      sharesCount: (json['shares_count'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
      businessName: _stringOrNull(bizMap?['name']),
      businessImageUrl: _stringOrNull(bizMap?['profile_image']),
      businessVerified: bizMap?['validated'] == true,
    );
  }

  Map<String, dynamic> toInsertJson() {
    return {
      'caption': caption,
      if (imageUrl != null) 'image_url': imageUrl,
      if (videoUrl != null) 'video_url': videoUrl,
      if (businessId != null) 'business_id': businessId,
      if (userId != null) 'user_id': userId,
      if (referenceId != null) 'reference_id': referenceId,
      'post_type': postType.apiValue,
      'likes_count': likesCount,
    };
  }

  Map<String, dynamic> toUpdateJson() {
    return {
      'caption': caption,
      'image_url': imageUrl,
      'video_url': videoUrl,
      'post_type': postType.apiValue,
    };
  }

  Post copyWith({
    String? caption,
    String? imageUrl,
    String? videoUrl,
    PostType? postType,
    int? likesCount,
  }) {
    return Post(
      id: id,
      caption: caption ?? this.caption,
      imageUrl: imageUrl ?? this.imageUrl,
      videoUrl: videoUrl ?? this.videoUrl,
      businessId: businessId,
      userId: userId,
      referenceId: referenceId,
      postType: postType ?? this.postType,
      likesCount: likesCount ?? this.likesCount,
      commentsCount: commentsCount,
      sharesCount: sharesCount,
      createdAt: createdAt,
      businessName: businessName,
      businessImageUrl: businessImageUrl,
      businessVerified: businessVerified,
    );
  }

  static String? _stringOrNull(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    return s.isEmpty ? null : s;
  }

  /// Decodifica el campo `images` (a veces guardado como JSON string) en lista.
  static List<String> decodeImageList(dynamic raw) {
    if (raw == null) return const [];
    if (raw is List) return raw.map((e) => e.toString()).toList();
    if (raw is String) {
      final t = raw.trim();
      if (t.isEmpty || t == '[]') return const [];
      if (t.startsWith('[')) {
        try {
          final d = jsonDecode(t);
          if (d is List) return d.map((e) => e.toString()).toList();
        } catch (_) {}
      }
      return [t];
    }
    return const [];
  }
}
