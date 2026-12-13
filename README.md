# Niteo

**Niteo** *(del latín niteo: brillar, estar limpio y reluciente)* es una aplicación nativa de mantenimiento, limpieza segura y monitorización para **macOS**, construida en **Swift 6** y **SwiftUI**.

> Diseñada para ser transparente, rápida y segura: siempre muestra exactamente qué archivos ha encontrado, cuánto espacio ocupan y envía los elementos de caché/registros a la Papelera por defecto para que puedas recuperarlos si lo necesitas.

## Características (Fase 1 — v0.1.0)

- **Escaneo Inteligente:** análisis rápido de cachés de usuario, registros, cachés de desarrollo (Xcode `DerivedData`, Homebrew) y Papelera con cálculo exacto de espacio recuperable.
- **Limpieza Segura:** validación estricta de rutas permitidas, protección de cachés críticas de macOS/iCloud, vista previa elemento a elemento, botón *Mostrar en Finder* y borrado seguro a la Papelera.
- **Monitor de Rendimiento en tiempo real:** telemetría nativa con APIs de Darwin/Mach para **CPU**, **Memoria RAM** (Activa, Reservada y Comprimida) y **Disco APFS**.
- **Widget en la Barra de Menú:** acceso rápido al estado de CPU, RAM y disco directamente desde la barra superior de macOS.

## Hoja de Ruta

- [x] **Fase 1:** UI nativa SwiftUI, Escaneo Inteligente, Limpieza Segura de cachés/logs/Xcode/Homebrew y Monitor en la Barra de Menú.
- [ ] **Fase 2:** Desinstalador completo de aplicaciones (con detección de archivos residuales) y Explorador visual de archivos grandes y antiguos.
- [ ] **Fase 3:** Auditoría de Seguridad de macOS (FileVault, Firewall, Gatekeeper, SIP, verificación de firmas `codesign` e inspección de `LaunchAgents`).
- [ ] **Fase 4:** Empaquetado `.dmg`, firma con `Developer ID` y notarización automática.

## Requisitos y Compilación

- macOS 15.0 o superior
- Xcode 16+ (probado en Xcode 27.2 / macOS 27.2 Apple Silicon)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)

```bash
git clone https://github.com/laretrocueva/Niteo.git
cd Niteo
xcodegen generate
open Niteo.xcodeproj
```

O compilar directamente desde terminal:

```bash
xcodebuild -project Niteo.xcodeproj -scheme Niteo -configuration Debug build
```

## Licencia

Distribuido bajo licencia [MIT](LICENSE).
