import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

class BusinessCategory {
  final String id;
  final String name;
  final IconData icon;
  final String group;

  const BusinessCategory({
    required this.id,
    required this.name,
    required this.icon,
    required this.group,
  });
}

class BusinessCategories {
  static const List<BusinessCategory> all = [
    // Belleza y Cuidado Personal
    BusinessCategory(
      id: 'beauty_salon',
      name: 'Salón de Belleza',
      icon: HugeIcons.strokeRoundedPenTool01,
      group: 'Belleza',
    ),
    BusinessCategory(
      id: 'barbershop',
      name: 'Barbería',
      icon: HugeIcons.strokeRoundedPenTool01,
      group: 'Belleza',
    ),
    BusinessCategory(
      id: 'spa',
      name: 'Spa & Masajes',
      icon: HugeIcons.strokeRoundedHeartAdd,
      group: 'Belleza',
    ),
    BusinessCategory(
      id: 'nails',
      name: 'Manicure & Pedicure',
      icon: HugeIcons.strokeRoundedImage01,
      group: 'Belleza',
    ),

    // Salud y Fitness
    BusinessCategory(
      id: 'gym',
      name: 'Gimnasio',
      icon: HugeIcons.strokeRoundedRepeat,
      group: 'Salud',
    ),
    BusinessCategory(
      id: 'yoga',
      name: 'Yoga & Pilates',
      icon: HugeIcons.strokeRoundedRepeat,
      group: 'Salud',
    ),
    BusinessCategory(
      id: 'personal_trainer',
      name: 'Entrenador Personal',
      icon: HugeIcons.strokeRoundedRepeat,
      group: 'Salud',
    ),

    // Servicios Profesionales
    BusinessCategory(
      id: 'photography',
      name: 'Fotografía',
      icon: HugeIcons.strokeRoundedCamera01,
      group: 'Profesional',
    ),
    BusinessCategory(
      id: 'consulting',
      name: 'Consultoría',
      icon: HugeIcons.strokeRoundedBriefcase01,
      group: 'Profesional',
    ),
    BusinessCategory(
      id: 'design',
      name: 'Diseño Gráfico',
      icon: HugeIcons.strokeRoundedPaintBrush01,
      group: 'Profesional',
    ),
    BusinessCategory(
      id: 'marketing',
      name: 'Marketing Digital',
      icon: HugeIcons.strokeRoundedMarketing,
      group: 'Profesional',
    ),

    // Educación
    BusinessCategory(
      id: 'tutoring',
      name: 'Clases Particulares',
      icon: HugeIcons.strokeRoundedBookOpen01,
      group: 'Educación',
    ),
    BusinessCategory(
      id: 'music',
      name: 'Clases de Música',
      icon: HugeIcons.strokeRoundedMusicNote01,
      group: 'Educación',
    ),
    BusinessCategory(
      id: 'languages',
      name: 'Idiomas',
      icon: HugeIcons.strokeRoundedBookOpen01,
      group: 'Educación',
    ),

    // Hogar y Mantenimiento
    BusinessCategory(
      id: 'cleaning',
      name: 'Limpieza',
      icon: HugeIcons.strokeRoundedSettings01,
      group: 'Hogar',
    ),
    BusinessCategory(
      id: 'plumbing',
      name: 'Plomería',
      icon: HugeIcons.strokeRoundedSettings01,
      group: 'Hogar',
    ),
    BusinessCategory(
      id: 'electrician',
      name: 'Electricista',
      icon: HugeIcons.strokeRoundedSettings01,
      group: 'Hogar',
    ),

    // Eventos
    BusinessCategory(
      id: 'catering',
      name: 'Catering',
      icon: HugeIcons.strokeRoundedChefHat,
      group: 'Eventos',
    ),
    BusinessCategory(
      id: 'event_planning',
      name: 'Organización de Eventos',
      icon: HugeIcons.strokeRoundedStar,
      group: 'Eventos',
    ),

    // Mascotas
    BusinessCategory(
      id: 'pet_grooming',
      name: 'Peluquería de Mascotas',
      icon: HugeIcons.strokeRoundedPenTool01,
      group: 'Mascotas',
    ),
    BusinessCategory(
      id: 'veterinary',
      name: 'Veterinaria',
      icon: HugeIcons.strokeRoundedBuilding01,
      group: 'Mascotas',
    ),

    // Otros
    BusinessCategory(
      id: 'other',
      name: 'Otro',
      icon: HugeIcons.strokeRoundedBuilding01,
      group: 'Otros',
    ),
  ];

  static BusinessCategory? findById(String id) {
    try {
      return all.firstWhere((cat) => cat.id == id);
    } catch (_) {
      return null;
    }
  }

  static List<String> get allGroups {
    return all.map((cat) => cat.group).toSet().toList();
  }

  static List<BusinessCategory> getByGroup(String group) {
    return all.where((cat) => cat.group == group).toList();
  }

  /// Map of groups to their categories for dropdown usage
  static Map<String, List<String>> get categories {
    final Map<String, List<String>> result = {};
    for (final group in allGroups) {
      result[group] = getByGroup(group).map((cat) => cat.name).toList();
    }
    return result;
  }
}
