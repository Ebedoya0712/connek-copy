import 'dart:convert';

class UserProfile {
  final int id;
  final String userId;
  final String firstName;
  final String lastName;
  final String email;
  final String? phone; // Changed to String to handle formatting flexibility
  final String? aboutMe;
  final String? photoId; // URL or path
  final String? bannerUrl;
  final List<String> images;
  final String? dob;
  final String? stripeId;
  final bool twoFactorEnabled;

  UserProfile({
    required this.id,
    required this.userId,
    required this.firstName,
    required this.lastName,
    required this.email,
    this.phone,
    this.aboutMe,
    this.photoId,
    this.bannerUrl,
    this.images = const [],
    this.dob,
    this.stripeId,
    this.twoFactorEnabled = false,
  });

  // Factory to create from JSON (Supabase response)
  // Defensive parsing — never throw on weird shapes from the DB or backend.
  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: _toInt(json['id']) ?? 0,
      userId: _toStr(json['user_id']) ?? '',
      firstName: _toStr(json['first_name']) ?? '',
      lastName: _toStr(json['last_name']) ?? '',
      email: _toStr(json['email']) ?? '',
      phone: _toStr(json['phone']),
      aboutMe: _toStr(json['about_me']),
      photoId: _toStr(json['photo_id']),
      bannerUrl: _toStr(json['banner_url']),
      images: _toImages(json['images']),
      dob: _toStr(json['dob']),
      stripeId: _toStr(json['stripe_id']),
      twoFactorEnabled: _toBool(json['two_factor_enabled']),
    );
  }

  static int? _toInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v);
    return null;
  }

  static String? _toStr(dynamic v) {
    if (v == null) return null;
    final s = v.toString();
    return s.isEmpty ? null : s;
  }

  static bool _toBool(dynamic v) {
    if (v is bool) return v;
    if (v is num) return v != 0;
    if (v is String) {
      final s = v.toLowerCase();
      return s == 'true' || s == 't' || s == '1' || s == 'yes';
    }
    return false;
  }

  static List<String> _toImages(dynamic raw) {
    if (raw == null) return const [];
    if (raw is List) return raw.map((e) => e.toString()).toList();
    if (raw is String) {
      final t = raw.trim();
      if (t.isEmpty || t == '[]') return const [];
      try {
        final decoded = jsonDecode(t);
        if (decoded is List) return decoded.map((e) => e.toString()).toList();
      } catch (_) {}
      return [t];
    }
    return const [];
  }

  // To JSON for updates
  Map<String, dynamic> toJson() {
    return {
      'first_name': firstName,
      'last_name': lastName,
      'email': email,
      'phone': phone, // Ensure DB accepts string or convert to int if strict
      'about_me': aboutMe,
      'photo_id': photoId,
      'banner_url': bannerUrl,
      'images': jsonEncode(images),
      'dob': dob,
      'stripe_id': stripeId,
      // Note: we don't usually update business fields via Client Profile update, so excluding them here is safe for now unless specifically requested.
    };
  }

  UserProfile copyWith({
    String? firstName,
    String? lastName,
    String? phone,
    String? aboutMe,
    String? photoId,
    String? bannerUrl,
    List<String>? images,
    String? dob,
    String? stripeId,
  }) {
    return UserProfile(
      id: id,
      userId: userId,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      email: email, // Email usually not changeable here
      phone: phone ?? this.phone,
      aboutMe: aboutMe ?? this.aboutMe,
      photoId: photoId ?? this.photoId,
      bannerUrl: bannerUrl ?? this.bannerUrl,
      images: images ?? this.images,
      dob: dob ?? this.dob,
      stripeId: stripeId ?? this.stripeId,
      twoFactorEnabled: twoFactorEnabled,
    );
  }
}
