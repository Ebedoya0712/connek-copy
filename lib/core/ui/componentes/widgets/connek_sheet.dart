import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # ConnekSheet
///
/// Bottom sheet con z-index garantizado sobre el AppLayout (shell) y
/// con apertura/cierre vía query param de la URL — para que el mismo
/// recurso (booking, invoice, lead, profile, ...) sea **abrible como
/// sheet en mobile y deep-linkable en web** sin que la URL tenga que
/// cambiar de path completo.
///
/// ## Patrón
///
/// En vez de tener una ruta dedicada para el detalle:
///
/// ```
/// ❌ /client/bookings        (lista)
/// ❌ /client/bookings/:id    (detalle full-screen)
/// ```
///
/// Usás una sola ruta + query param que la lista observa para abrir
/// el sheet:
///
/// ```
/// ✅ /client/bookings        (lista)
/// ✅ /client/bookings?id=42  (lista + sheet del booking 42 sobre)
/// ```
///
/// Ventajas:
/// - **Mobile**: el sheet se ve como una hoja deslizable encima de la
///   lista. Cerrarla quita `?id=42` de la URL.
/// - **Web**: la URL `/client/bookings?id=42` es compartible. Tocarla
///   en otro device abre directo la lista con el sheet del booking.
/// - **No hay recargas de pantalla** entre lista → detalle → lista.
/// - **Deep links a sheet** sin tener que crear rutas anidadas.
///
/// ## Uso desde una page
///
/// La page que muestra la lista llama `ConnekSheet.observeQueryParam`
/// para auto-abrir el sheet cuando aparece el query param:
///
/// ```dart
/// class ClientBookingsPage extends ConsumerStatefulWidget {
///   ...
/// }
///
/// class _ClientBookingsPageState extends ConsumerState<ClientBookingsPage> {
///   late final _sheetController = ConnekSheet.attach(this, paramKey: 'id');
///
///   @override
///   Widget build(BuildContext context) {
///     // Auto-detecta ?id=X en la URL y abre/cierra el sheet.
///     _sheetController.sync(
///       context,
///       builder: (id) => BookingDetailsSheet(bookingId: id),
///     );
///     return ListView(...);
///   }
/// }
/// ```
///
/// ## Uso imperativo (sin query param)
///
/// Para sheets transitorios que no tienen URL deep-linkable:
///
/// ```dart
/// ConnekSheet.show(
///   context,
///   child: const SomeSheetWidget(),
/// );
/// ```
///
/// ## Z-index sobre el shell
///
/// El sheet usa `useRootNavigator: true` y `useSafeArea: true` para
/// renderizarse SOBRE el AppLayout (header global, bottom nav, side
/// menu). El barrier oscurece el shell entero, no solo el contenido.
/// La altura es 90% de la pantalla por default; el caller puede
/// overridearlo.
class ConnekSheet {
  ConnekSheet._();

  // ── Imperativo (sin URL) ──────────────────────────────────────────

  /// Muestra un bottom sheet sobre el shell. La sheet ocupa 90% del
  /// alto por default y tiene drag handle. No modifica la URL.
  ///
  /// Para sheets que SÍ deben aparecer en la URL (deep-linkable),
  /// usar `ConnekSheet.attach(...)` desde la page de la lista.
  static Future<T?> show<T>(
    BuildContext context, {
    required Widget child,
    double initialHeightFraction = 0.9,
    bool isDismissible = true,
    bool enableDrag = true,
    Color? backgroundColor,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      // useRootNavigator garantiza que el sheet se renderice ENCIMA
      // del shell (AppLayout) y no dentro del nested navigator.
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      backgroundColor: backgroundColor ?? Theme.of(context).cardColor,
      barrierColor: CkColors.neutral1000.withValues(alpha: 0.5),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        final h = MediaQuery.sizeOf(context).height * initialHeightFraction;
        return SizedBox(
          height: h,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag handle visual.
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(context).dividerColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Expanded(child: child),
            ],
          ),
        );
      },
    );
  }

  /// Cierra el sheet activo si lo hay. Equivalente a tap en el barrier.
  static void close(BuildContext context) {
    Navigator.of(context, rootNavigator: true).maybePop();
  }

  // ── Declarativo (URL-driven) ──────────────────────────────────────

  /// Crea un `_QueryParamSheetController` que observa la URL de
  /// GoRouter y abre/cierra automáticamente un sheet cuando aparece o
  /// desaparece el query param indicado.
  ///
  /// Llamado desde el `initState` de una page (ConsumerStatefulWidget)
  /// para que la page sea responsable de su propio sheet.
  ///
  /// ```dart
  /// late final _sheet = ConnekSheet.attach(this, paramKey: 'id');
  /// ```
  static QueryParamSheetController attach(
    State state, {
    required String paramKey,
  }) {
    return QueryParamSheetController._(state, paramKey: paramKey);
  }
}

/// Controller que sincroniza un query param (`?id=X`) con la apertura
/// de un sheet. Reactiva: cuando cambia la URL, abre o cierra el
/// sheet automáticamente.
///
/// El consumer llama `.sync(context, builder: ...)` en cada `build`
/// — el controller decide internamente si hay que abrir o cerrar.
class QueryParamSheetController {
  final State _state;
  final String _paramKey;
  String? _activeId;
  bool _isOpen = false;

  QueryParamSheetController._(this._state, {required String paramKey})
      : _paramKey = paramKey;

  /// Sincroniza el sheet con el query param actual de la URL. Llamar
  /// en cada `build` de la page que la usa. Idempotente — no abre
  /// dos veces el mismo sheet ni cierra uno que ya no está abierto.
  void sync(
    BuildContext context, {
    required Widget Function(String id) builder,
  }) {
    final goState = GoRouterState.of(context);
    final id = goState.uri.queryParameters[_paramKey];

    // Caso 1 — la URL trae el param y NO tenemos sheet abierto.
    if (id != null && id.isNotEmpty && (!_isOpen || _activeId != id)) {
      // Si ya hay uno abierto con otro id, cerrar primero.
      if (_isOpen) {
        Navigator.of(context, rootNavigator: true).maybePop();
      }
      _activeId = id;
      _isOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_state.mounted) return;
        ConnekSheet.show(
          context,
          child: builder(id),
        ).whenComplete(() {
          // Cuando se cierra el sheet (drag-down, barrier tap, back
          // button), removemos el query param de la URL para mantener
          // la consistencia visual / URL.
          _isOpen = false;
          if (!_state.mounted) return;
          // Capturamos el context aca (no después del await) para
          // evitar el warning use_build_context_synchronously — en
          // este punto el state sigue mounted.
          final stateContext = _state.context;
          // ignore: use_build_context_synchronously
          final current = GoRouterState.of(stateContext);
          final newParams =
              Map<String, String>.from(current.uri.queryParameters)
                ..remove(_paramKey);
          final pathOnly = current.uri.path;
          final newUri = newParams.isEmpty
              ? pathOnly
              : Uri(path: pathOnly, queryParameters: newParams).toString();
          // ignore: use_build_context_synchronously
          stateContext.go(newUri);
        });
      });
    }

    // Caso 2 — la URL NO trae el param pero tenemos uno abierto.
    if ((id == null || id.isEmpty) && _isOpen) {
      _isOpen = false;
      _activeId = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_state.mounted) return;
        Navigator.of(context, rootNavigator: true).maybePop();
      });
    }
  }
}
