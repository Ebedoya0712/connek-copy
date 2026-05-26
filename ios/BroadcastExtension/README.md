# iOS Broadcast Upload Extension — manual Xcode setup

Apple no deja que una app de iOS capture lo que está fuera de ella. Para
compartir la pantalla **completa** (no solo Connek) hay que crear un
**Broadcast Upload Extension** — un mini-target separado que iOS arranca
durante la captura. Este README cubre los pasos que **solo se pueden
hacer desde Xcode (en Mac)**. Los archivos fuente (`SampleHandler.swift`,
`Info.plist`, `BroadcastExtension.entitlements`) ya están listos en esta
misma carpeta.

> **Resumen sin tecnicismos:** Apple obliga a tener un proceso aparte que
> grabe la pantalla. Flutter no entra en ese proceso por una limitación
> de RAM de Apple, así que un archivo Swift de 100 líneas hace de puente
> entre el grabador del sistema y nuestra app — eso ya está escrito.
> Solo falta que Xcode lo "registre" como target oficial.

---

## Pre-requisitos

- Mac con Xcode 14+ instalado
- Cuenta de Apple Developer (para crear el App Group)
- El proyecto abierto vía: `cd ios && pod install && open Runner.xcworkspace`

---

## 1. Agregar el target Broadcast Upload Extension

1. En Xcode: **File → New → Target…**
2. Buscar **Broadcast Upload Extension** y darle Next.
3. Llenar el formulario:
   - **Product Name:** `BroadcastExtension`
   - **Team:** tu equipo de Apple Developer
   - **Bundle Identifier:** `com.mycompany.connek.broadcast`
   - **Language:** Swift
   - **Include UI Extension:** ❌ desmarcado
4. Cuando pregunte "Activate scheme?" → **Cancel** (no lo necesitamos).

Xcode crea una carpeta nueva con un `SampleHandler.swift` y un
`Info.plist`. **Sustitúyelos por los que ya están en esta carpeta**:

```
ios/BroadcastExtension/SampleHandler.swift
ios/BroadcastExtension/Info.plist
ios/BroadcastExtension/BroadcastExtension.entitlements
```

(Arrastra cada archivo desde Finder al Project Navigator de Xcode dentro
del nuevo target. Cuando pregunte "Copy items if needed?" → desmarcado;
"Add to targets" → solo `BroadcastExtension`.)

---

## 2. Crear el App Group en Apple Developer

El App Group es la "memoria compartida" entre la extension y la app
principal — sin él no se pueden enviar los frames de pantalla.

1. https://developer.apple.com/account/resources/identifiers/list/applicationGroup
2. Click **+** para crear uno nuevo
3. **Description:** Connek Screen Share Group
4. **Identifier:** `group.com.mycompany.connek`
5. Continue → Register

---

## 3. Activar el App Group en cada target

En Xcode, selecciona el proyecto **Runner** en el Project Navigator,
luego para **CADA UNO** de los dos targets (Runner + BroadcastExtension):

1. Pestaña **Signing & Capabilities**
2. Click **+ Capability** → buscar **App Groups** → doble click
3. Click el **+** dentro de la sección App Groups que apareció
4. Marca el checkbox de `group.com.mycompany.connek`

Si no aparece el group en la lista, click en el botón redondito de
refresh (↻) — Xcode lo descarga del Developer Portal.

---

## 4. Configurar entitlements en BroadcastExtension

Por defecto Xcode crea un entitlements vacío para el nuevo target.
Hay que apuntarlo al archivo correcto:

1. Selecciona el target **BroadcastExtension**
2. Pestaña **Build Settings** → busca **Code Signing Entitlements**
3. Pon: `BroadcastExtension/BroadcastExtension.entitlements`

(Mismo paso para Runner si no apunta ya a `Runner/Runner.entitlements`.)

---

## 5. Asegurar que flutter_webrtc esté en el extension target

El extension necesita acceder al pod de `flutter_webrtc` para usar las
clases compartidas. Edita `ios/Podfile` y agrega esta sección al final
del archivo (después del `post_install`):

```ruby
target 'BroadcastExtension' do
  use_frameworks!
  pod 'flutter_webrtc', :path => '.symlinks/plugins/flutter_webrtc/ios'
end
```

Luego en la terminal:
```bash
cd ios
pod install
```

---

## 6. Probar

1. Conecta un iPhone físico (el simulador no soporta ReplayKit).
2. `flutter run` desde tu Mac.
3. En una llamada → toca el botón **Pantalla** → iOS muestra el picker
   nativo "Iniciar transmisión".
4. Selecciona **Connek Screen Share** y dale "Iniciar transmisión".
5. Sal de la app (presiona el home / cambia a otra app) — los demás
   peers deberían ver tu pantalla completa.

---

## Troubleshooting

| Síntoma | Causa probable |
|---|---|
| Picker no muestra "Connek Screen Share" | El target no tiene `RPBroadcastProcessMode = SampleBuffer` en Info.plist (ya está, no debería pasar) |
| La pantalla se queda en negro para el otro lado | App Group no coincide en ambos targets — re-revisa paso 3 |
| Crash al iniciar broadcast | Bundle Identifier del extension debe terminar en `.broadcast` — coincidir con el del paso 1 |
| Solo se ve la app, no fuera | Falta el target Broadcast Extension (paso 1 nunca se completó) |

## Notas

- **Bundle Identifier** del extension debe ser un prefijo del bundle del
  Runner: si Runner es `com.mycompany.connek`, la extension tiene que
  ser `com.mycompany.connek.<algo>`. Si más adelante cambias el bundle
  del Runner (production builds, etc.) acuérdate de cambiar también el
  de la extension.
- El App Group `group.com.mycompany.connek` está hardcoded en
  `SampleHandler.swift` — si lo cambias, edita la constante
  `appGroupIdentifier` ahí también.
- iOS pide la **categoría de uso** de ReplayKit — eso se hereda de
  `Info.plist` del Runner principal (ya tenemos `NSCameraUsageDescription`
  y `NSMicrophoneUsageDescription` puestos).
