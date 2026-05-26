import 'package:connek_frontend/core/constants/business_categories.dart';

/// Result of parsing a natural-language search query.
class ParsedSmartQuery {
  /// Cleaned-up search query (without filler words).
  final String cleanedQuery;

  /// Detected business category id (e.g. 'barbershop'), or null if unknown.
  final String? categoryId;

  /// Detected category display name (e.g. 'Barbería'), or null.
  final String? categoryName;

  /// Detected location (city/area), or null.
  final String? location;

  /// Original transcribed text.
  final String original;

  const ParsedSmartQuery({
    required this.original,
    required this.cleanedQuery,
    this.categoryId,
    this.categoryName,
    this.location,
  });
}

/// Parses natural-language voice queries to extract intent (category + location).
///
/// Example: "necesito un corte de pelo en montreal" →
///   { cleanedQuery: 'corte de pelo', category: 'Barbería', location: 'Montreal' }
class SmartQueryParser {
  /// Synonyms / keywords mapped to a BusinessCategory id.
  /// Multilingual: Spanish, English, French (Canada has FR speakers).
  /// All entries lowercase, accents stripped — the parser strips accents on
  /// input before lookup so users can type "barbería" or "barberia" alike.
  static final Map<String, String> _keywordToCategory = {
    // ── Beauty / Belleza / Beauté ────────────────────────────────────────
    'corte': 'barbershop',
    'pelo': 'barbershop',
    'cabello': 'barbershop',
    'barber': 'barbershop',
    'barbershop': 'barbershop',
    'barberia': 'barbershop',
    'haircut': 'barbershop',
    'coiffeur': 'barbershop',
    'coupe': 'barbershop',
    'cheveux': 'barbershop',
    'salon': 'beauty_salon',
    'beauty': 'beauty_salon',
    'belleza': 'beauty_salon',
    'estetica': 'beauty_salon',
    'esthetique': 'beauty_salon',
    'beaute': 'beauty_salon',
    'spa': 'spa',
    'masaje': 'spa',
    'masajes': 'spa',
    'massage': 'spa',
    'massages': 'spa',
    'unas': 'nails',
    'nails': 'nails',
    'manicure': 'nails',
    'manucure': 'nails',
    'pedicure': 'nails',
    'pedicura': 'nails',

    // ── Health & Fitness ────────────────────────────────────────────────
    'gimnasio': 'gym',
    'gym': 'gym',
    'gymnase': 'gym',
    'entrenar': 'gym',
    'workout': 'gym',
    'fitness': 'gym',
    'yoga': 'yoga',
    'pilates': 'yoga',
    'entrenador': 'personal_trainer',
    'trainer': 'personal_trainer',
    'coach': 'personal_trainer',
    'doctor': 'doctor',
    'medico': 'doctor',
    'medica': 'doctor',
    'medecin': 'doctor',
    'dentista': 'dentist',
    'dentist': 'dentist',
    'dentiste': 'dentist',
    'odontologo': 'dentist',
    'odontologa': 'dentist',
    'fisio': 'physiotherapy',
    'fisioterapia': 'physiotherapy',
    'physio': 'physiotherapy',
    'physiotherapy': 'physiotherapy',
    'physiotherapie': 'physiotherapy',
    'psicologo': 'psychology',
    'psicologa': 'psychology',
    'psychologist': 'psychology',
    'psychologue': 'psychology',
    'therapy': 'psychology',
    'terapia': 'psychology',
    'therapie': 'psychology',
    'nutricionista': 'nutrition',
    'nutricion': 'nutrition',
    'nutritionist': 'nutrition',
    'nutritionniste': 'nutrition',
    'nutrition': 'nutrition',
    'veterinario': 'vet',
    'vet': 'vet',
    'veterinarian': 'vet',
    'veterinaire': 'vet',
    'mascota': 'vet',
    'pet': 'vet',
    'animal': 'vet',
    'perro': 'vet',
    'dog': 'vet',
    'chien': 'vet',
    'gato': 'vet',
    'cat': 'vet',
    'chat': 'vet',

    // ── Food & Drink ────────────────────────────────────────────────────
    'pizza': 'restaurant',
    'restaurante': 'restaurant',
    'restaurant': 'restaurant',
    'food': 'restaurant',
    'comida': 'restaurant',
    'comer': 'restaurant',
    'manger': 'restaurant',
    'sushi': 'restaurant',
    'cafe': 'cafe',
    'coffee': 'cafe',
    'cafeteria': 'cafe',
    'bar': 'bar',
    'pub': 'bar',
    'tragos': 'bar',
    'drinks': 'bar',
    'cerveza': 'bar',
    'beer': 'bar',
    'biere': 'bar',
    'panaderia': 'bakery',
    'bakery': 'bakery',
    'boulangerie': 'bakery',
    'pan': 'bakery',
    'bread': 'bakery',
    'pasteleria': 'bakery',
    'patisserie': 'bakery',
    'catering': 'catering',
    'traiteur': 'catering',
    'evento': 'catering',
    'event': 'catering',
    'banquete': 'catering',

    // ── Home / Construction ─────────────────────────────────────────────
    'plomero': 'plumbing',
    'plomeria': 'plumbing',
    'fontanero': 'plumbing',
    'plumber': 'plumbing',
    'plumbing': 'plumbing',
    'plombier': 'plumbing',
    'plomberie': 'plumbing',
    'electricista': 'electrician',
    'electrician': 'electrician',
    'electricien': 'electrician',
    'electrico': 'electrician',
    'limpieza': 'cleaning',
    'cleaning': 'cleaning',
    'menage': 'cleaning',
    'nettoyage': 'cleaning',
    'limpiar': 'cleaning',
    'clean': 'cleaning',
    'mudanza': 'moving',
    'moving': 'moving',
    'demenagement': 'moving',
    'mudar': 'moving',
    'pintor': 'painting',
    'painter': 'painting',
    'peintre': 'painting',
    'pintura': 'painting',
    'painting': 'painting',
    'peinture': 'painting',
    'jardin': 'gardening',
    'jardineria': 'gardening',
    'jardinero': 'gardening',
    'gardener': 'gardening',
    'gardening': 'gardening',
    'jardinier': 'gardening',
    'cesped': 'gardening',
    'lawn': 'gardening',
    'gazon': 'gardening',
    'carpintero': 'carpentry',
    'carpenter': 'carpentry',
    'menuisier': 'carpentry',
    'carpinteria': 'carpentry',
    'carpentry': 'carpentry',
    'menuiserie': 'carpentry',
    'mecanico': 'auto_repair',
    'mecanica': 'auto_repair',
    'mechanic': 'auto_repair',
    'mecanicien': 'auto_repair',
    'auto': 'auto_repair',
    'car': 'auto_repair',
    'voiture': 'auto_repair',
    'carro': 'auto_repair',
    'taller': 'auto_repair',
    'garage': 'auto_repair',
    'lavar carro': 'car_wash',
    'car wash': 'car_wash',
    'lave auto': 'car_wash',
    'lavadero': 'car_wash',

    // ── Professional Services ───────────────────────────────────────────
    'abogado': 'legal',
    'abogada': 'legal',
    'lawyer': 'legal',
    'attorney': 'legal',
    'avocat': 'legal',
    'legal': 'legal',
    'contador': 'accounting',
    'accountant': 'accounting',
    'comptable': 'accounting',
    'contable': 'accounting',
    'contabilidad': 'accounting',
    'accounting': 'accounting',
    'comptabilite': 'accounting',
    'impuestos': 'accounting',
    'taxes': 'accounting',
    'impots': 'accounting',
    'arquitecto': 'architecture',
    'architect': 'architecture',
    'architecte': 'architecture',
    'arquitectura': 'architecture',
    'architecture': 'architecture',
    'disenador': 'design',
    'disenadora': 'design',
    'designer': 'design',
    'diseno': 'design',
    'design': 'design',
    'logo': 'design',
    'fotografo': 'photography',
    'fotografa': 'photography',
    'photographer': 'photography',
    'photographe': 'photography',
    'foto': 'photography',
    'fotos': 'photography',
    'photo': 'photography',
    'photos': 'photography',
    'photography': 'photography',
    'photographie': 'photography',
    'video': 'photography',
    'videographer': 'photography',
    'marketing': 'marketing',
    'publicidad': 'marketing',
    'advertising': 'marketing',
    'publicite': 'marketing',
    'agencia': 'marketing',
    'agency': 'marketing',
    'agence': 'marketing',
    'redes sociales': 'marketing',
    'social media': 'marketing',
    'desarrollador': 'tech',
    'developer': 'tech',
    'developpeur': 'tech',
    'dev': 'tech',
    'tecnologia': 'tech',
    'technology': 'tech',
    'tech': 'tech',
    'app': 'tech',
    'pagina web': 'tech',
    'website': 'tech',
    'site web': 'tech',
    'web': 'tech',
    'reparacion': 'tech',
    'repair': 'tech',
    'reparar': 'tech',
    'reparation': 'tech',
    'celular': 'tech',
    'phone': 'tech',
    'telephone': 'tech',
    'cellulaire': 'tech',
    'telefono': 'tech',
    'computadora': 'tech',
    'computer': 'tech',
    'ordinateur': 'tech',
    'laptop': 'tech',
    'portable': 'tech',
    'pc': 'tech',
    'tutor': 'tutoring',
    'tuteur': 'tutoring',
    'clases': 'tutoring',
    'lessons': 'tutoring',
    'cours': 'tutoring',
    'idioma': 'tutoring',
    'language': 'tutoring',
    'langue': 'tutoring',
    'profesor': 'tutoring',
    'teacher': 'tutoring',
    'professeur': 'tutoring',
    'profesora': 'tutoring',
  };

