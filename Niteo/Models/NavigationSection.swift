import Foundation

enum NavigationSection: String, CaseIterable, Identifiable, Hashable {
    case smartScan
    case cleanup
    case uninstaller
    case spaceLens
    case security
    case maintenance
    case monitor

    var id: String { rawValue }

    var title: String {
        switch self {
        case .smartScan: "Escaneo Inteligente"
        case .cleanup: "Limpieza del Sistema"
        case .uninstaller: "Desinstalador"
        case .spaceLens: "Espacio y Duplicados"
        case .security: "Auditoría de Seguridad"
        case .maintenance: "Mantenimiento"
        case .monitor: "Monitor de Rendimiento"
        }
    }

    var subtitle: String {
        switch self {
        case .smartScan: "Diagnóstico global de limpieza, seguridad y rendimiento"
        case .cleanup: "Cachés de usuario, logs, Xcode, Homebrew y desarrollo"
        case .uninstaller: "Desinstala apps junto a todos sus archivos residuales"
        case .spaceLens: "Mapa de carpetas, archivos pesados y duplicados SHA-256"
        case .security: "FileVault, Firewall, Gatekeeper, SIP, firmas y LaunchAgents"
        case .maintenance: "Tareas seguras de mantenimiento y salud de batería"
        case .monitor: "CPU, memoria RAM, red, disco y procesos en tiempo real"
        }
    }

    var systemImage: String {
        switch self {
        case .smartScan: "sparkles"
        case .cleanup: "trash.circle"
        case .uninstaller: "xmark.app"
        case .spaceLens: "externaldrive.badge.questionmark"
        case .security: "checkmark.shield"
        case .maintenance: "wrench.and.screwdriver"
        case .monitor: "gauge.with.dots.needle.67percent"
        }
    }

    enum Group: String, CaseIterable {
        case main = "Principal"
        case cleaning = "Espacio y Apps"
        case system = "Sistema y Seguridad"
    }

    var group: Group {
        switch self {
        case .smartScan: .main
        case .cleanup, .uninstaller, .spaceLens: .cleaning
        case .security, .maintenance, .monitor: .system
        }
    }
}
