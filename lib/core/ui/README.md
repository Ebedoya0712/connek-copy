# `core/ui/` — Design System (Connek UI)

**TODOS los componentes UI reutilizables viven en `componentes/`.** Layout, cards, forms, navegación, feedback, todo. Ningún archivo acá conoce qué es un booking, un cliente o un servicio — son agnósticos del dominio.

## Estructura

```
core/ui/
├─ ui.dart                    ← BARREL. 1 import = TODO el DS.
├─ README.md
└─ componentes/
   ├─ widgets/                ← Shell + componentes con lógica
   │                            (AppLayout, AppPage, ConnekSheet,
   │                             DsSafeScaffold, ConfirmDialog,
   │                             ImageViewer, NotificationBell, ...)
   ├─ moleculas/              ← Combinaciones de átomos
   │                            (DsStatCard, DsLinkedCard, DsEmptyState, ...)
   └─ organismos/             ← Componentes complejos
                                (DsCountToggle, ...)
```

Plus dentro de `componentes/`:
- `data_display/`, `feedback/`, `form/`, `layout/`, `navigation/`, `utils/`, `typography.dart` — port shadcn-style (42 archivos: AppText, AppButton, AppInput, cards, badges, avatars, charts, tables, accordions, carousels, tabs, dialogs, toasts, etc.).

Y el barrel exporta también `core/theme/app_tokens.dart` (paleta, radii, durations, curves).

**Total: ~90 componentes reusables con 1 import.**

## La regla "1 línea de import"

```dart
// ANTES — múltiples imports por page:
import 'package:connek_frontend/core/ui/componentes/widgets/app_header_widget.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/empty_space.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/action_button.dart';
import 'package:connek_frontend/core/theme/app_tokens.dart';
// ... 5 más

// AHORA — 1 línea, todo disponible:
import 'package:connek_frontend/core/ui/ui.dart';
```

## Convención de naming

| Tipo | Prefijo | Carpeta | Ejemplo |
|---|---|---|---|
| Átomo / Molécula / Organismo genérico | `Ds` | `componentes/moleculas/` o `componentes/organismos/` | `DsButton`, `DsStatCard`, `DsCountToggle` |
| Shell + widget con lógica de app | `App` | `componentes/widgets/` | `AppLayout`, `AppPage`, `AppDialog`, `AppBottomSheet` |
| Helper de sheet/modal | `Connek` | `componentes/widgets/` | `ConnekSheet.show(...)`, `ConnekSheet.attach(...)` |

El prefijo no es estético — autocomplete muestra todo el DS junto y diferencia del resto.

## SafeArea — REGLA INVIOLABLE

Flutter NO maneja SafeArea automático. Sin wrapper explícito, el contenido cae debajo del notch / Dynamic Island / home indicator → app "amateur".

| Caso | Wrapper | Por qué |
|---|---|---|
| Page DENTRO del shell (header global + bottom nav) | `AppPage` | El shell ya maneja insets — `AppPage` solo expone `topClearance` / `bottomClearance`. |
| Page FUERA del shell (login, splash, full-screen detail) | `DsSafeScaffold` | SafeArea automático + background del tema. |
| Trozo de UI dentro de Scaffold custom | `DsSafeArea` | Wrapper directo sobre `SafeArea` con defaults coherentes. |

```dart
// Page del shell
return AppPage(
  builder: (top, bottom) => ListView(
    padding: EdgeInsets.only(top: top, bottom: bottom),
    children: [...],
  ),
);

// Page fuera del shell
return DsSafeScaffold(child: Column(children: [...]));

// Fondo full-bleed (gradient hasta el notch)
return DsSafeScaffold(top: false, child: Stack(children: [...]));
```

Anti-patrones SafeArea:
- ❌ Doble padding (`DsSafeScaffold` dentro de `AppPage`).
- ❌ `EdgeInsets.only(top: 50)` hardcoded — no funciona en notch grande.
- ❌ `Scaffold` pelado sin wrapper.
- ❌ `bottom: false` con botón sticky abajo → queda debajo del home indicator.

## Anatomía de una view después del refactor

```dart
// features/buy/views/client_overview_page.dart
import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/features/buy/providers/client_overview_provider.dart';

class ClientOverviewPage extends ConsumerWidget {
  const ClientOverviewPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(clientOverviewProvider);
    return AppPage(
      builder: (top, bottom) => ListView(
        padding: EdgeInsets.only(top: top, bottom: bottom),
        children: [
          const DsBigStatCard(icon: ..., value: ..., label: ...),
          Row(children: [DsMiniStatCard(...), DsMiniStatCard(...)]),
          DsCountToggle(left: ..., right: ..., onChange: ...),
          // ... composición pura
        ],
      ),
    );
  }
}
```

Solo composición. Sin `Container(decoration: BoxDecoration(...))` inline.

## Cómo migrar una page existente

1. Mirá los `Container`/`Padding`/`Card` repetidos. Cada repetición = candidato a componente.
2. Identificá secciones semánticas (header, lista, FAB, sheet, hero, banner, empty state). Cada una = componente separado.
3. Extraer al subfolder apropiado:
   - **`componentes/widgets/`** — con lógica de presentación o estado.
   - **`componentes/moleculas/`** — combinación de átomos sin estado.
   - **`componentes/organismos/`** — componentes complejos.
4. Agregar al barrel `ui.dart` con `export`.
5. La page queda consumiendo nombres del DS.

## Sheets vs pages

Para detalles de un recurso (booking, invoice, lead, profile), preferí `ConnekSheet` con query param sobre la lista en vez de una ruta full-screen:

```dart
class _ClientBookingsPageState extends ConsumerState<ClientBookingsPage> {
  late final _sheet = ConnekSheet.attach(this, paramKey: 'id');

  @override
  Widget build(BuildContext context) {
    _sheet.sync(
      context,
      builder: (id) => BookingDetailsSheet(bookingId: id),
    );
    return const BookingsListView();
  }
}
```

URL `/client/bookings?id=42` = lista visible + sheet del booking 42 abierto. Compartible, deep-linkable. Cerrar el sheet = quita `?id=42` automáticamente.

## Anti-patrones generales

- ❌ Importar widget de un feature desde otro feature → si se usa en 2+, va a `componentes/`.
- ❌ Hardcodear colores/spacing en una page → usá `AppPalette`, `AppRadius`, `AppDurations`.
- ❌ Page con 500+ líneas → markup que debería extraerse a componente.
- ❌ Layout/padding inline repetido → si lo escribiste 2 veces, ya es un componente.
