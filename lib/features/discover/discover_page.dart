import 'dart:ui';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:connek_frontend/core/models/portfolio_project.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/portfolio_viewer.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ═══════════════════════════════════════════════════════════════════════════════
// POST CREATION UTILITY
// ═══════════════════════════════════════════════════════════════════════════════

/// Creates a post in the `posts` table. Call this after service/business/event
/// creation for automatic posts, or when a user manually creates a post.
Future<void> createDiscoverPost({
  required String type, // 'post' | 'service' | 'event' | 'business'
  required String title,
  String? description,
  String? imageUrl,
  int? businessId,
  int? referenceId, // service_id / event_id
}) async {
  try {
    final user = Supabase.instance.client.auth.currentUser;
    await Supabase.instance.client.from('posts').insert({
      'caption': description ?? '',
      'image_url': imageUrl,
      'business_id': businessId,
      'user_id': user?.id,
      'reference_id': referenceId,
      'likes_count': 0,
    });
  } catch (e) {
    debugPrint('createDiscoverPost error: $e');
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// DATA MODELS
// ═══════════════════════════════════════════════════════════════════════════════

enum DiscoverPostType {
  servicio,
  evento,
  trabajo,
  promocion,
  portfolio,
  sugerencia, // Full-width "Visita este negocio" business suggestion card
}

extension DiscoverPostTypeX on DiscoverPostType {
  String get label {
    switch (this) {
      case DiscoverPostType.servicio:
        return 'Servicio';
      case DiscoverPostType.evento:
        return 'Evento';
      case DiscoverPostType.trabajo:
        return 'Trabajo';
      case DiscoverPostType.promocion:
        return 'Promocion';
      case DiscoverPostType.portfolio:
        return 'Portfolio';
      case DiscoverPostType.sugerencia:
        return 'Negocio';
    }
  }

  List<Color> get gradient {
    switch (this) {
      case DiscoverPostType.servicio:
        return const [CkColors.info500, CkColors.info600];
      case DiscoverPostType.evento:
        return const [CkColors.warning500, CkColors.warning600];
      case DiscoverPostType.trabajo:
        return const [CkColors.success500, CkColors.success600];
      case DiscoverPostType.promocion:
        return const [CkColors.secondary500, CkColors.secondary600];
      case DiscoverPostType.portfolio:
        return const [CkColors.secondary500, CkColors.secondary600];
      case DiscoverPostType.sugerencia:
        return const [CkColors.info500, CkColors.info600];
    }
  }

  IconData get icon {
    switch (this) {
      case DiscoverPostType.servicio:
        return HugeIcons.strokeRoundedBriefcase01;
      case DiscoverPostType.evento:
        return HugeIcons.strokeRoundedCalendar03;
      case DiscoverPostType.trabajo:
        return HugeIcons.strokeRoundedJobSearch;
      case DiscoverPostType.promocion:
        return HugeIcons.strokeRoundedDiscount;
      case DiscoverPostType.portfolio:
        return HugeIcons.strokeRoundedImage01;
      case DiscoverPostType.sugerencia:
        return HugeIcons.strokeRoundedStore01;
    }
  }
}

class DiscoverPost {
  final String id;
  final int? businessId;
  final String businessName;
  final String businessInitial;
  final String category;
  final bool verified;
  final String timeAgo;
  final DiscoverPostType postType;
  final String description;
  final String? imageUrl;
  final String? videoUrl;
  final String? price;
  final String ctaLabel;
  final int likes;
  final int comments;
  final int shares;
  final List<Color> avatarGradient;
  final List<Color> bannerGradient;
  final List<String>? mediaUrls;

  const DiscoverPost({
    required this.id,
    this.businessId,
    required this.businessName,
    required this.businessInitial,
    required this.category,
    required this.verified,
    required this.timeAgo,
    required this.postType,
    required this.description,
    this.imageUrl,
    this.videoUrl,
    this.price,
    required this.ctaLabel,
    required this.likes,
    required this.comments,
    required this.shares,
    required this.avatarGradient,
    required this.bannerGradient,
    this.mediaUrls,
  });

  bool get isVideo => videoUrl != null;
}

// ═══════════════════════════════════════════════════════════════════════════════
// MOCK DATA
// ═══════════════════════════════════════════════════════════════════════════════

final kDiscoverPosts = <DiscoverPost>[
  const DiscoverPost(
    id: 'disc_001',
    businessName: 'Bella Nails Studio',
    businessInitial: 'B',
    category: 'Belleza',
    verified: true,
    timeAgo: '25 min',
    postType: DiscoverPostType.servicio,
    imageUrl:
        'https://images.unsplash.com/photo-1604654894610-df63bc536371?w=800&q=80',
    description:
        'Uñas de gel con diseño personalizado. Más de 200 diseños disponibles. Incluye limado, cuticulado y esmaltado en gel de larga duración (3-4 semanas).\n\nReserva tu cita y recibe un 15% OFF en tu primera visita.',
    price: '\$35',
    ctaLabel: 'Reservar',
    likes: 342,
    comments: 47,
    shares: 23,
    avatarGradient: [CkColors.secondary500, CkColors.secondary600],
    bannerGradient: [CkColors.secondary800, CkColors.secondary500],
  ),
  const DiscoverPost(
    id: 'disc_002',
    businessName: 'TechFix Pro',
    businessInitial: 'T',
    category: 'Tecnología',
    verified: true,
    timeAgo: '1h',
    postType: DiscoverPostType.promocion,
    imageUrl:
        'https://images.unsplash.com/photo-1621330396173-e41b1cafd17f?w=800&q=80',
    description:
        'OFERTA RELÁMPAGO: Reparación de pantalla iPhone 15 por solo \$89.99 (regular \$129.99). Pantalla original + garantía 6 meses. Servicio express en 45 minutos.',
    price: '\$89.99',
    ctaLabel: 'Contactar',
    likes: 521,
    comments: 89,
    shares: 67,
    avatarGradient: [CkColors.info500, CkColors.info700],
    bannerGradient: [CkColors.info900, CkColors.info500],
  ),
  const DiscoverPost(
    id: 'disc_003',
    businessName: 'Sabor Criollo',
    businessInitial: 'S',
    category: 'Restaurante',
    verified: false,
    timeAgo: '2h',
    postType: DiscoverPostType.evento,
    imageUrl:
        'https://images.unsplash.com/photo-1555396273-367ea4eb4db5?w=800&q=80',
    description:
        'Este sábado celebramos nuestro 5to aniversario con música en vivo y menú degustación de 7 tiempos.\n\nFecha: Sábado 5 de abril, 7:00 PM\nPlazas limitadas a 60 personas.',
    price: '\$75 por persona',
    ctaLabel: 'Reservar',
    likes: 198,
    comments: 34,
    shares: 45,
    avatarGradient: [CkColors.warning500, CkColors.warning600],
    bannerGradient: [CkColors.warning800, CkColors.warning500],
  ),
  const DiscoverPost(
    id: 'disc_004',
    businessName: 'FitZone Gym',
    businessInitial: 'F',
    category: 'Fitness',
    verified: true,
    timeAgo: '3h',
    postType: DiscoverPostType.trabajo,
    imageUrl:
        'https://images.unsplash.com/photo-1534438327276-14e5300c3a48?w=800&q=80',
    description:
        'Buscamos Personal Trainer certificado.\n\nRequisitos:\n• Certificación ACE, NASM o equivalente\n• 2+ años de experiencia\n\nOfrecemos salario base + comisiones + membresía gratuita.',
    ctaLabel: 'Aplicar',
    likes: 87,
    comments: 29,
    shares: 41,
    avatarGradient: [CkColors.success500, CkColors.success600],
    bannerGradient: [CkColors.success800, CkColors.success500],
  ),
  const DiscoverPost(
    id: 'disc_005',
    businessName: 'Studio Atlas',
    businessInitial: 'A',
    category: 'Arquitectura',
    verified: true,
    timeAgo: '4h',
    postType: DiscoverPostType.portfolio,
    imageUrl:
        'https://images.unsplash.com/photo-1600585154340-be6161a56a0c?w=800&q=80',
    description:
        'Proyecto completado: Remodelación total de apartamento. 1,200 sq ft transformados en un espacio moderno con diseño minimalista y materiales premium.',
    ctaLabel: 'Ver Portfolio',
    likes: 456,
    comments: 62,
    shares: 38,
    avatarGradient: [CkColors.secondary500, CkColors.secondary600],
    bannerGradient: [CkColors.secondary900, CkColors.secondary500],
  ),
  const DiscoverPost(
    id: 'disc_006',
    businessName: 'Bloom Beauty Co.',
    businessInitial: 'B',
    category: 'Belleza',
    verified: true,
    timeAgo: '5h',
    postType: DiscoverPostType.servicio,
    imageUrl:
        'https://images.unsplash.com/photo-1560066984-138dadb4c035?w=800&q=80',
    description:
        'Nuevo servicio de microblading de cejas con técnica hair stroke. Resultados naturales que duran hasta 18 meses. Incluye consulta + retoque a las 6 semanas.',
    price: '\$250',
    ctaLabel: 'Reservar',
    likes: 278,
    comments: 53,
    shares: 31,
    avatarGradient: [CkColors.secondary700, CkColors.secondary600],
    bannerGradient: [CkColors.secondary800, CkColors.secondary600],
  ),
  const DiscoverPost(
    id: 'disc_007',
    businessName: 'Healing Massage',
    businessInitial: 'H',
    category: 'Bienestar',
    verified: true,
    timeAgo: '6h',
    postType: DiscoverPostType.servicio,
    imageUrl:
        'https://images.unsplash.com/photo-1544161515-4ab6ce6db874?w=800&q=80',
    description:
        'Masaje terapéutico de tejido profundo. Ideal para aliviar tensión muscular, dolor de espalda y estrés. Sesiones de 60 y 90 minutos disponibles.',
    price: '\$80',
    ctaLabel: 'Reservar',
    likes: 189,
    comments: 22,
    shares: 15,
    avatarGradient: [CkColors.success500, CkColors.success600],
    bannerGradient: [CkColors.success900, CkColors.success500],
  ),
  // Video posts with real free stock videos
  const DiscoverPost(
    id: 'disc_008',
    businessName: 'Island Motors',
    businessInitial: 'I',
    category: 'Automotriz',
    verified: true,
    timeAgo: '8h',
    postType: DiscoverPostType.promocion,
    videoUrl:
        'https://flutter.github.io/assets-for-api-docs/assets/videos/butterfly.mp4',
    description:
        'Detailing completo para tu vehículo. Lavado exterior e interior, pulido, encerado y protección cerámica.\n\nPromoción: Paquete Premium a \$149 (regular \$199).',
    price: '\$149',
    ctaLabel: 'Reservar',
    likes: 612,
    comments: 78,
    shares: 92,
    avatarGradient: [CkColors.error500, CkColors.error600],
    bannerGradient: [CkColors.error800, CkColors.error500],
  ),
  // More video content
  const DiscoverPost(
    id: 'disc_009',
    businessName: 'Urban Barber Co.',
    businessInitial: 'U',
    category: 'Barbería',
    verified: true,
    timeAgo: '12h',
    postType: DiscoverPostType.servicio,
    videoUrl:
        'https://cdn.pixabay.com/video/2020/07/30/45362-446803981_large.mp4',
    description:
        'Corte clásico + barba + diseño. Nuestros barberos tienen más de 10 años de experiencia. Agenda tu cita y disfruta la experiencia Urban.',
    price: '\$25',
    ctaLabel: 'Reservar',
    likes: 445,
    comments: 56,
    shares: 33,
    avatarGradient: [CkColors.primary500, CkColors.primary600],
    bannerGradient: [CkColors.primary900, CkColors.primary500],
  ),
  const DiscoverPost(
    id: 'disc_010',
    businessName: 'Café Montréal',
    businessInitial: 'C',
    category: 'Restaurante',
    verified: true,
    timeAgo: '1d',
    postType: DiscoverPostType.evento,
    imageUrl:
        'https://images.unsplash.com/photo-1501339847302-ac426a4a7cbb?w=800&q=80',
    description:
        'Noche de jazz este viernes. Artistas locales, cocktails artesanales y la mejor comida fusión. Reserva ya, cupos limitados.',
    price: '\$45',
    ctaLabel: 'Reservar',
    likes: 312,
    comments: 41,
    shares: 28,
    avatarGradient: [CkColors.warning500, CkColors.warning500],
    bannerGradient: [CkColors.warning900, CkColors.warning500],
  ),
  const DiscoverPost(
    id: 'disc_011',
    businessName: 'GreenClean Pro',
    businessInitial: 'G',
    category: 'Limpieza',
    verified: false,
    timeAgo: '1d',
    postType: DiscoverPostType.promocion,
    imageUrl:
        'https://images.unsplash.com/photo-1581578731548-c64695cc6952?w=800&q=80',
    description:
        'Limpieza profunda residencial con productos eco-friendly. Primera limpieza con 30% de descuento. Incluye cocina, baños, habitaciones y áreas comunes.',
    price: '\$120',
    ctaLabel: 'Contactar',
    likes: 156,
    comments: 18,
    shares: 22,
    avatarGradient: [CkColors.success500, CkColors.success600],
    bannerGradient: [CkColors.success900, CkColors.success500],
  ),
  const DiscoverPost(
    id: 'disc_012',
    businessName: 'Digital Studio MX',
    businessInitial: 'D',
    category: 'Diseño',
    verified: true,
    timeAgo: '2d',
    postType: DiscoverPostType.portfolio,
    videoUrl:
        'https://cdn.pixabay.com/video/2021/04/06/69898-536209744_large.mp4',
    description:
        'Nuestro último proyecto: Branding completo para startup fintech. Logo, paleta de colores, tipografía, papelería y manual de marca.',
    ctaLabel: 'Ver Portfolio',
    likes: 678,
    comments: 89,
    shares: 54,
    avatarGradient: [CkColors.secondary500, CkColors.secondary600],
    bannerGradient: [CkColors.secondary800, CkColors.secondary500],
  ),
  const DiscoverPost(
    id: 'disc_013',
    businessName: 'Yoga Life Studio',
    businessInitial: 'Y',
    category: 'Bienestar',
    verified: true,
    timeAgo: '2d',
    postType: DiscoverPostType.servicio,
    imageUrl:
        'https://images.unsplash.com/photo-1506126613408-eca07ce68773?w=800&q=80',
    description:
        'Clases de yoga para todos los niveles. Hatha, Vinyasa y Restaurativo. Primera clase gratis para nuevos estudiantes. Horarios flexibles de lunes a sábado.',
    price: '\$15 por clase',
    ctaLabel: 'Reservar',
    likes: 234,
    comments: 31,
    shares: 19,
    avatarGradient: [CkColors.success500, CkColors.success600],
    bannerGradient: [CkColors.success800, CkColors.success500],
  ),
  const DiscoverPost(
    id: 'disc_014',
    businessName: 'Pet Care Montréal',
    businessInitial: 'P',
    category: 'Mascotas',
    verified: true,
    timeAgo: '3d',
    postType: DiscoverPostType.servicio,
    imageUrl:
        'https://images.unsplash.com/photo-1587300003388-59208cc962cb?w=800&q=80',
    description:
        'Guardería y paseo de mascotas. Tu peludo en las mejores manos mientras trabajas. Incluye fotos y videos del día. Servicio de recogida a domicilio.',
    price: '\$30/día',
    ctaLabel: 'Reservar',
    likes: 567,
    comments: 72,
    shares: 48,
    avatarGradient: [CkColors.secondary500, CkColors.secondary400],
    bannerGradient: [CkColors.secondary900, CkColors.secondary500],
  ),
];

// ═══════════════════════════════════════════════════════════════════════════════
// FILTER CATEGORIES
// ═══════════════════════════════════════════════════════════════════════════════

enum DiscoverFilter {
  todos,
  negocios,
  servicios,
  eventos,
  trabajos,
  promociones,
}

extension DiscoverFilterX on DiscoverFilter {
  String get label {
    switch (this) {
      case DiscoverFilter.todos:
        return 'Todos';
      case DiscoverFilter.negocios:
        return 'Negocios';
      case DiscoverFilter.servicios:
        return 'Servicios';
      case DiscoverFilter.eventos:
        return 'Eventos';
      case DiscoverFilter.trabajos:
        return 'Trabajos';
      case DiscoverFilter.promociones:
        return 'Promociones';
    }
  }

  bool matches(DiscoverPostType type) {
    // Business suggestion cards always visible regardless of filter
    if (type == DiscoverPostType.sugerencia) return true;
    switch (this) {
      case DiscoverFilter.todos:
        return true;
      case DiscoverFilter.negocios:
        return type == DiscoverPostType.sugerencia ||
            type == DiscoverPostType.portfolio;
      case DiscoverFilter.servicios:
        return type == DiscoverPostType.servicio;
      case DiscoverFilter.eventos:
        return type == DiscoverPostType.evento;
      case DiscoverFilter.trabajos:
        return type == DiscoverPostType.trabajo;
      case DiscoverFilter.promociones:
        return type == DiscoverPostType.promocion;
    }
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// REAL DATA PROVIDER
// ═══════════════════════════════════════════════════════════════════════════════

final discoverPostsProvider = FutureProvider<List<DiscoverPost>>((ref) async {
  final db = Supabase.instance.client;
  final posts = <DiscoverPost>[];
  final rng = Random();

  final gradients = [
    [CkColors.primary500, CkColors.primary700],
    [CkColors.info500, CkColors.info600],
    [CkColors.success500, CkColors.success600],
    [CkColors.warning500, CkColors.warning600],
    [CkColors.error500, CkColors.error600],
    [CkColors.secondary500, CkColors.secondary600],
  ];

  String? resolveImage(String? raw, {String bucket = 'business', dynamic id}) {
    if (raw == null || raw.isEmpty) return null;
    final trimmed = raw.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://'))
      return trimmed;
    if (trimmed.startsWith('assets/')) return null;
    // Storage path
    var storagePath = trimmed;
    while (storagePath.startsWith('/')) storagePath = storagePath.substring(1);
    final idInt = id is int ? id : int.tryParse(id?.toString() ?? '');
    if (!storagePath.contains('/') && idInt != null && idInt > 0) {
      storagePath = '$idInt/$storagePath';
    }
    return db.storage.from(bucket).getPublicUrl(storagePath);
  }

  String timeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';
    return DateFormat('dd MMM').format(dt);
  }

  // ── Posts manualmente creados — aparecerán PRIMERO en el feed ──────────────
  final List<DiscoverPost> manualPosts = [];

  try {
    // 1) Fetch raw posts (sin depender de FK declarada)
    final userPosts = await db
        .from('posts')
        .select('*')
        .order('created_at', ascending: false)
        .limit(50);

    debugPrint(
      '🔥 Discover: posts query returned ${(userPosts as List).length} rows',
    );

    if (userPosts.isNotEmpty) {
      // 2) Cargar businesses dueños en una sola query
      final bizIds = userPosts
          .map((p) => (p['business_id'] as num?)?.toInt())
          .whereType<int>()
          .toSet()
          .toList();

      Map<int, Map<String, dynamic>> bizById = {};
      if (bizIds.isNotEmpty) {
        try {
          final bizRows = await db
              .from('business')
              .select('id, name, profile_image, validated')
              .inFilter('id', bizIds);
          for (final b in (bizRows as List)) {
            final id = (b['id'] as num?)?.toInt();
            if (id != null) bizById[id] = Map<String, dynamic>.from(b);
          }
        } catch (e) {
          debugPrint('🔥 Discover: error fetching businesses for posts: $e');
        }
      }

      for (final p in userPosts) {
        final imgUrl = p['image_url']?.toString();
        final videoUrl = p['video_url']?.toString();
        final bizId = (p['business_id'] as num?)?.toInt();
        final biz = bizId != null ? bizById[bizId] : null;

        final bizName = biz?['name']?.toString() ?? 'Negocio';
        final bizInitial = bizName.isNotEmpty ? bizName[0].toUpperCase() : 'N';
        final verified = biz?['validated'] == true;

        // Resolver imagen del business (avatar)
        String? bizImg;
        final rawImg = biz?['profile_image']?.toString();
        if (rawImg != null && rawImg.isNotEmpty) {
          final t = rawImg.trim();
          if (t.startsWith('http://') || t.startsWith('https://')) {
            bizImg = t;
          } else if (!t.startsWith('assets/') && bizId != null && bizId > 0) {
            var sp = t;
            while (sp.startsWith('/')) {
              sp = sp.substring(1);
            }
            if (!sp.contains('/')) sp = '$bizId/$sp';
            bizImg = db.storage.from('business').getPublicUrl(sp);
          }
        }

        // Mapear post_type → DiscoverPostType
        final rawType = p['post_type']?.toString().toLowerCase() ?? 'post';
        DiscoverPostType pt;
        switch (rawType) {
          case 'evento':
          case 'event':
            pt = DiscoverPostType.evento;
            break;
          case 'servicio':
          case 'service':
            pt = DiscoverPostType.servicio;
            break;
          case 'promocion':
          case 'promo':
            pt = DiscoverPostType.promocion;
            break;
          case 'trabajo':
          case 'job':
            pt = DiscoverPostType.trabajo;
            break;
          case 'portfolio':
            pt = DiscoverPostType.portfolio;
            break;
          default:
            // Posts genéricos (post_type='post') — los mostramos como portfolio
            // porque visualmente son contenido del negocio
            pt = DiscoverPostType.portfolio;
        }

        final grad = gradients[rng.nextInt(gradients.length)];

        // El image_url ya viene como URL completa porque createPost usa
        // getPublicUrl al subir. Si por alguna razón es un path, lo normalizamos.
        String? finalImg = imgUrl;
        if (imgUrl != null && imgUrl.isNotEmpty && !imgUrl.startsWith('http')) {
          var sp = imgUrl;
          while (sp.startsWith('/')) {
            sp = sp.substring(1);
          }
          finalImg = db.storage.from('business').getPublicUrl(sp);
        }

        manualPosts.add(
          DiscoverPost(
            id: 'post_${p['id']}',
            businessId: bizId,
            businessName: bizName,
            businessInitial: bizInitial,
            category: pt.label,
            verified: verified,
            timeAgo: timeAgo(
              DateTime.tryParse(p['created_at']?.toString() ?? '') ??
                  DateTime.now(),
            ),
            postType: pt,
            description: p['caption']?.toString() ?? '',
            imageUrl: finalImg, // Do not fallback to bizImg to ensure we only show real media
            videoUrl: videoUrl != null && videoUrl.isNotEmpty ? videoUrl : null,
            ctaLabel: 'Ver',
            likes: (p['likes_count'] as num?)?.toInt() ?? 0,
            comments: (p['comments_count'] as num?)?.toInt() ?? 0,
            shares: (p['shares_count'] as num?)?.toInt() ?? 0,
            avatarGradient: grad,
            bannerGradient: grad,
          ),
        );
      }
      debugPrint('🔥 Discover: mapped ${manualPosts.length} manual posts');
    }
  } catch (e, st) {
    debugPrint('🔥 Discover: error loading posts table: $e');
    debugPrint('$st');
  }

  posts.addAll(manualPosts);

  try {
    // Same table names as search: 'business' + 'services' (plural)
    final businesses = await db
        .from('business')
        .select(
          'id, name, description, profile_image, validated, images, services(id, name, description, price_cents, profile_image)',
        )
        .limit(100);

    for (final b in (businesses as List)) {
      final bizId = (b['id'] as num?)?.toInt();
      final bizName = (b['name'] ?? '').toString();
      if (bizName.isEmpty) continue;

      // Resolve business image exactly like search does
      String? imageUrl;
      final rawImg = b['profile_image']?.toString();
      if (rawImg != null && rawImg.isNotEmpty) {
        final trimmed = rawImg.trim();
        if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
          imageUrl = trimmed;
        } else if (!trimmed.startsWith('assets/')) {
          var storagePath = trimmed;
          while (storagePath.startsWith('/'))
            storagePath = storagePath.substring(1);
          if (!storagePath.contains('/') && bizId != null && bizId > 0) {
            storagePath = '$bizId/$storagePath';
          }
          imageUrl = db.storage.from('business').getPublicUrl(storagePath);
        }
      }

      // Add business as a full-width "Visita este negocio" suggestion card
      posts.add(
        DiscoverPost(
          id: 'biz_$bizId',
          businessId: bizId,
          businessName: bizName,
          businessInitial: bizName[0],
          category: 'Negocio',
          verified: b['validated'] == true,
          timeAgo: 'Verificado',
          postType: DiscoverPostType.sugerencia,
          description: b['description']?.toString() ?? bizName,
          imageUrl: imageUrl,
          ctaLabel: 'Ver Perfil',
          likes: rng.nextInt(100) + 10,
          comments: rng.nextInt(20),
          shares: rng.nextInt(10),
          avatarGradient: gradients[rng.nextInt(gradients.length)],
          bannerGradient: gradients[rng.nextInt(gradients.length)],
        ),
      );

      // Add portfolio projects as cards
      final portfolioProjects = PortfolioProject.parseList(b['images']);
      debugPrint(
          '📸 Biz $bizId ($bizName): ${portfolioProjects.length} projects, '
          'media counts = ${portfolioProjects.map((p) => p.media.length).toList()}');
      for (final project in portfolioProjects) {
        if (project.media.isEmpty) continue;

        String resolveMediaUrl(String path) {
          if (path.startsWith('http://') || path.startsWith('https://')) {
            return path;
          }
          var p = path;
          while (p.startsWith('/')) p = p.substring(1);
          if (!p.contains('/') && bizId != null && bizId > 0) {
            p = '$bizId/$p';
          }
          return db.storage.from('business').getPublicUrl(p);
        }

        final resolvedMedia =
            project.media.map(resolveMediaUrl).toList();
        
        final firstMedia = resolvedMedia.first;
        final isVideo = firstMedia.toLowerCase().endsWith('.mp4') || 
                        firstMedia.toLowerCase().endsWith('.mov');

        posts.add(DiscoverPost(
          id: 'portfolio_${project.id}',
          businessId: bizId,
          businessName: bizName,
          businessInitial: bizName[0],
          category: 'Portfolio',
          verified: b['validated'] == true,
          timeAgo: 'Proyecto',
          postType: DiscoverPostType.portfolio,
          description: project.title?.isNotEmpty == true
              ? project.title!
              : project.description ?? bizName,
          imageUrl: isVideo ? null : firstMedia,
          videoUrl: isVideo ? firstMedia : null,
          mediaUrls: resolvedMedia,
          ctaLabel: 'Contactar',
          likes: rng.nextInt(40) + 5,
          comments: rng.nextInt(8),
          shares: rng.nextInt(4),
          avatarGradient: [CkColors.primary500, CkColors.primary700],
          bannerGradient: [CkColors.primary500, CkColors.primary700],
        ));
      }

      // Add each service as a separate post (using business image as fallback)
      final svcs = b['services'];
      if (svcs is List) {
        for (final s in svcs) {
          final svcName = (s['name'] ?? '').toString();
          if (svcName.isEmpty) continue;
          final svcPrice =
              (s['price_cents'] as num?)?.toDouble() ??
              (s['price'] as num?)?.toDouble();

          // Service image: try service's own image only, no fallback to business avatar
          String? svcImageUrl;
          final svcRawImg = s['profile_image']?.toString();
          if (svcRawImg != null && svcRawImg.isNotEmpty) {
            final trimmed = svcRawImg.trim();
            if (trimmed.startsWith('http://') ||
                trimmed.startsWith('https://')) {
              svcImageUrl = trimmed;
            } else if (!trimmed.startsWith('assets/')) {
              var sp = trimmed;
              while (sp.startsWith('/')) sp = sp.substring(1);
              // Try service-specific path: bizId/services/svcId/filename
              final svcId = (s['id'] as num?)?.toInt();
              if (!sp.contains('/') &&
                  bizId != null &&
                  bizId > 0 &&
                  svcId != null) {
                sp = '$bizId/services/$svcId/$sp';
              } else if (!sp.contains('/') && bizId != null && bizId > 0) {
                sp = '$bizId/$sp';
              }
              svcImageUrl = db.storage.from('business').getPublicUrl(sp);
            }
          }

          posts.add(
            DiscoverPost(
              id: 'svc_${s['id']}',
              businessId: bizId,
              businessName: bizName,
              businessInitial: bizName[0],
              category: 'Servicio',
              verified: b['validated'] == true,
              timeAgo: 'Nuevo',
              postType: DiscoverPostType.servicio,
              description: s['description']?.toString() ?? svcName,
              imageUrl: svcImageUrl,
              price: svcPrice != null && svcPrice > 0
                  ? '\$${(s['price_cents'] != null ? svcPrice / 100 : svcPrice).toStringAsFixed(2)}'
                  : null,
              ctaLabel: 'Reservar',
              likes: rng.nextInt(50) + 5,
              comments: rng.nextInt(10),
              shares: rng.nextInt(5),
              avatarGradient: gradients[rng.nextInt(gradients.length)],
              bannerGradient: gradients[rng.nextInt(gradients.length)],
            ),
          );
        }
      }
    }
  } catch (e) {
    debugPrint('Discover: Error loading data: $e');
  }

  // Si no hay nada de Supabase (posts ni businesses), usamos mock para no
  // mostrar pantalla en blanco. Una vez que hay AL MENOS un post real, no
  // mezclamos con mock.
  if (posts.isEmpty) {
    debugPrint('🔥 Discover: no real data, using mock');
    return kDiscoverPosts;
  }

  // ── Layout final del feed ───────────────────────────────────────────────────
  // 1. Posts manuales del usuario PRIMERO (orden de creación)
  // 2. Después: contenido sintetizado (servicios) + sugerencias de negocios
  //    interleaved cada 6 items.
  final businessSuggestions = posts
      .where((p) => p.postType == DiscoverPostType.sugerencia)
      .toList();
  final synthesizedContent = posts
      .where(
        (p) =>
            p.postType != DiscoverPostType.sugerencia &&
            !p.id.startsWith('post_'),
      )
      .toList();
  synthesizedContent.shuffle(rng);

  final result = <DiscoverPost>[];

  // Primero los posts manuales — siempre arriba
  result.addAll(manualPosts);

  // Después contenido sintetizado, interleaved con suggestions
  int bizIdx = 0;
  for (int i = 0; i < synthesizedContent.length; i++) {
    result.add(synthesizedContent[i]);
    if ((i + 1) % 6 == 0 && bizIdx < businessSuggestions.length) {
      result.add(businessSuggestions[bizIdx++]);
    }
  }
  while (bizIdx < businessSuggestions.length) {
    result.add(businessSuggestions[bizIdx++]);
  }

  debugPrint(
    '🔥 Discover: feed = ${manualPosts.length} manual + ${synthesizedContent.length} services + ${businessSuggestions.length} suggestions',
  );
  return result;
});

// ═══════════════════════════════════════════════════════════════════════════════
// DISCOVER PAGE
// ═══════════════════════════════════════════════════════════════════════════════

class DiscoverPage extends ConsumerStatefulWidget {
  const DiscoverPage({super.key});

  static const double _topPadding = 90.0;

  @override
  ConsumerState<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends ConsumerState<DiscoverPage> {
  DiscoverFilter _activeFilter = DiscoverFilter.todos;
  bool _isRefreshing = false;

  List<DiscoverPost> _filterPosts(List<DiscoverPost> all) {
    if (_activeFilter == DiscoverFilter.todos) return all;
    return all.where((p) => _activeFilter.matches(p.postType)).toList();
  }

  Future<void> _onRefresh() async {
    setState(() => _isRefreshing = true);
    ref.invalidate(discoverPostsProvider);
    await ref.read(discoverPostsProvider.future);
    if (mounted) setState(() => _isRefreshing = false);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final postsAsync = ref.watch(discoverPostsProvider);
    final allPosts = postsAsync.valueOrNull ?? kDiscoverPosts;
    final posts = _filterPosts(allPosts);
    final width = MediaQuery.of(context).size.width;
    final isDesktop = width >= 900;

    return Material(
      color: isDark ? CkBnk.bnk1 : CkColors.neutral50,
      child: Stack(
        children: [
          ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(
              dragDevices: {
                PointerDeviceKind.touch,
                PointerDeviceKind.mouse,
                PointerDeviceKind.trackpad,
              },
            ),
            child: isDesktop
                ? _buildDesktop(context, isDark, posts, allPosts)
                : _buildMobile(context, isDark, posts),
          ),
          // ── FAB "Hacer un post" ─────────────────────────────────────
          Positioned(
            bottom: 28 + MediaQuery.of(context).padding.bottom,
            right: 20,
            child: _PostFAB(
              isDark: isDark,
              onPosted: () {
                ref.invalidate(discoverPostsProvider);
              },
            ),
          ),
        ],
      ),
    );
  }

  // ── DESKTOP ─────────────────────────────────────────────────────────────────

  Widget _buildDesktop(
    BuildContext context,
    bool isDark,
    List<DiscoverPost> posts,
    List<DiscoverPost> allPosts,
  ) {
    final businesses = allPosts
        .where((p) => p.postType == DiscoverPostType.sugerencia)
        .toList();
    final contentPosts = posts
        .where((p) => p.postType != DiscoverPostType.sugerencia)
        .toList();
    final bgCard = isDark ? CkBnk.bnk2 : CkColors.neutral0;
    final borderColor = isDark
        ? CkColors.neutral700
        : CkColors.neutral200;
    final textPrimary = isDark ? CkColors.neutral0 : CkColors.neutral900;
    final textMuted = isDark
        ? CkColors.neutral400
        : CkColors.neutral500;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Left sidebar ─────────────────────────────────────────────
        SizedBox(
          width: 280,
          child: Container(
            decoration: BoxDecoration(
              color: bgCard,
              border: Border(right: BorderSide(color: borderColor, width: 1)),
            ),
            child: ListView(
              padding: EdgeInsets.only(
                top: DiscoverPage._topPadding,
                bottom: 40,
              ),
              children: [
                // Title
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: Text(
                    'Descubre',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: textPrimary,
                    ),
                  ),
                ),

                // Vertical filter list
                ...DiscoverFilter.values.map((f) {
                  final active = _activeFilter == f;
                  return GestureDetector(
                    onTap: () {
                      if (_activeFilter != f) setState(() => _activeFilter = f);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      margin: const EdgeInsets.fromLTRB(12, 2, 12, 2),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: active
                            ? CkColors.info500.withOpacity(0.12)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: active
                                  ? CkColors.info500
                                  : Colors.transparent,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            f.label,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 14,
                              fontWeight: active
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: active
                                  ? CkColors.info500
                                  : textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),

                const SizedBox(height: 24),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Text(
                    'Negocios',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                      color: textMuted,
                    ),
                  ),
                ),

                // Business suggestion cards (compact)
                if (businesses.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Text(
                      'Cargando negocios...',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: textMuted),
                    ),
                  )
                else
                  ...businesses.map(
                    (b) => _DesktopBizTile(
                      post: b,
                      isDark: isDark,
                      textPrimary: textPrimary,
                      textMuted: textMuted,
                    ),
                  ),
              ],
            ),
          ),
        ),

        // ── Main feed ────────────────────────────────────────────────
        Expanded(
          child: RefreshIndicator(
            onRefresh: _onRefresh,
            color: CkColors.info500,
            child: contentPosts.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(60),
                      child: Text(
                        'No hay publicaciones en esta categoría',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 15,
                          color: textMuted,
                        ),
                      ),
                    ),
                  )
                : GridView.builder(
                    padding: EdgeInsets.only(
                      top: DiscoverPage._topPadding,
                      left: 24,
                      right: 24,
                      bottom: 40,
                    ),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 16,
                          mainAxisSpacing: 16,
                          childAspectRatio: 0.72,
                        ),
                    itemCount: contentPosts.length,
                    itemBuilder: (context, index) {
                      final post = contentPosts[index];
                      return _DesktopFeedCard(
                        key: ValueKey('desk_${post.id}'),
                        post: post,
                        isDark: isDark,
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  // ── MOBILE ──────────────────────────────────────────────────────────────────

  Widget _buildMobile(
    BuildContext context,
    bool isDark,
    List<DiscoverPost> posts,
  ) {
    return RefreshIndicator(
      onRefresh: _onRefresh,
      color: CkColors.info500,
      backgroundColor: isDark ? CkBnk.bnk2 : CkColors.neutral0,
      displacement: DiscoverPage._topPadding + 20,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(
                top: DiscoverPage._topPadding,
                left: 20,
                right: 20,
                bottom: 4,
              ),
              child: Text(
                'Descubre',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral900,
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 48,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: DiscoverFilter.values.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final filter = DiscoverFilter.values[index];
                  final isActive = filter == _activeFilter;
                  return _FilterChip(
                    label: filter.label,
                    isActive: isActive,
                    isDark: isDark,
                    onTap: () {
                      if (_activeFilter != filter) {
                        setState(() => _activeFilter = filter);
                      }
                    },
                  );
                },
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 8)),
          if (posts.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Text(
                  'No hay publicaciones en esta categoría',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 15,
                    color: isDark
                        ? CkColors.neutral400
                        : CkColors.neutral500,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate((context, index) {
                if (index >= posts.length) return null;
                final post = posts[index];
                if (post.postType == DiscoverPostType.sugerencia) {
                  return _BusinessSuggestionCard(
                    key: ValueKey('discover_${post.id}'),
                    post: post,
                  );
                }
                return DiscoverFeedCard(
                  key: ValueKey('discover_${post.id}'),
                  post: post,
                );
              }, childCount: posts.length),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 100)),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// FAB — "Hacer un post"
// ═══════════════════════════════════════════════════════════════════════════════

class _PostFAB extends StatelessWidget {
  final bool isDark;
  final VoidCallback onPosted;
  const _PostFAB({required this.isDark, required this.onPosted});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        useSafeArea: true,
        builder: (_) => _CreatePostSheet(onPosted: onPosted),
      ),
      child: Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [CkColors.primary500, CkColors.primary700],
          ),
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: CkColors.primary500.withOpacity(0.45),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.add_photo_alternate_rounded,
              color: CkColors.neutral0,
              size: 20,
            ),
            const SizedBox(width: 8),
            Text(
              'Hacer un post',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: CkColors.neutral0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// CREATE POST SHEET — Instagram-style, likes only
// ═══════════════════════════════════════════════════════════════════════════════

class _CreatePostSheet extends ConsumerStatefulWidget {
  final VoidCallback onPosted;
  const _CreatePostSheet({required this.onPosted});

  @override
  ConsumerState<_CreatePostSheet> createState() => _CreatePostSheetState();
}

class _CreatePostSheetState extends ConsumerState<_CreatePostSheet> {
  XFile? _pickedImage;
  Uint8List? _imageBytes;
  final _captionCtrl = TextEditingController();
  bool _uploading = false;
  String? _error;

  @override
  void dispose() {
    _captionCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final img = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (img == null) return;
    final bytes = await img.readAsBytes();
    setState(() {
      _pickedImage = img;
      _imageBytes = bytes;
    });
  }

  Future<void> _submit() async {
    if (_pickedImage == null) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final db = Supabase.instance.client;
      final user = db.auth.currentUser;
      final ts = DateTime.now().millisecondsSinceEpoch;
      final ext = _pickedImage!.name.split('.').last.toLowerCase();
      final path = 'posts/${user?.id ?? 'anon'}/${ts}_post.$ext';

      await db.storage
          .from('business')
          .uploadBinary(
            path,
            _imageBytes!,
            fileOptions: FileOptions(upsert: true, contentType: 'image/$ext'),
          );
      final imageUrl = db.storage.from('business').getPublicUrl(path);

      await createDiscoverPost(
        type: 'post',
        title: user?.userMetadata?['full_name']?.toString() ?? 'Post',
        description: _captionCtrl.text.trim(),
        imageUrl: imageUrl,
      );

      if (mounted) {
        widget.onPosted();
        Navigator.pop(context);
      }
    } catch (e) {
      setState(() {
        _error = 'Error: $e';
        _uploading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk2 : CkColors.neutral0;
    final textClr = isDark ? CkColors.neutral0 : CkColors.neutral900;
    final subClr = isDark ? CkColors.neutral400 : CkColors.neutral500;

    return Container(
      height: MediaQuery.of(context).size.height * 0.72,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // Handle
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: subClr.withOpacity(0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Row(
              children: [
                Text(
                  'Nuevo post',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: textClr,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: _uploading ? null : _submit,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      gradient: _pickedImage != null
                          ? const LinearGradient(
                              colors: [CkColors.primary500, CkColors.primary700],
                            )
                          : null,
                      color: _pickedImage == null
                          ? subClr.withOpacity(0.2)
                          : null,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: _uploading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: CkColors.neutral0,
                            ),
                          )
                        : Text(
                            'Publicar',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _pickedImage != null
                                  ? CkColors.neutral0
                                  : subClr,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: subClr.withOpacity(0.15)),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom + 16,
              ),
              child: Column(
                children: [
                  const SizedBox(height: 16),
                  // Image picker area
                  GestureDetector(
                    onTap: _pickImage,
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 20),
                      height: 220,
                      decoration: BoxDecoration(
                        color: subClr.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: subClr.withOpacity(0.2),
                          style: BorderStyle.solid,
                        ),
                      ),
                      child: _imageBytes != null
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Image.memory(
                                _imageBytes!,
                                fit: BoxFit.cover,
                                width: double.infinity,
                              ),
                            )
                          : Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.add_photo_alternate_rounded,
                                  size: 48,
                                  color: subClr.withOpacity(0.5),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'Toca para elegir una foto',
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 13,
                                    color: subClr,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Caption field
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: TextField(
                      controller: _captionCtrl,
                      maxLines: 4,
                      minLines: 2,
                      style: TextStyle(color: textClr, fontSize: 14),
                      decoration: InputDecoration(
                        hintText: 'Escribe algo...',
                        hintStyle: TextStyle(color: subClr, fontSize: 13),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: subClr.withOpacity(0.2),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: subClr.withOpacity(0.2),
                          ),
                        ),
                        filled: true,
                        fillColor: subClr.withOpacity(0.06),
                        contentPadding: const EdgeInsets.all(14),
                      ),
                    ),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: CkColors.error500, fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// DESKTOP — Sidebar business tile
// ═══════════════════════════════════════════════════════════════════════════════

class _DesktopBizTile extends StatelessWidget {
  final DiscoverPost post;
  final bool isDark;
  final Color textPrimary, textMuted;

  const _DesktopBizTile({
    required this.post,
    required this.isDark,
    required this.textPrimary,
    required this.textMuted,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        if (post.businessId != null) {
          context.push('/public/business/${post.businessId}');
        }
      },
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: isDark
              ? CkColors.neutral0.withOpacity(0.04)
              : CkColors.neutral100,
        ),
        child: Row(
          children: [
            // Avatar / image
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 44,
                height: 44,
                child: post.imageUrl != null
                    ? Image.network(
                        post.imageUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _fallback(),
                      )
                    : _fallback(),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          post.businessName,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: textPrimary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (post.verified)
                        const Padding(
                          padding: EdgeInsets.only(left: 4),
                          child: Icon(
                            Icons.verified_rounded,
                            size: 13,
                            color: CkColors.info400,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    post.description,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: textMuted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.arrow_forward_ios_rounded, size: 12, color: textMuted),
          ],
        ),
      ),
    );
  }

  Widget _fallback() => Container(
    decoration: BoxDecoration(
      gradient: LinearGradient(colors: post.bannerGradient),
    ),
    child: Center(
      child: Text(
        post.businessInitial,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: CkColors.neutral0,
        ),
      ),
    ),
  );
}

// ═══════════════════════════════════════════════════════════════════════════════
// DESKTOP — Grid feed card (compact card)
// ═══════════════════════════════════════════════════════════════════════════════

class _DesktopFeedCard extends StatelessWidget {
  final DiscoverPost post;
  final bool isDark;

  const _DesktopFeedCard({super.key, required this.post, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final cardBg = isDark ? CkBnk.bnk2 : CkColors.neutral0;
    final textPrimary = isDark ? CkColors.neutral0 : CkColors.neutral900;
    final textMuted = isDark
        ? CkColors.neutral400
        : CkColors.neutral500;
    final borderColor = isDark
        ? CkColors.neutral700
        : CkColors.neutral200;

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 0.8),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: CkColors.neutral1000.withOpacity(0.06),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Media
          Expanded(
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
              child: post.imageUrl != null
                  ? Image.network(
                      post.imageUrl!,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      errorBuilder: (_, __, ___) => _gradientBox(),
                    )
                  : _gradientBox(),
            ),
          ),
          // Info
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Type badge
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: post.postType.gradient),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    post.postType.label,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: CkColors.neutral0,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  post.businessName,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text(
                  post.description,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    color: textMuted,
                    height: 1.3,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (post.price != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    post.price!,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: CkColors.info500,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: GestureDetector(
                    onTap: () {
                      if (post.businessId != null) {
                        context.push('/public/business/${post.businessId}');
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: post.postType.gradient,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: Text(
                          post.ctaLabel,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: CkColors.neutral0,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _gradientBox() => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: post.bannerGradient,
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
    ),
    child: SizedBox.expand(
      child: Center(
        child: Icon(post.postType.icon, size: 40, color: CkColors.white54),
      ),
    ),
  );
}

// ═══════════════════════════════════════════════════════════════════════════════
// FILTER CHIP
// ═══════════════════════════════════════════════════════════════════════════════

class _FilterChip extends StatelessWidget {
  final String label;
  final bool isActive;
  final bool isDark;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.isActive,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        decoration: BoxDecoration(
          gradient: isActive
              ? const LinearGradient(
                  colors: [CkColors.info500, CkColors.info600],
                )
              : null,
          color: isActive
              ? null
              : isDark
              ? CkBnk.bnk2
              : CkColors.neutral100,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: isActive
                ? Colors.transparent
                : isDark
                ? CkColors.neutral700
                : CkColors.neutral200,
            width: 1,
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 13,
              fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
              color: isActive
                  ? CkColors.neutral0
                  : isDark
                  ? CkColors.neutral400
                  : CkColors.neutral500,
            ),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// BUSINESS SUGGESTION CARD — Full-width "Visita este negocio"
// ═══════════════════════════════════════════════════════════════════════════════

class _BusinessSuggestionCard extends StatelessWidget {
  final DiscoverPost post;
  const _BusinessSuggestionCard({super.key, required this.post});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dividerColor = isDark
        ? CkColors.neutral700
        : CkColors.neutral200;

    return Container(
      margin: EdgeInsets.zero,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: dividerColor, width: 0.5)),
      ),
      child: Stack(
        children: [
          // Background image / gradient
          SizedBox(
            width: double.infinity,
            height: 200,
            child: post.imageUrl != null
                ? Image.network(
                    post.imageUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                        _gradientBg(post.bannerGradient),
                  )
                : _gradientBg(post.bannerGradient),
          ),
          // Dark scrim
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    CkColors.neutral1000.withOpacity(0.55),
                    CkColors.neutral1000.withOpacity(0.78),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ),
          // Content
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Label pill
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: CkColors.neutral0.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: CkColors.white30),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.storefront_rounded,
                        size: 12,
                        color: CkColors.white70,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Visita este negocio',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: CkColors.white70,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                // Business name
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        post.businessName,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: CkColors.neutral0,
                          height: 1.1,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (post.verified)
                      const Padding(
                        padding: EdgeInsets.only(left: 8),
                        child: Icon(
                          Icons.verified_rounded,
                          size: 20,
                          color: CkColors.info400,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                // Description
                Text(
                  post.description,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13,
                    color: CkColors.white70,
                    height: 1.4,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 14),
                // CTA button
                GestureDetector(
                  onTap: () {
                    if (post.businessId != null) {
                      context.push('/public/business/${post.businessId}');
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [CkColors.info500, CkColors.info600],
                      ),
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: CkColors.info500.withOpacity(0.4),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Ver Perfil',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: CkColors.neutral0,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.arrow_forward_rounded,
                          size: 15,
                          color: CkColors.neutral0,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _gradientBg(List<Color> colors) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// DISCOVER FEED CARD
// ═══════════════════════════════════════════════════════════════════════════════

class DiscoverFeedCard extends StatefulWidget {
  final DiscoverPost post;

  const DiscoverFeedCard({super.key, required this.post});

  @override
  State<DiscoverFeedCard> createState() => _DiscoverFeedCardState();
}

class _DiscoverFeedCardState extends State<DiscoverFeedCard>
    with SingleTickerProviderStateMixin {
  bool _liked = false;
  bool _bookmarked = false;
  bool _expanded = false;
  bool _showHeartOverlay = false;
  VideoPlayerController? _videoController;
  bool _videoInitialized = false;
  bool _videoError = false;
  late AnimationController _heartAnimCtrl;
  late Animation<double> _heartScale;
  int _carouselIndex = 0;

  static const int _descriptionTruncateLength = 120;

  @override
  void initState() {
    super.initState();
    _heartAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _heartScale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.3), weight: 40),
      TweenSequenceItem(tween: Tween(begin: 1.3, end: 1.0), weight: 30),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 30),
    ]).animate(CurvedAnimation(parent: _heartAnimCtrl, curve: Curves.easeOut));
    if (widget.post.isVideo) {
      _initVideo();
    }
  }

  Future<void> _initVideo() async {
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.post.videoUrl!),
    );
    _videoController = controller;

    try {
      await controller.initialize();
      controller.setLooping(true);
      controller.setVolume(0);
      if (mounted) {
        setState(() => _videoInitialized = true);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _videoError = true);
      }
    }
  }

  @override
  void dispose() {
    _heartAnimCtrl.dispose();
    _videoController?.dispose();
    super.dispose();
  }

  void _doubleTapLike() {
    if (!_liked) setState(() => _liked = true);
    setState(() => _showHeartOverlay = true);
    _heartAnimCtrl.forward(from: 0).then((_) {
      if (mounted) setState(() => _showHeartOverlay = false);
    });
  }

  void _toggleLike() => setState(() => _liked = !_liked);

  void _toggleBookmark() {
    setState(() => _bookmarked = !_bookmarked);
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _bookmarked ? 'Guardado en favoritos' : 'Eliminado de favoritos',
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13),
        ),
        duration: const Duration(seconds: 1),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  void _openComments(BuildContext context, bool isDark) {
    final textClr = isDark ? CkColors.neutral0 : CkColors.neutral900;
    final subClr = isDark ? CkColors.neutral400 : CkColors.neutral500;
    final bgClr = isDark ? CkBnk.bnk2 : CkColors.neutral0;
    final inputCtrl = TextEditingController();
    final postId = widget.post.id;
    final gradient = widget.post.postType.gradient;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.65,
          child: _CommentsSheet(
            postId: postId,
            scrollCtrl: ScrollController(),
            inputCtrl: inputCtrl,
            textClr: textClr,
            subClr: subClr,
            bgClr: bgClr,
            isDark: isDark,
            gradient: gradient,
          ),
        ),
      ),
    );
  }

  void _sharePost() {
    final post = widget.post;
    final link = 'https://connek.app/discover/${post.id}';
    final text =
        '${post.businessName} — ${post.description.length > 100 ? '${post.description.substring(0, 100)}...' : post.description}\n\n$link';

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
        return Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: CkColors.neutral500.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Compartir',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _ShareOption(
                    icon: HugeIcons.strokeRoundedShare01,
                    label: 'Compartir',
                    color: CkColors.primary500,
                    onTap: () {
                      Navigator.pop(ctx);
                      SharePlus.instance.share(ShareParams(text: text));
                    },
                  ),
                  _ShareOption(
                    icon: HugeIcons.strokeRoundedCopy01,
                    label: 'Copiar',
                    color: CkColors.success500,
                    onTap: () {
                      Navigator.pop(ctx);
                      Clipboard.setData(ClipboardData(text: link));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: const Text('Enlace copiado'),
                          behavior: SnackBarBehavior.floating,
                          backgroundColor: CkColors.success500,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      );
                    },
                  ),
                  _ShareOption(
                    icon: HugeIcons.strokeRoundedMessage01,
                    label: 'Chat',
                    color: CkColors.info500,
                    onTap: () {
                      Navigator.pop(ctx);
                      // TODO: Open chat picker to share in Connek chat
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Próximamente: compartir en chat'),
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }

  void _onVisibilityChanged(VisibilityInfo info) {
    if (_videoController == null || !_videoInitialized) return;

    final visible = info.visibleFraction > 0.5;
    if (visible) {
      _videoController!.play();
    } else {
      _videoController!.pause();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark
        ? CkBnk.bnk2.withValues(alpha: 0.85)
        : CkColors.neutral0;
    final textPrimary = isDark ? CkColors.neutral0 : CkColors.neutral900;
    final textMuted = isDark
        ? CkColors.neutral400
        : CkColors.neutral500;
    final dividerColor = isDark
        ? CkColors.neutral700
        : CkColors.neutral200;

    return Container(
      margin: EdgeInsets.zero,
      decoration: BoxDecoration(
        color: cardBg,
        border: Border(bottom: BorderSide(color: dividerColor, width: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ──────────────────────────────────────────────
          _buildHeader(isDark, textPrimary, textMuted),

          // ── Media ────────────────────────────────────────────
          Builder(builder: (context) {
            final urls = widget.post.mediaUrls;
            final debugBadge = Positioned(
              top: 8,
              left: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: CkColors.error500,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'DEBUG mediaUrls=${urls?.length ?? 'null'}',
                  style: const TextStyle(
                    color: CkColors.neutral0,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            );
            if (urls != null && urls.length > 1) {
              return Stack(children: [_buildCarousel(urls, isDark), debugBadge]);
            }
            return GestureDetector(
              onDoubleTap: _doubleTapLike,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  _buildMedia(isDark),
                  if (_showHeartOverlay)
                    ScaleTransition(
                      scale: _heartScale,
                      child: Icon(
                        HugeIcons.strokeRoundedFavourite,
                        size: 80,
                        color: CkColors.neutral0.withOpacity(0.9),
                      ),
                    ),
                  debugBadge,
                ],
              ),
            );
          }),

          // ── Description ─────────────────────────────────────────
          _buildDescription(textPrimary, textMuted),

          // ── Price + CTA ─────────────────────────────────────────
          if (widget.post.price != null) _buildPriceRow(isDark, textPrimary),

          // ── Divider ─────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Divider(color: dividerColor, height: 1, thickness: 1),
          ),

          // ── Actions ─────────────────────────────────────────────
          _buildActions(isDark, textMuted),

          // ── CTA Button ──────────────────────────────────────────
          _buildCtaButton(isDark),

          const SizedBox(height: 14),
        ],
      ),
    );
  }

  // ── Header ──────────────────────────────────────────────────────────────────

  Widget _buildHeader(bool isDark, Color textPrimary, Color textMuted) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      child: Row(
        children: [
          // Avatar
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: widget.post.avatarGradient,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Center(
              child: Text(
                widget.post.businessInitial,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: CkColors.neutral0,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          // Name + category + time
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        widget.post.businessName,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (widget.post.verified) ...[
                      const SizedBox(width: 4),
                      const Icon(
                        HugeIcons.strokeRoundedCheckmarkBadge01,
                        size: 14,
                        color: CkColors.info500,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? CkColors.neutral700
                            : CkColors.neutral100,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        widget.post.category,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                          color: textMuted,
                        ),
                      ),
                    ),
                    Text(
                      '  ·  ${widget.post.timeAgo}',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: textMuted),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // Post type badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: widget.post.postType.gradient),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(widget.post.postType.icon, size: 12, color: CkColors.neutral0),
                const SizedBox(width: 4),
                Text(
                  widget.post.postType.label,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: CkColors.neutral0,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Media ───────────────────────────────────────────────────────────────────

  Widget _buildMedia(bool isDark) {
    if (widget.post.isVideo) {
      return _buildVideoMedia(isDark);
    }
    final urls = widget.post.mediaUrls;
    if (urls != null && urls.length > 1) {
      return _buildCarousel(urls, isDark);
    }
    return _buildImagePlaceholder(isDark);
  }

  void _carouselGoTo(int index) => setState(() => _carouselIndex = index);

  Widget _buildCarousel(List<String> urls, bool isDark) {
    final canPrev = _carouselIndex > 0;
    final canNext = _carouselIndex < urls.length - 1;

    return SizedBox(
      height: 340,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragEnd: (details) {
          final v = details.primaryVelocity ?? 0;
          if (v < -200 && canNext) _carouselGoTo(_carouselIndex + 1);
          if (v > 200 && canPrev) _carouselGoTo(_carouselIndex - 1);
        },
        child: Stack(
          children: [
            // Image with crossfade transition
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: SizedBox.expand(
                key: ValueKey(_carouselIndex),
                child: CachedNetworkImage(
                  imageUrl: urls[_carouselIndex],
                  fit: BoxFit.cover,
                  placeholder: (_, _) => Container(
                    color: isDark
                        ? CkBnk.bnk2
                        : CkColors.neutral100,
                    child: const Center(
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: CkColors.primary500),
                    ),
                  ),
                  errorWidget: (_, _, _) => _gradientFallback(isDark),
                ),
              ),
            ),

            // Left arrow button
            if (canPrev)
              Positioned(
                left: 10,
                top: 0,
                bottom: 0,
                child: Center(
                  child: GestureDetector(
                    onTap: () => _carouselGoTo(_carouselIndex - 1),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: CkColors.black45,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.chevron_left,
                          color: CkColors.neutral0, size: 22),
                    ),
                  ),
                ),
              ),

            // Right arrow button
            if (canNext)
              Positioned(
                right: 10,
                top: 0,
                bottom: 0,
                child: Center(
                  child: GestureDetector(
                    onTap: () => _carouselGoTo(_carouselIndex + 1),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: CkColors.black45,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.chevron_right,
                          color: CkColors.neutral0, size: 22),
                    ),
                  ),
                ),
              ),

            // Dot indicators
            Positioned(
              bottom: 10,
              left: 0,
              right: 0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  urls.length,
                  (i) => GestureDetector(
                    onTap: () => _carouselGoTo(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == _carouselIndex ? 18 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i == _carouselIndex
                            ? CkColors.neutral0
                            : CkColors.white54,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Counter badge
            Positioned(
              top: 12,
              right: 12,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: CkColors.black54,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.photo_library_outlined,
                        color: CkColors.neutral0, size: 12),
                    const SizedBox(width: 4),
                    Text(
                      '${_carouselIndex + 1}/${urls.length}',
                      style: const TextStyle(
                          color: CkColors.neutral0,
                          fontSize: 11,
                          fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVideoMedia(bool isDark) {
    return VisibilityDetector(
      key: Key('video_${widget.post.id}'),
      onVisibilityChanged: _onVisibilityChanged,
      child: Container(
        height: 220,
        margin: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: isDark ? CkBnk.bnk1 : CkColors.neutral100,
          borderRadius: BorderRadius.circular(14),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_videoInitialized && _videoController != null)
                FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: _videoController!.value.size.width,
                    height: _videoController!.value.size.height,
                    child: VideoPlayer(_videoController!),
                  ),
                )
              else if (_videoError)
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        HugeIcons.strokeRoundedAlert02,
                        size: 32,
                        color: isDark
                            ? CkColors.neutral500
                            : CkColors.neutral400,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Video no disponible',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 12,
                          color: isDark
                              ? CkColors.neutral500
                              : CkColors.neutral400,
                        ),
                      ),
                    ],
                  ),
                )
              else
                const Center(
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      CkColors.info500,
                    ),
                  ),
                ),
              // Video overlay badge
              Positioned(
                top: 10,
                left: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: CkColors.neutral1000.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        HugeIcons.strokeRoundedVideo01,
                        size: 14,
                        color: CkColors.neutral0,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Video',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: CkColors.neutral0,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Tap to toggle sound
              if (_videoInitialized)
                Positioned(
                  bottom: 10,
                  right: 10,
                  child: GestureDetector(
                    onTap: () {
                      final controller = _videoController!;
                      final muted = controller.value.volume == 0;
                      controller.setVolume(muted ? 1.0 : 0.0);
                      setState(() {});
                    },
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: CkColors.neutral1000.withValues(alpha: 0.5),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _videoController!.value.volume == 0
                            ? HugeIcons.strokeRoundedVolumeMute02
                            : HugeIcons.strokeRoundedVolumeHigh,
                        size: 16,
                        color: CkColors.neutral0,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImagePlaceholder(bool isDark) {
    final hasImage =
        widget.post.imageUrl != null &&
        widget.post.imageUrl!.startsWith('http');

    return Container(
      height: hasImage ? 340 : 200,
      margin: const EdgeInsets.symmetric(horizontal: 0),
      child: hasImage
          ? Stack(
              fit: StackFit.expand,
              children: [
                // Real image
                Image.network(
                  widget.post.imageUrl!,
                  fit: BoxFit.cover,
                  loadingBuilder: (_, child, progress) {
                    if (progress == null) return child;
                    return Container(
                      color: isDark
                          ? CkBnk.bnk2
                          : CkColors.neutral100,
                      child: Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          value: progress.expectedTotalBytes != null
                              ? progress.cumulativeBytesLoaded /
                                    progress.expectedTotalBytes!
                              : null,
                          color: CkColors.info500,
                        ),
                      ),
                    );
                  },
                  errorBuilder: (_, __, ___) => _gradientFallback(isDark),
                ),
                // Bottom gradient overlay for readability
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  height: 80,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          CkColors.neutral1000.withOpacity(0.5),
                        ],
                      ),
                    ),
                  ),
                ),
                // Post type badge on image
                Positioned(
                  top: 12,
                  left: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: CkColors.neutral1000.withOpacity(0.55),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          widget.post.postType.icon,
                          size: 12,
                          color: CkColors.neutral0,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          widget.post.postType.label,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: CkColors.neutral0,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Like count overlay
                Positioned(
                  bottom: 12,
                  right: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: CkColors.neutral1000.withOpacity(0.5),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          HugeIcons.strokeRoundedFavourite,
                          size: 12,
                          color: CkColors.neutral0,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${widget.post.likes}',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: CkColors.neutral0,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            )
          : _gradientFallback(isDark),
    );
  }

  Widget _gradientFallback(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: widget.post.bannerGradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _DotPatternPainter(
                color: CkColors.neutral0.withValues(alpha: 0.06),
              ),
            ),
          ),
          Center(
            child: Icon(
              widget.post.postType.icon,
              size: 64,
              color: CkColors.neutral0.withValues(alpha: 0.3),
            ),
          ),
        ],
      ),
    );
  }

  // ── Description ─────────────────────────────────────────────────────────────

  Widget _buildDescription(Color textPrimary, Color textMuted) {
    final text = widget.post.description;
    final shouldTruncate = text.length > _descriptionTruncateLength;
    final displayText = shouldTruncate && !_expanded
        ? '${text.substring(0, _descriptionTruncateLength)}...'
        : text;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 24, 14, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            displayText,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 13,
              color: textPrimary,
              height: 1.55,
              fontWeight: FontWeight.w400,
            ),
          ),
          if (shouldTruncate)
            GestureDetector(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  _expanded ? 'Ver menos' : 'Ver mas',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: CkColors.info500,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── Price row ───────────────────────────────────────────────────────────────

  Widget _buildPriceRow(bool isDark, Color textPrimary) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isDark
              ? CkColors.neutral700.withValues(alpha: 0.5)
              : CkColors.neutral50,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isDark
                ? CkColors.neutral600.withValues(alpha: 0.3)
                : CkColors.neutral200,
          ),
        ),
        child: Row(
          children: [
            const Icon(
              HugeIcons.strokeRoundedTag01,
              size: 16,
              color: CkColors.success500,
            ),
            const SizedBox(width: 8),
            Text(
              widget.post.price!,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Actions ─────────────────────────────────────────────────────────────────

  Widget _buildActions(bool isDark, Color textMuted) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
      child: Row(
        children: [
          // Like
          GestureDetector(
            onTap: _toggleLike,
            child: AnimatedScale(
              scale: _liked ? 1.0 : 1.0,
              duration: const Duration(milliseconds: 150),
              child: _ActionChip(
                icon: _liked
                    ? HugeIcons.strokeRoundedFavourite
                    : HugeIcons.strokeRoundedFavourite,
                label: '${widget.post.likes + (_liked ? 1 : 0)}',
                color: _liked ? CkColors.error500 : textMuted,
                filled: _liked,
              ),
            ),
          ),
          const SizedBox(width: 18),
          // Comment
          GestureDetector(
            onTap: () => _openComments(context, isDark),
            child: _ActionChip(
              icon: HugeIcons.strokeRoundedComment01,
              label: '${widget.post.comments}',
              color: textMuted,
            ),
          ),
          const SizedBox(width: 18),
          // Share
          GestureDetector(
            onTap: _sharePost,
            child: _ActionChip(
              icon: HugeIcons.strokeRoundedShare01,
              label: '${widget.post.shares}',
              color: textMuted,
            ),
          ),
          const Spacer(),
          // Bookmark
          GestureDetector(
            onTap: _toggleBookmark,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              transitionBuilder: (child, anim) =>
                  ScaleTransition(scale: anim, child: child),
              child: Icon(
                _bookmarked
                    ? HugeIcons.strokeRoundedBookmark02
                    : HugeIcons.strokeRoundedBookmark01,
                key: ValueKey(_bookmarked),
                size: 22,
                color: _bookmarked ? CkColors.info500 : textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── CTA button ──────────────────────────────────────────────────────────────

  Widget _buildCtaButton(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
      child: SizedBox(
        width: double.infinity,
        height: 44,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: widget.post.postType.gradient),
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: widget.post.postType.gradient.first.withValues(
                  alpha: 0.3,
                ),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () async {
                final bizId = widget.post.businessId;
                if (bizId == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                          '${widget.post.ctaLabel}: ${widget.post.businessName}'),
                      behavior: SnackBarBehavior.floating,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  );
                  return;
                }
                if (widget.post.postType == DiscoverPostType.portfolio) {
                  // Load projects and open viewer
                  try {
                    final row = await Supabase.instance.client
                        .from('business')
                        .select('images, name')
                        .eq('id', bizId)
                        .single();
                    final projects = PortfolioProject.parseList(row['images']);
                    if (projects.isNotEmpty && context.mounted) {
                      final db = Supabase.instance.client;
                      PortfolioViewer.show(
                        context,
                        projects: projects,
                        resolveUrl: (path) {
                          if (path.startsWith('http')) return path;
                          return db.storage
                              .from('business')
                              .getPublicUrl(path);
                        },
                        businessId: bizId,
                        businessName: row['name']?.toString(),
                      );
                      return;
                    }
                  } catch (_) {}
                }
                GoRouter.of(context).push('/public/business/$bizId');
              },
              borderRadius: BorderRadius.circular(12),
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      widget.post.ctaLabel == 'Reservar'
                          ? HugeIcons.strokeRoundedCalendar03
                          : widget.post.ctaLabel == 'Aplicar'
                          ? HugeIcons.strokeRoundedSent
                          : widget.post.ctaLabel == 'Ver Portfolio'
                          ? HugeIcons.strokeRoundedImage01
                          : HugeIcons.strokeRoundedMessage01,
                      size: 18,
                      color: CkColors.neutral0,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      widget.post.ctaLabel,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: CkColors.neutral0,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// SHARED WIDGETS
// ═══════════════════════════════════════════════════════════════════════════════

class _CommentsSheet extends StatefulWidget {
  final String postId;
  final ScrollController scrollCtrl;
  final TextEditingController inputCtrl;
  final Color textClr, subClr, bgClr;
  final bool isDark;
  final List<Color> gradient;

  const _CommentsSheet({
    required this.postId,
    required this.scrollCtrl,
    required this.inputCtrl,
    required this.textClr,
    required this.subClr,
    required this.bgClr,
    required this.isDark,
    required this.gradient,
  });

  @override
  State<_CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<_CommentsSheet> {
  List<Map<String, dynamic>> _comments = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadComments();
  }

  Future<void> _loadComments() async {
    try {
      final res = await Supabase.instance.client
          .from('post_comments')
          .select('id, content, created_at, user_id')
          .eq('post_id', widget.postId)
          .order('created_at', ascending: false)
          .limit(50);
      if (mounted)
        setState(() {
          _comments = List<Map<String, dynamic>>.from(res as List);
          _loading = false;
        });
    } catch (_) {
      // Table may not exist yet — just show empty state
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sendComment() async {
    final text = widget.inputCtrl.text.trim();
    if (text.isEmpty) return;

    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    try {
      await Supabase.instance.client.from('post_comments').insert({
        'post_id': widget.postId,
        'user_id': user.id,
        'content': text,
      });
      widget.inputCtrl.clear();
      _loadComments();
    } catch (e) {
      debugPrint('Comment send error: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: widget.bgClr,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 8),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: widget.subClr.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Text(
                  'Comentarios',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: widget.textClr,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${_comments.length}',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: widget.subClr),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : _comments.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          HugeIcons.strokeRoundedComment01,
                          size: 40,
                          color: widget.subClr.withValues(alpha: 0.3),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Sé el primero en comentar',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 14,
                            color: widget.subClr,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    controller: widget.scrollCtrl,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _comments.length,
                    itemBuilder: (_, i) {
                      final c = _comments[i];
                      final client = c['client'];
                      final name = client is Map
                          ? '${client['first_name'] ?? ''} ${client['last_name'] ?? ''}'
                                .trim()
                          : 'Usuario';
                      final initial = name.isNotEmpty
                          ? name[0].toUpperCase()
                          : 'U';
                      final content = c['content']?.toString() ?? '';
                      final createdAt = DateTime.tryParse(
                        c['created_at']?.toString() ?? '',
                      );
                      final ago = createdAt != null
                          ? (DateTime.now().difference(createdAt).inHours < 24
                                ? '${DateTime.now().difference(createdAt).inHours}h'
                                : '${DateTime.now().difference(createdAt).inDays}d')
                          : '';

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CircleAvatar(
                              radius: 16,
                              backgroundColor: widget.gradient[0].withValues(
                                alpha: 0.2,
                              ),
                              child: Text(
                                initial,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: widget.gradient[0],
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        name,
                                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: widget.textClr,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        ago,
                                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                          fontSize: 11,
                                          color: widget.subClr,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    content,
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: 13,
                                      color: widget.textClr,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          // Input
          Container(
            padding: EdgeInsets.fromLTRB(
              16,
              8,
              16,
              MediaQuery.of(context).viewInsets.bottom + 16,
            ),
            decoration: BoxDecoration(
              color: widget.bgClr,
              border: Border(
                top: BorderSide(color: widget.subClr.withValues(alpha: 0.15)),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: widget.inputCtrl,
                    style: TextStyle(color: widget.textClr, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'Escribe un comentario...',
                      hintStyle: TextStyle(color: widget.subClr, fontSize: 13),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      filled: true,
                      fillColor: widget.isDark
                          ? CkColors.neutral0.withValues(alpha: 0.06)
                          : CkColors.neutral100,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: _sendComment,
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: widget.gradient),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      HugeIcons.strokeRoundedSent,
                      size: 18,
                      color: CkColors.neutral0,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ShareOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _ShareOption({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, size: 24, color: color),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final bool filled;

  const _ActionChip({
    required this.icon,
    required this.label,
    required this.color,
    this.filled = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 22, color: color),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 13,
            color: color,
            fontWeight: filled ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// DOT PATTERN PAINTER (consistent with existing app style)
// ═══════════════════════════════════════════════════════════════════════════════

class _DotPatternPainter extends CustomPainter {
  final Color color;

  const _DotPatternPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    const spacing = 18.0;
    const dotRadius = 1.2;
    for (double x = 0; x < size.width; x += spacing) {
      for (double y = 0; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x, y), dotRadius, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotPatternPainter oldDelegate) =>
      oldDelegate.color != color;
}
