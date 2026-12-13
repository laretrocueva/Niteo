# Niteo

**Niteo** *(del latín niteo: brillar, estar limpio y reluciente)* es una suite nativa de mantenimiento, limpieza segura, auditoría de seguridad y monitorización para **macOS**, construida en **Swift 6** y **SwiftUI**.

> **Filosofía 100% transparente y segura:** Niteo nunca borra archivos críticos del sistema, muestra exactamente cada ruta y tamaño antes de limpiar, envía los elementos a la Papelera por defecto para que puedas deshacer cualquier acción y no utiliza telemetría ni demonios ocultos.

---

## Módulos incluidos (v1.0.0)

| Módulo | Qué hace |
| :--- | :--- |
| **Escaneo Inteligente** | Diagnóstico unificado de limpieza, puntuación de seguridad y salud de rendimiento en un clic. |
| **Limpieza del Sistema** | Cachés de usuario (con lista de exclusión de cachés críticas de macOS/iCloud), registros (`~/Library/Logs`), `Xcode DerivedData`, caché de `Homebrew`, cachés de desarrollo (`npm`, `pip`, `CocoaPods`, `uv`, `Gradle`) y Papelera. |
| **Desinstalador Completo** | Lista las apps de `/Applications` y `~/Applications` con su icono real y detecta automáticamente sus restos en `Application Support`, `Caches`, `Preferences`, `Saved Application State`, `Logs`, `Containers`, `HTTPStorages` y `WebKit`. |
| **Espacio y Duplicados** | **Mapa de Espacio (Space Lens)** interactivo con navegación por carpetas, **Buscador de Archivos Grandes** (con filtros por umbral y tipo) y **Buscador de Duplicados exactos** en 3 etapas con **SHA-256 (`CryptoKit`)** que siempre protege al menos 1 copia original. |
| **Auditoría de Seguridad** | Comprobación real de **FileVault**, **Gatekeeper**, **SIP**, **Firewall** y actualizaciones; inspector de **`LaunchAgents` / `LaunchDaemons`** con verificación `codesign`; y verificador de firmas de todas las apps en `/Applications`. |
| **Mantenimiento y Salud** | Reinicio de caché de Quick Look, reconstrucción de LaunchServices (*Abrir con…*), vaciado de caché DNS, archivado seguro de descargas antiguas (>60 días), **salud y ciclos de batería** y **exportación de informe de salud en Markdown**. |
| **Monitor y Barra de Menú** | Telemetría Darwin/Mach en vivo cada 2s (**CPU**, **RAM Activa/Comprimida**, **Disco APFS**, **Red subida/bajada**, **Batería** y **Top procesos**) + widget compacto en la barra superior de macOS (`MenuBarExtra`). |

---

## Arquitectura

```text
Niteo/
├── App/          # NiteoApp (WindowGroup + MenuBarExtra) y AppState (@Observable)
├── Models/       # Modelos Sendable (Limpieza, Desinstalador, Espacio, Seguridad, Métricas)
├── Services/     # Actores Swift 6 (JunkScanner, SafeCleaner, AppUninstaller, SpaceLens,
│                 #   DuplicateFinder SHA-256, SecurityAudit, Maintenance, SystemMonitor)
├── Views/        # Interfaz 100% SwiftUI nativa para macOS
└── Resources/    # Assets (icono nativo 16px–1024px) e Info.plist
```

---

## Requisitos y Compilación

- **macOS 15.0+** (Apple Silicon o Intel)
- **Xcode 16+**
- **XcodeGen** (`brew install xcodegen`)

```bash
git clone https://github.com/laretrocueva/Niteo.git
cd Niteo
xcodegen generate
open Niteo.xcodeproj
```

### Compilar y ejecutar tests desde terminal

```bash
xcodebuild -project Niteo.xcodeproj -scheme Niteo -configuration Debug test
```

### Empaquetar en `.dmg` (Firma local o Developer ID + Notarización)

```bash
# DMG firmado localmente (ad-hoc)
./scripts/package_dmg.sh

# DMG firmado con Apple Developer ID y notarizado con Apple
DEVELOPER_ID="Developer ID Application: Tu Nombre (TEAMID)" \
NOTARY_PROFILE="niteo-notary" \
./scripts/package_dmg.sh
```

---

## Licencia

Distribuido bajo licencia [MIT](LICENSE).
