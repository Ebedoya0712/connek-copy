# AppHeader - Header Independiente

## Descripción
El `AppHeader` es ahora un widget completamente independiente del layout principal. **NO está fijo** y se desplaza naturalmente con el contenido de la página.

## Características
- ✅ **100% Separado del Layout**: No está anclado ni fijo en ninguna parte
- ✅ **Scrollable**: Se mueve con el contenido de la página
- ✅ **Diseño de Píldora Unificada**: AppBar y tabs en una sola caja elegante
- ✅ **Glassmorphism**: Efecto de desenfoque y transparencia premium
- ✅ **Personalizable**: Acepta título, acciones, tabs y widgets personalizados

## Uso Básico

### 1. Importar el widget
```dart
import 'package:akucode/core/widgets/app_header.dart';
```

### 2. Usar en tu página
```dart
class MiPagina extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // El header se desplaza con el contenido
        AppHeader(
          title: 'Mi Página',
          showBackButton: true,
          actions: [
            HeaderAction(
              icon: Icons.search,
              route: '/search',
            ),
            HeaderAction(
              icon: Icons.notifications,
              onTap: () {
                // Acción personalizada
              },
            ),
          ],
        ),
        
        // Tu contenido aquí
        Expanded(
          child: ListView(
            children: [
              // ... tu contenido
            ],
          ),
        ),
      ],
    );
  }
}
```

### 3. Con Tabs
```dart
AppHeader(
  title: 'Dashboard',
  tabs: [
    {
      'label': 'Reservas',
      'icon': Icons.calendar_today,
      'route': '/client/bookings',
    },
    {
      'label': 'Servicios',
      'icon': Icons.business,
      'route': '/client/services',
    },
  ],
)
```

### 4. Con Widget Personalizado en el Bottom
```dart
AppHeader(
  title: 'Clientes',
  bottomWidget: Container(
    padding: EdgeInsets.all(16),
    child: SearchBar(
      hintText: 'Buscar clientes...',
    ),
  ),
)
```

## Parámetros

| Parámetro | Tipo | Descripción | Requerido |
|-----------|------|-------------|-----------|
| `title` | `String?` | Título del header | No |
| `titleWidget` | `Widget?` | Widget personalizado para el título | No |
| `actions` | `List<HeaderAction>` | Acciones en la derecha del header | No |
| `showProfile` | `bool` | Mostrar el botón de perfil | No (default: true) |
| `showBackButton` | `bool` | Mostrar botón de retroceso | No (default: false) |
| `tabs` | `List<dynamic>` | Lista de tabs | No |
| `bottomWidget` | `Widget?` | Widget personalizado debajo del header | No |
| `isDark` | `bool` | Modo oscuro | No (default: false) |

## HeaderAction

```dart
HeaderAction(
  icon: Icons.settings,      // Ícono a mostrar
  route: '/settings',        // Ruta a navegar (opcional)
  onTap: () { },            // Callback personalizado (opcional)
  color: Colors.blue,        // Color del ícono (opcional)
)
```

## Ejemplo Completo con Scroll

```dart
class ClientBookingsPage extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        children: [
          // Header que se desplaza con el contenido
          AppHeader(
            title: 'Reservas',
            showBackButton: true,
            tabs: [
              {'label': 'Todas', 'route': '/client/bookings'},
              {'label': 'Próximas', 'route': '/client/bookings/upcoming'},
              {'label': 'Completadas', 'route': '/client/bookings/completed'},
            ],
            actions: [
              HeaderAction(
                icon: Icons.filter_list,
                onTap: () => _showFilters(context),
              ),
            ],
          ),
          
          // Contenido de la página
          Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              children: [
                BookingCard(),
                BookingCard(),
                BookingCard(),
                // ... más contenido
              ],
            ),
          ),
        ],
      ),
    );
  }
}
```

## Notas Importantes

1. **No está fijo**: El header se desplaza con el contenido. Si necesitas que permanezca visible, envuélvelo en un `SliverAppBar` o similar.

2. **Tabs requieren DefaultTabController**: Si usas tabs, asegúrate de envolver tu página en un `DefaultTabController`:
```dart
DefaultTabController(
  length: 3,
  child: MiPagina(),
)
```

3. **Diseño Responsive**: El header se adapta automáticamente al tema claro/oscuro del sistema.

4. **Separación del Layout**: El `AppLayout` ya NO renderiza ningún header. Cada página es responsable de agregar su propio header si lo necesita.
