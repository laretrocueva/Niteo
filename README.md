<p align="center">
  <img src="assets/niteo-icon.png" width="128" height="128" alt="Niteo Icon" />
</p>

<h1 align="center">Niteo</h1>

<p align="center">
  <strong>Suite nativa de limpieza segura, mantenimiento, auditoría de seguridad y monitorización para macOS.</strong><br/>
  <em>Del latín <code>niteo</code>: brillar, estar limpio y reluciente.</em>
</p>

<p align="center">
  <a href="https://github.com/laretrocueva/Niteo/releases/latest">
    <img src="https://img.shields.io/github/v/release/laretrocueva/Niteo?style=for-the-badge&color=0EA5E9" alt="Latest Release" />
  </a>
  <a href="https://github.com/laretrocueva/Niteo/actions/workflows/ci.yml">
    <img src="https://img.shields.io/github/actions/workflow/status/laretrocueva/Niteo/ci.yml?style=for-the-badge&label=CI" alt="CI Status" />
  </a>
  <img src="https://img.shields.io/badge/macOS-15.0%2B-000000?style=for-the-badge&logo=apple&logoColor=white" alt="macOS 15+" />
  <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=for-the-badge&logo=swift&logoColor=white" alt="Swift 6" />
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-MIT-22C55E?style=for-the-badge" alt="MIT License" />
  </a>
</p>

<p align="center">
  <a href="https://github.com/laretrocueva/Niteo/releases/latest"><strong>Descargar Niteo-1.1.0-macOS.dmg</strong></a> ·
  <a href="#módulos-incluidos">Características</a> ·
  <a href="#compilación-y-empaquetado">Compilar desde código</a>
</p>

---

> **100% transparente, local y seguro:** Niteo nunca borra archivos críticos del sistema, muestra cada ruta y tamaño exacto antes de actuar, envía los archivos a la Papelera por defecto para poder deshacer cualquier limpieza y funciona sin telemetría ni procesos ocultos.

## Módulos incluidos

| Módulo | Descripción |
| :--- | :--- |
| **Escaneo Inteligente** | Diagnóstico global en un clic: espacio recuperable, puntuación de seguridad de macOS y rendimiento en tiempo real. |
| **Limpieza del Sistema** | Cachés de usuario (con exclusión de cachés críticas de macOS/iCloud), registros (`~/Library/Logs`), `Xcode DerivedData`, caché de `Homebrew`, cachés de desarrollo (`npm`, `pip`, `CocoaPods`, `uv`, `Gradle`) y Papelera. |
| **Desinstalador Completo** | Lista aplicaciones de `/Applications` y `~/Applications` con icono nativo y localiza sus archivos residuales en `Application Support`, `Caches`, `Preferences`, `Saved Application State`, `Logs`, `Containers`, `HTTPStorages` y `WebKit`. |
| **Espacio y Duplicados** | **Mapa de Espacio (Space Lens)** interactivo por carpetas, **Buscador de Archivos Grandes** (por tamaño y tipo) y **Buscador de Duplicados exactos SHA-256 (`CryptoKit`)** que siempre protege al menos 1 copia original. |
| **Auditoría de Seguridad** | Comprobación real de **FileVault**, **Gatekeeper**, **SIP**, **Firewall** y actualizaciones; inspector de **`LaunchAgents` / `LaunchDaemons`** con verificación `codesign`; y verificador de firmas digitales de apps en `/Applications`. |
| **Mantenimiento y Batería** | **Salud real de la batería** desde IOKit (`AppleRawMaxCapacity / DesignCapacity`, `mAh` reales vs. fábrica, ciclos restantes, vatios y voltaje), reinicio de Quick Look, reconstrucción de LaunchServices (*Abrir con…*), caché DNS, archivado de descargas >60 días y **exportación de informe de salud en Markdown**. |
| **Monitor, RAM y Barra de Menú** | Telemetría Darwin/Mach en vivo cada 2s (**CPU**, **RAM Activa/Comprimida/Purgable**, **Disco APFS**, **Red subida/bajada**, **Batería** y **Top procesos**), **Liberador de Memoria RAM (`/usr/sbin/purge`)** con cierre seguro de apps pesadas (incluyendo procesos auxiliares) y widget en la barra superior (`MenuBarExtra`). |

---

## Instalación rápida (DMG)

1. Descarga **`Niteo-1.1.0-macOS.dmg`** desde la sección de [Releases](https://github.com/laretrocueva/Niteo/releases/latest).
2. Abre el `.dmg` y arrastra **Niteo** a tu carpeta **Aplicaciones**.
3. *(Nota sobre firma)* La versión open-source en GitHub Releases se distribuye con firma local (*ad-hoc*). Si macOS muestra un aviso la primera vez que la abres:
   - Ve a **Ajustes del Sistema → Privacidad y seguridad → Abrir igualmente**, o
   - Ejecuta una vez en Terminal: `xattr -cr /Applications/Niteo.app`

---

## Arquitectura

```text
Niteo/
├── Niteo/
│   ├── App/          # NiteoApp (WindowGroup + MenuBarExtra) y AppState (@Observable)
│   ├── Models/       # Modelos Sendable (Limpieza, Desinstalador, Espacio, Seguridad, Métricas)
│   ├── Services/     # Actores Swift 6 (JunkScanner, SafeCleaner, AppUninstaller, SpaceLens,
│   │                 #   DuplicateFinder SHA-256, SecurityAudit, Maintenance, SystemMonitor)
│   ├── Views/        # Interfaz 100% SwiftUI nativa para macOS
│   └── Resources/    # Assets (AppIcon 16px–1024px) e Info.plist
├── NiteoTests/       # Pruebas unitarias XCTest (12 tests cubriendo todos los motores)
├── scripts/          # Empaquetador Release .dmg (ad-hoc o Developer ID + notarización)
└── project.yml       # Especificación XcodeGen
```

---

## Compilación y empaquetado

### Requisitos
- **macOS 15.0+** (Apple Silicon o Intel)
- **Xcode 16+**
- **XcodeGen** (`brew install xcodegen`)

### Compilar y ejecutar tests

```bash
git clone https://github.com/laretrocueva/Niteo.git
cd Niteo
xcodegen generate
xcodebuild -project Niteo.xcodeproj -scheme Niteo -configuration Debug test
```

### Generar imagen `.dmg`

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

Distribuido bajo licencia [MIT](LICENSE) © 2026 Plodi.
