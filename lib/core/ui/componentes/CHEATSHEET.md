# Cheatsheet — invocación rápida del DS

> **Todos los componentes son cajas.** Acá tenés la línea mínima para
> usar cada uno. Una sola línea de import te trae TODO:
>
> ```dart
> import 'package:connek_frontend/core/ui/ui.dart';
> ```

## Texto

```dart
HeaderText('Mi título');                    // título grande
```

## Spacers / safe areas

```dart
const EmptySpace();                          // espacio del header global
const DsSafeArea(child: ...);                // SafeArea con defaults
DsSafeScaffold(child: ...);                  // Scaffold completo seguro
```

## Stat cards (dashboards)

```dart
DsBigStatCard(
  icon: HugeIcons.strokeRoundedCreditCard,
  value: '\$1,250.00',
  label: 'Spending this month',
  onTap: () => context.push('/client/wallet'),
);

DsMiniStatCard(
  icon: HugeIcons.strokeRoundedFlash,
  value: '3',
  label: 'Active requests',
);
```

## Empty states (lista vacía)

```dart
const DsEmptyState(text: 'No hay reservas');                 // inline mínimo

DsEmptyState.withIcon(                                       // full page
  icon: HugeIcons.strokeRoundedBookmark02,
  text: 'No tienes guardados',
  hint: 'Tocá el marcador en un negocio para añadirlo.',
);

DsEmptyState.withAction(                                     // con CTA
  icon: HugeIcons.strokeRoundedCalendar03,
  text: 'No tienes reservas',
  actionLabel: 'Buscar servicios',
  onAction: () => context.go('/discover'),
);
```

## Card con dueño/owner (proyectos, bookings con staff)

```dart
DsLinkedCard(
  icon: HugeIcons.strokeRoundedFolder01,
  title: 'Reforma cocina',
  subtitle: 'Plomería · Pendiente',
  ownerName: 'Constructora XYZ',
  ownerImage: 'https://...',
  onTap: () => context.push('/business/123'),
);
```

## Toggle binario con badge (filtros)

```dart
DsCountToggle(
  selected: tab,                            // 'a' o 'b'
  left: DsToggleSide(value: 'a', label: 'Bookings', count: 3),
  right: DsToggleSide(value: 'b', label: 'Requests', count: 1),
  onChange: (v) => setState(() => tab = v),
);
```

## Sheets

```dart
// Imperativo (sin URL)
ConnekSheet.show(context, child: BookingDetails(id: 42));

// Reactivo (URL `?id=X` deep-linkable)
late final _sheet = ConnekSheet.attach(this, paramKey: 'id');
// En build:
_sheet.sync(context, builder: (id) => BookingSheet(id: id));
// Abrir desde tap: context.go('/client/bookings?id=42');

// Bottom sheet genérico
showAppBottomSheet(context: context, child: ...);
```

## Diálogos

```dart
// Confirmar acción (devuelve bool?)
final ok = await showConfirmDialog(
  context: context,
  title: '¿Cancelar reserva?',
  description: 'Esta acción no se puede deshacer.',
  destructive: true,                        // botón rojo
);
if (ok == true) { /* proceder */ }

// Dialog genérico
showAppDialog(context: context, child: ...);
```

## Botones

```dart
// Botón con icono + texto, estilo Connek
ActionButton(
  icon: HugeIcons.strokeRoundedAdd01,
  label: 'Nueva reserva',
  onTap: () => ...,
);
```

## Badges / chips

```dart
const CategoryBadge(category: 'Plomería');   // resuelve color del catálogo
const ClientBadge(initials: 'PG');           // avatar de iniciales
```

## Loaders

```dart
const PremiumLoadingScreen();                // splash con animación Connek
```

## Notificaciones

```dart
const NotificationBell();                    // campana con badge unread
```

## Layout / shell

```dart
// Page dentro del shell (auto safe area + header clearance)
return AppPage(
  builder: (top, bottom) => ListView(
    padding: EdgeInsets.only(top: top, bottom: bottom),
    children: [...],
  ),
);

// Page fuera del shell (login, splash, full-screen detail)
return DsSafeScaffold(
  child: Column(children: [...]),
);
```

## Viewers

```dart
// Ver imagen full-screen con pinch-zoom
ImageViewer.show(context, urls: ['https://...'], initialIndex: 0);

// Ver PDF
PdfPreviewPage(url: 'https://...');           // como route o sheet child
```

## Markdown

```dart
MarkdownText('**Hola** _mundo_ con [link](https://...)');
```

## File upload / display

```dart
FileUploadWidget(onUploaded: (url) => ...);   // selector + uploader
FileDisplayWidget(url: 'https://...');         // preview con icono según tipo
```

## Glass effects (transparencias)

```dart
GlassContainer(child: ...);                   // blur backdrop
GlassFabButton(icon: ..., onTap: ...);        // FAB con glass
```

## Profile shell (templates de perfil)

```dart
ProfileShell(
  banner: NetworkImage(...),
  avatar: NetworkImage(...),
  name: 'Petter G.',
  subtitle: 'Cliente desde 2024',
  body: ...,
);
```

## Tokens visuales (sin componente, solo constantes)

```dart
Container(
  padding: const EdgeInsets.all(AppSpacing.md),     // 12px estándar
  decoration: BoxDecoration(
    color: AppPalette.primary,
    borderRadius: BorderRadius.circular(AppRadius.lg),
  ),
);

AnimatedContainer(
  duration: AppDurations.medium,
  curve: AppCurves.entrance,
  ...,
);
```

---

## Regla de oro

> Si tu componente requiere más de 3-4 líneas para invocarse en el caso
> común, **el componente está mal diseñado**. Agregá defaults razonables.
>
> Si tu page tiene `Container(decoration: ...)` o `Padding(EdgeInsets.only(...))`
> con números mágicos, **falta un componente**. Extraelo a `componentes/`.

## Acceso al port shadcn-style

Dentro de `componentes/` (subfolders `data_display/`, `feedback/`, `form/`, `layout/`, `navigation/`, `utils/`, `typography.dart`) viven los 42 archivos del port shadcn. Todos exportados por el barrel:

- **Typography**: `ShadText`, headings (`H1`-`H6`), `BodyText`, `Caption`, `Label`, `Code`.
- **Buttons**: `ShadButton` variantes (primary, secondary, ghost, destructive, link).
- **Cards**: `Card`, `MetricCard`, `KpiCard`, `ServiceCard`.
- **Badges & Avatars**: variantes de status/category badges, avatar groups.
- **Charts**: line, bar, pie, area, sparkline.
- **Tables & Accordions**: data tables ordenables + accordions expandibles.
- **Carousels**: hero, image gallery, testimonial.
- **Navigation**: tabs, breadcrumbs, pagination, dropdown menus.
- **Forms**: inputs, text areas, selects, OTP, date pickers, sliders, radios.
- **Feedback**: dialogs, toasts (snackbars).

Todos consumibles con 1 import desde `core/ui/ui.dart`.
