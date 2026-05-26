import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Public provider exposing real businesses to use as the source for the
/// "Patrocinado" card on the home search hero. Mirrors the same Supabase
/// query the Discover feed uses, so what users see as a sponsored slot in
/// the search lobby is consistent with what they'd see on Discover.
final featuredBusinessesProvider =
    FutureProvider<List<FeaturedBusiness>>((ref) async {
  final rows = await Supabase.instance.client
      .from('business')
      .select(
          'id, name, category, description, profile_image, banner_image, images, validated, avg_rating, reviews_count')
      .order('created_at', ascending: false)
      .limit(15);
  return (rows as List)
      .whereType<Map>()
      .map((r) => FeaturedBusiness.fromMap(r.cast<String, dynamic>()))
      .where((b) => b.name.trim().isNotEmpty)
      .toList();
});

/// Plain data class — no widget dependencies so this provider can live in
/// the providers/ folder cleanly.
class FeaturedBusiness {
  final int id;
  final String name;
  final String? category;
  final String? description;
  final String? profileImage;
  final String? bannerImage;
  final bool verified;
  final double? avgRating;
  final int? reviewsCount;

  FeaturedBusiness({
    required this.id,
    required this.name,
    this.category,
    this.description,
    this.profileImage,
    this.bannerImage,
    this.verified = false,
    this.avgRating,
    this.reviewsCount,
  });

  factory FeaturedBusiness.fromMap(Map<String, dynamic> m) {
    String? firstString(dynamic raw) {
      if (raw == null) return null;
      if (raw is List && raw.isNotEmpty) {
        for (final e in raw) {
          if (e is String && e.trim().isNotEmpty) return e;
          if (e is Map) {
            final media = e['media'];
            if (media is List && media.isNotEmpty) {
              for (final mm in media) {
                if (mm is String && mm.trim().isNotEmpty) return mm;
              }
            }
          }
        }
        return null;
      }
      if (raw is String && raw.trim().isNotEmpty) {
        final s = raw.trim();
        if (s.startsWith('[')) {
          try {
            final decoded = jsonDecode(s);
            return firstString(decoded);
          } catch (_) {
            return null;
          }
        }
        return s;
      }
      return null;
    }

    double? parseDouble(dynamic v) {
      if (v == null) return null;
      if (v is num) return v.toDouble();
      return double.tryParse(v.toString());
    }

    int? parseInt(dynamic v) {
      if (v == null) return null;
      if (v is num) return v.toInt();
      return int.tryParse(v.toString());
    }

    final banner =
        firstString(m['banner_image']) ?? firstString(m['images']);

    return FeaturedBusiness(
      id: (m['id'] as num?)?.toInt() ?? 0,
      name: (m['name'] ?? '').toString(),
      category: m['category']?.toString(),
      description: m['description']?.toString(),
      profileImage: m['profile_image']?.toString(),
      bannerImage: banner,
      verified: m['validated'] == true,
      avgRating: parseDouble(m['avg_rating']),
      reviewsCount: parseInt(m['reviews_count']),
    );
  }

  String? _publicUrl(String? path) {
    if (path == null || path.trim().isEmpty) return null;
    final trimmed = path.trim();
    if (trimmed.startsWith('http')) return trimmed;
    var p = trimmed;
    if (p.startsWith('/')) p = p.substring(1);
    if (!p.contains('/') && id > 0) p = '$id/$p';
    return Supabase.instance.client.storage.from('business').getPublicUrl(p);
  }

  String? get bannerUrl => _publicUrl(bannerImage);
  String? get avatarUrl => _publicUrl(profileImage);
}