  /// Spanish translation of a category — used to enrich the search query so
  /// the backend (which indexes mostly Spanish content) gets a hit even when
  /// the user typed in English or French.
  static const Map<String, String> _categoryToEs = {
    'barbershop': 'barbería corte de pelo',
    'beauty_salon': 'salón de belleza',
    'spa': 'spa masajes',
    'nails': 'manicure pedicure uñas',
    'gym': 'gimnasio',
    'yoga': 'yoga pilates',
    'personal_trainer': 'entrenador personal',
    'doctor': 'doctor médico',
    'dentist': 'dentista',
    'physiotherapy': 'fisioterapia',
    'psychology': 'psicología terapia',
    'nutrition': 'nutricionista nutrición',
    'vet': 'veterinario mascotas',
    'restaurant': 'restaurante comida',
    'cafe': 'café cafetería',
    'bar': 'bar tragos',
    'bakery': 'panadería pastelería',
    'catering': 'catering banquete eventos',
    'plumbing': 'plomero plomería',
    'electrician': 'electricista',
    'cleaning': 'limpieza',
    'moving': 'mudanza',
    'painting': 'pintor pintura',
    'gardening': 'jardinería jardinero',
    'carpentry': 'carpintero carpintería',
    'auto_repair': 'mecánico taller auto',
    'car_wash': 'lavadero de carros car wash',
    'legal': 'abogado servicios legales',
    'accounting': 'contador contabilidad impuestos',
    'architecture': 'arquitecto arquitectura',
    'design': 'diseñador diseño',
    'photography': 'fotógrafo fotografía',
    'marketing': 'marketing publicidad',
    'tech': 'desarrollador tecnología reparación',
    'tutoring': 'tutor profesor clases',
  };

