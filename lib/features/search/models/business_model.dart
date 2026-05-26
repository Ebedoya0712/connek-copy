import 'dart:convert';

class BusinessSearchResponse {
  final bool success;
  final List<Business> data;
  final String? message;

  BusinessSearchResponse({
    required this.success,
    required this.data,
    this.message,
  });

  factory BusinessSearchResponse.fromJson(Map<String, dynamic> json) {
    return BusinessSearchResponse(
      success: json['success'] == true,
      data: json['data'] is List
          ? (json['data'] as List)
              .whereType<Map>()
              .map((e) => Business.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : <Business>[],
      message: json['message']?.toString(),
    );
  }
}

class Business {
  // Returns the latitude of the first address, or null if not available
  double? get latitude => addresses.isNotEmpty ? addresses.first.lat : null;
  // Returns the longitude of the first address, or null if not available
  double? get longitude => addresses.isNotEmpty ? addresses.first.lng : null;
  final int id;
  final String name;
  final String description;
  final String? profileImage;
  final String? bannerImage;
  final String? category;
  final List<Service> services;
  final List<Address> addresses;
  final String? phone;
  final String? email;
  final String? website;
  final String? url;
  final String? instagramHandle;
  final double? avgRating;
  final int? reviewsCount;
  // Optional enrichment surface — populated for Google results and any
  // future Connek-native business that exposes these fields.
  final List<String> photos;
  final List<String> videos;
  final List<String> types;
  final List<String> hoursText;

  Business({
    required this.id,
    required this.name,
    required this.description,
    this.profileImage,
    this.bannerImage,
    this.category,
    required this.services,
    required this.addresses,
    this.phone,
    this.email,
    this.website,
    this.url,
    this.instagramHandle,
    this.avgRating,
    this.reviewsCount,
    this.photos = const [],
    this.videos = const [],
    this.types = const [],
    this.hoursText = const [],
  });

