import 'dart:convert';

class PortfolioProject {
  final String id;
  final String? title;
  final String? description;
  final List<String> media;

  const PortfolioProject({
    required this.id,
    this.title,
    this.description,
    required this.media,
  });

  factory PortfolioProject.fromJson(dynamic json) {
    if (json is String) {
      return PortfolioProject(id: json, media: [json]);
    }
    final map = json as Map<String, dynamic>;
    return PortfolioProject(
      id: map['id']?.toString() ?? '',
      title: map['title'] as String?,
      description: map['description'] as String?,
      media: (map['media'] as List?)
              ?.map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList() ??
          [],
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        if (title != null && title!.isNotEmpty) 'title': title,
        if (description != null && description!.isNotEmpty)
          'description': description,
        'media': media,
      };

  static List<PortfolioProject> parseList(dynamic raw) {
    List<dynamic> list = [];
    if (raw is List) {
      list = raw;
    } else if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isNotEmpty && trimmed != '[]') {
        try {
          final decoded = jsonDecode(trimmed);
          if (decoded is List) list = decoded;
        } catch (_) {}
      }
    }
    return list
        .map((e) => PortfolioProject.fromJson(e))
        .where((p) => p.media.isNotEmpty)
        .toList();
  }
}