  /// Returns the Spanish-augmented query: original + Spanish category keywords.
  /// Backend indexes mostly in Spanish; enriching the prompt boosts recall
  /// when the user types in English or French.
  static String enrichForBackend(ParsedSmartQuery parsed) {
    if (parsed.categoryId == null) return parsed.cleanedQuery;
    final esTerms = _categoryToEs[parsed.categoryId];
    if (esTerms == null) return parsed.cleanedQuery;
    if (parsed.cleanedQuery.toLowerCase().contains(esTerms.split(' ').first)) {
      return parsed.cleanedQuery;
    }
    return '${parsed.cleanedQuery} $esTerms'.trim();
  }

  /// Filler words removed when building the cleaned query.
  static const Set<String> _filler = {
    // Spanish
    'necesito', 'busco', 'quiero', 'ayuda', 'ayudame', 'ayudenme',
    'connek', 'por', 'favor', 'me', 'puedes', 'puede', 'puedo',
    'gustaria', 'recomienda', 'recomendar', 'mejor', 'algun', 'alguna',
    'algo', 'cerca', 'cerquita', 'rapido', 'pronto', 'ahora', 'hoy',
    'hola', 'que', 'el', 'la', 'los', 'las', 'un', 'una', 'unos', 'unas',
    'de', 'del', 'al', 'a', 'en', 'es', 'esta', 'estoy', 'mi', 'tu',
    'cualquier', 'urgente',
    // English (dedup against ES: 'a', 'me', 'my' map already covered)
    'i', 'need', 'want', 'looking', 'for', 'find', 'help',
    'please', 'best', 'good', 'near', 'nearby', 'now', 'today',
    'the', 'an', 'some', 'any', 'at', 'on', 'to',
    'is', 'am', 'urgent', 'asap',
    // French (dedup: 'un', 'une', 'en', 'a', 'me' already in ES/EN)
    'je', 'cherche', 'veux', 'aide', 'aidez', 'svp', 'sil', 'plait',
    'meilleur', 'bon', 'proche', 'pres', 'maintenant', 'aujourdhui',
    'le', 'les', 'des', 'au', 'aux',
    'mon', 'ma', 'mes',
  };