  factory Business.fromJson(Map<String, dynamic> json) {
    double? parseDouble(dynamic v) {
      if (v == null) return null;
      if (v is num) return v.toDouble();
      return double.tryParse(v.toString());
    }

    int? parseInt(dynamic v) {
      if (v == null) return null;
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse(v.toString());
    }

    // banner_image can be a String, a List, or a JSON-encoded String
    String? parseBannerImage(dynamic v) {
      if (v == null) return null;
      if (v is String) return v;
      if (v is List) {
        try {
          return jsonEncode(v);
        } catch (_) {
          return null;
        }
      }
      return v.toString();
    }

    // String-coerce any value (int, double, bool, …) so a numeric value in
    // a string-typed slot doesn't blow up with
    // "type 'int' is not a subtype of type 'String'". Returns the empty
    // string when the source is null so non-nullable fields stay valid.
    String asStringOrEmpty(dynamic v) =>
        v == null ? '' : (v is String ? v : v.toString());

    String? asStringOrNull(dynamic v) =>
        v == null ? null : (v is String ? v : v.toString());

    // List<String> safe-coerce. Accepts an actual list, a JSON-encoded
    // string, or null. Drops empty entries so dotted access never blows
    // up downstream.
    List<String> asStringList(dynamic v) {
      if (v == null) return const [];
      Iterable<dynamic>? raw;
      if (v is List) {
        raw = v;
      } else if (v is String) {
        final trimmed = v.trim();
        if (trimmed.isEmpty) return const [];
        try {
          final decoded = jsonDecode(trimmed);
          if (decoded is List) raw = decoded;
        } catch (_) {
          return const [];
        }
      }
      if (raw == null) return const [];
      return raw
          .map((e) => e == null ? '' : e.toString())
          .where((s) => s.trim().isNotEmpty)
          .toList();
    }

    return Business(
      id: parseInt(json['id']) ?? 0,
      name: asStringOrEmpty(json['name']),
      description: asStringOrEmpty(json['description']),
      profileImage: asStringOrNull(json['profile_image']),
      bannerImage: parseBannerImage(json['banner_image']),
      category: asStringOrNull(json['category']),
      services: json['services'] is List
          ? (json['services'] as List)
              .whereType<Map>()
              .map((e) => Service.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : [],
      addresses: json['addresses'] is List
          ? (json['addresses'] as List)
              .whereType<Map>()
              .map((e) => Address.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : [],
      phone: asStringOrNull(json['phone']),
      email: asStringOrNull(json['email']),
      website: asStringOrNull(json['website']),
      url: asStringOrNull(json['url']),
      instagramHandle: asStringOrNull(json['instagram_handle']),
      avgRating: parseDouble(json['avg_rating']),
      reviewsCount: parseInt(json['reviews_count']),
      photos: asStringList(json['photos']),
      videos: asStringList(json['videos']),
      types: asStringList(json['types']),
      hoursText: asStringList(json['hours_text']),
    );
  }
}

class Service {
  final int id;
  final String name;
  final double price;
  final String? image;
  final List<Map<String, dynamic>>? customForm;
  final String? description;
  final int? duration;
  final bool allowStaffAssignment;
  final List<int> assignedEmployeeIds;

  Service({
    required this.id,
    required this.name,
    required this.price,
    this.image,
    this.customForm,
    this.description,
    this.duration,
    this.allowStaffAssignment = false,
    this.assignedEmployeeIds = const [],
  });

  factory Service.fromJson(Map<String, dynamic> json) {
    List<Map<String, dynamic>>? parseCustomForm(dynamic value) {
      if (value == null) return null;
      if (value is List) {
        return value
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
      if (value is String) {
        final trimmed = value.trim();
        if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') return null;
        try {
          final decoded = jsonDecode(trimmed);
          if (decoded is List) {
            return decoded
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
          }
          if (decoded is Map) {
            return [Map<String, dynamic>.from(decoded)];
          }
        } catch (_) {
          return null;
        }
      }
      return null;
    }

    List<int> parseIds(dynamic value) {
      if (value == null) return const [];
      if (value is List) {
        return value.map((e) => (e is num) ? e.toInt() : int.tryParse(e.toString()) ?? 0).where((id) => id > 0).toList();
      }
      if (value is String) {
        final trimmed = value.trim();
        if (trimmed.isEmpty || trimmed == '[]') return const [];
        try {
          final decoded = jsonDecode(trimmed);
          if (decoded is List) {
            return decoded.map((e) => (e is num) ? e.toInt() : int.tryParse(e.toString()) ?? 0).where((id) => id > 0).toList();
          }
        } catch (_) {}
      }
      return const [];
    }

    double parsePrice(Map<String, dynamic> j) {
      final price = j['price'];
      if (price is num) return price.toDouble();
      if (price is String) return double.tryParse(price) ?? 0.0;
      final cents = j['price_cents'];
      if (cents is num) return cents.toDouble() / 100;
      if (cents is String) return (double.tryParse(cents) ?? 0.0) / 100;
      return 0.0;
    }

    int? parseIntField(dynamic v) {
      if (v == null) return null;
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse(v.toString());
    }

    return Service(
      id: parseIntField(json['id']) ?? 0,
      name: (json['name'] ?? '').toString(),
      price: parsePrice(json),
      image: json['image']?.toString(),
      customForm: parseCustomForm(json['custom_form']),
      description: json['description']?.toString(),
      duration: parseIntField(json['duration']),
      allowStaffAssignment: json['allow_staff_assignment'] == true,
      assignedEmployeeIds: parseIds(json['staff_ids']),
    );
  }
}

class Address {
  final String city;
  final String address;
  final double? lat;
  final double? lng;
  final bool isLocation;

  Address({
    required this.city,
    required this.address,
    this.lat,
    this.lng,
    this.isLocation = false,
  });

  factory Address.fromJson(Map<String, dynamic> json) {
    double? parseDouble(dynamic v) {
      if (v == null) return null;
      if (v is num) return v.toDouble();
      return double.tryParse(v.toString());
    }

    return Address(
      city: (json['city'] ?? '').toString(),
      address: (json['address'] ?? json['line_1'] ?? json['line1'] ?? '')
          .toString(),
      lat: parseDouble(json['lat'] ?? json['latitude']),
      lng: parseDouble(json['lng'] ?? json['lon'] ?? json['longitude']),
      isLocation: json['location'] == true,
    );
  }
}
