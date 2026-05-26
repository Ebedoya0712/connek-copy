import 'package:flutter_riverpod/flutter_riverpod.dart';

final navbarVisibilityProvider = StateProvider<bool>((ref) => true);

// Sidebar Collapsed State Provider
final sidebarCollapsedProvider = StateProvider<bool>((ref) => true);

/// True when the user is inside the Discover reels feed.
/// Used by the global layout to make the header transparent.
final discoverModeProvider = StateProvider<bool>((ref) => false);

/// Menu style: 'pill' (floating pill tabs) or 'burger' (side menu).
final menuStyleProvider = StateProvider<String>((ref) => 'pill');

/// Offset acumulado de scroll de la pantalla activa, expresado en píxeles
/// desde la parte superior. Sirve para que el header pueda volverse opaco /
/// blurreado cuando hay contenido scrolleado debajo.
///
/// 0 = la pantalla está en el tope (header transparente / sin blur).
/// >0 = el usuario scrolleó (header se vuelve glass progresivamente).
final scrollOffsetProvider = StateProvider<double>((ref) => 0.0);