  /// Strip simple Spanish accents (rough, ASCII fold).
  static String _stripAccents(String s) {
    const map = {
      'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u',
      'Á': 'A', 'É': 'E', 'Í': 'I', 'Ó': 'O', 'Ú': 'U',
      'ñ': 'n', 'Ñ': 'N', 'ü': 'u', 'Ü': 'U',
    };
    var out = s;
    map.forEach((from, to) => out = out.replaceAll(from, to));
    return out;
  }

  /// Detect a location after "en X", "in X", "near X", "à X", "près de X" etc.
  static String? _extractLocation(String lowered) {
    final patterns = [
      // ES
      RegExp(r'\b(?:cerca de|cerquita de)\s+([a-z\s]+?)(?:[\.,!?]|$)'),
      RegExp(r'\ben\s+([a-z\s]+?)(?:[\.,!?]|$)'),
      // EN
      RegExp(r'\b(?:near|close to|around)\s+([a-z\s]+?)(?:[\.,!?]|$)'),
      RegExp(r'\bin\s+([a-z\s]+?)(?:[\.,!?]|$)'),
      // FR
      RegExp(r'\b(?:pres de|proche de)\s+([a-z\s]+?)(?:[\.,!?]|$)'),
      RegExp(r'\ba\s+([a-z\s]+?)(?:[\.,!?]|$)'),
    ];
    for (final p in patterns) {
      final m = p.firstMatch(lowered);
      if (m != null) {
        final loc = (m.group(1) ?? '').trim();
        // Drop trailing filler words inside the captured group.
        final words = loc
            .split(RegExp(r'\s+'))
            .where((w) => !_filler.contains(w))
            .join(' ')
            .trim();
        if (words.isEmpty) continue;
        return _capitalize(words);
      }
    }
    return null;
  }

  static String _capitalize(String s) {
    if (s.isEmpty) return s;
    return s
        .split(' ')
        .map((w) =>
            w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  /// Parse a natural-language query.
  static ParsedSmartQuery parse(String input) {
    final original = input.trim();
    final lowered = _stripAccents(original.toLowerCase());

    // 1) Detect category by keyword match
    String? categoryId;
    for (final entry in _keywordToCategory.entries) {
      // Multi-word phrase match (use word boundaries-ish)
      if (entry.key.contains(' ')) {
        if (lowered.contains(entry.key)) {
          categoryId = entry.value;
          break;
        }
      } else {
        // Single-word: match as a whole word
        final re = RegExp(r'\b' + RegExp.escape(entry.key) + r'\b');
        if (re.hasMatch(lowered)) {
          categoryId = entry.value;
          break;
        }
      }
    }

    // 2) Detect location
    final location = _extractLocation(lowered);

    // 3) Build cleaned query: drop fillers + the "in/en/near/à <city>" tail
    var cleaned = lowered
        .replaceAll(
            RegExp(
                r'\b(?:en|cerca de|cerquita de|in|near|close to|around|pres de|proche de)\s+[a-z\s]+$'),
            '')
        .replaceAll(RegExp(r'[\.,!?]'), '')
        .trim();
    cleaned = cleaned
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty && !_filler.contains(w))
        .join(' ')
        .trim();

    // Resolve category name from id
    String? categoryName;
    if (categoryId != null) {
      final match = BusinessCategories.all
          .where((c) => c.id == categoryId)
          .toList();
      if (match.isNotEmpty) categoryName = match.first.name;
    }

    return ParsedSmartQuery(
      original: original,
      cleanedQuery: cleaned.isEmpty ? original : cleaned,
      categoryId: categoryId,
      categoryName: categoryName,
      location: location,
    );
  }
}
