import 'package:flutter/material.dart';

/// # DsSafeScaffold — scaffold seguro para pages fuera del AppLayout
///
/// Wrapper opinado que **SIEMPRE** respeta:
///
/// - **Status bar / notch / Dynamic Island** (iOS) — top inset.
/// - **Home indicator** (iOS) — bottom inset.
/// - **Gesture nav / 3-button nav** (Android) — bottom inset.
/// - **Display cutout** (Android) — left/right insets en landscape.
/// - **Background color** del tema activo (light/dark coherente).
///
/// Usalo para pages que NO viven dentro del `AppLayout` (shell con
/// header global + bottom nav). Casos típicos:
///
/// - Login, register, forgot-password, verify-email, reset-password.
/// - Onboarding, splash.
/// - Full-screen detail pages (CallPage, BookingDetailsPage,
///   ClientProfilePage).
/// - Pages que se abren como `ConnekSheet` (heredan safe-area del
///   parent pero igual conviene asegurar).
///
/// **NO usar** dentro del shell (AppLayout ya maneja safe-area por
/// vos via `AppPage`). Si lo hacés, vas a tener doble padding y el
/// contenido va a quedar muy abajo.
///
/// ## Por qué importa SafeArea
///
/// Sin SafeArea, el contenido renderiza DEBAJO del status bar / notch
/// / Dynamic Island en iOS, y DEBAJO de la status bar en Android. Eso
/// resulta en:
///
/// - Texto cortado por la status bar.
/// - Botones inalcanzables porque están donde está el home indicator.
/// - Contenido oculto detrás del notch en landscape.
/// - Apariencia "amateur" / no-nativa que el usuario reconoce al toque.
///
/// SafeArea NO se hace automático en Flutter (a diferencia de iOS
/// nativo). Hay que envolver explícitamente. Este widget lo hace por
/// vos consistentemente.
///
/// ## Uso
///
/// ```dart
/// class LoginPage extends StatelessWidget {
///   @override
///   Widget build(BuildContext context) {
///     return DsSafeScaffold(
///       child: Column(
///         children: [
///           const AppLogo(),
///           const EmailInput(),
///           const PasswordInput(),
///           ElevatedButton(onPressed: ..., child: const Text('Login')),
///         ],
///       ),
///     );
///   }
/// }
/// ```
///
/// Para fondos con gradient/imagen full-bleed (ej. hero image que
/// llega hasta el notch), pasá `extendBodyBehindAppBar: true` y
/// envolvé SOLO el contenido interactivo en SafeArea manualmente.
class DsSafeScaffold extends StatelessWidget {
  /// El contenido principal de la page.
  final Widget child;

  /// Color del fondo. Si null, usa el del tema activo
  /// (`Theme.of(context).scaffoldBackgroundColor`).
  final Color? backgroundColor;

  /// Si `true`, aplica SafeArea en arriba/abajo/izq/der. Si querés
  /// excluir un lado (ej. botón flotante absoluto en la zona del
  /// home indicator), usá los flags individuales.
  final bool top;
  final bool bottom;
  final bool left;
  final bool right;

  /// Si `true`, fuerza que el SafeArea tenga padding mínimo aunque
  /// la plataforma reporte cero (algunos emuladores). Default false.
  final bool minimum;

  /// AppBar opcional. Si pasás uno, el SafeArea NO se aplica top
  /// (porque la AppBar ya maneja status bar inset). El bottom sí.
  final PreferredSizeWidget? appBar;

  /// Botón flotante opcional (FAB). Se renderiza FUERA del SafeArea
  /// para mantener su posición tradicional bottom-right.
  final Widget? floatingActionButton;

  /// Bottom sheet persistente (no modal).
  final Widget? bottomSheet;

  /// Si `true`, el body se extiende detrás del FAB / bottomSheet
  /// para que los gradientes lleguen al borde. Default false.
  final bool extendBody;

  /// Resize behaviour al aparecer el teclado. Default `true` (el
  /// contenido se mueve hacia arriba para no taparse).
  final bool resizeToAvoidBottomInset;

  const DsSafeScaffold({
    super.key,
    required this.child,
    this.backgroundColor,
    this.top = true,
    this.bottom = true,
    this.left = true,
    this.right = true,
    this.minimum = false,
    this.appBar,
    this.floatingActionButton,
    this.bottomSheet,
    this.extendBody = false,
    this.resizeToAvoidBottomInset = true,
  });

  @override
  Widget build(BuildContext context) {
    final hasAppBar = appBar != null;
    return Scaffold(
      backgroundColor:
          backgroundColor ?? Theme.of(context).scaffoldBackgroundColor,
      appBar: appBar,
      floatingActionButton: floatingActionButton,
      bottomSheet: bottomSheet,
      extendBody: extendBody,
      resizeToAvoidBottomInset: resizeToAvoidBottomInset,
      body: SafeArea(
        // Si hay AppBar, NO aplicamos top (la AppBar ya ocupa la zona
        // del status bar — doble padding queda feo).
        top: top && !hasAppBar,
        bottom: bottom,
        left: left,
        right: right,
        minimum: minimum ? const EdgeInsets.all(1) : EdgeInsets.zero,
        child: child,
      ),
    );
  }
}

/// # DsSafeArea — wrapper rápido para "solo un trozo" de UI
///
/// Cuando NO querés un Scaffold completo (porque tu page ya está
/// dentro de otro), pero igual necesitás respetar el status bar /
/// home indicator, usá `DsSafeArea` sobre el subtree:
///
/// ```dart
/// DsSafeArea(
///   child: MyHeroSection(),
/// );
/// ```
///
/// Equivalente a `SafeArea` de Flutter pero con defaults coherentes
/// y nombre alineado con el resto del DS.
class DsSafeArea extends StatelessWidget {
  final Widget child;
  final bool top;
  final bool bottom;
  final bool left;
  final bool right;

  const DsSafeArea({
    super.key,
    required this.child,
    this.top = true,
    this.bottom = true,
    this.left = true,
    this.right = true,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: top,
      bottom: bottom,
      left: left,
      right: right,
      child: child,
    );
  }
}
