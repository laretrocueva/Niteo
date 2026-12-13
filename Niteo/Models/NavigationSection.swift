import Foundation

enum NavigationSection: String, CaseIterable, Identifiable, Hashable {
    case smartScan
    case cleanup
    case monitor
    case uninstaller
    case spaceLens
    case security

    var id: String { rawValue }

    var title: String {
        switch self {
        case .smartScan: "Escaneo Inteligente"
        case .cleanup: "Limpieza del Sistema"
        case .monitor: "Monitor de Rendimiento"
        case .uninstaller: "Desinstalador"
        case .spaceLens: "Archivos Grandes"
        case .security: "Auditoría de Seguridad"
        }
    }

    var subtitle: String {
        switch self {
        case .smartScan: "Revisa y libera espacio de forma segura"
        case .cleanup: "Cachés, registros y restos de desarrollo"
        case .monitor: "CPU, memoria RAM y disco en tiempo real"
        case .uninstaller: "Elimina apps junto a sus archivos residuales"
        case .spaceLens: "Encuentra los archivos más pesados y antiguos"
        case .security: "FileVault, Firewall, Gatekeeper y firmas de apps"
        }
    }

    var systemImage: String {
        switch self {
        case .smartScan: "sparkles"
        case .cleanup: "trash.circle"
        case .monitor: "gauge.with.dots.needle.67percent"
        case .uninstaller: "xmark.app"
        case .spaceLens: "externaldrive.badge.questionmark"
        case .security: "checkmark.shield"
        }
    }

    var phaseBadge: String? {
        switch self {
        case .smartScan, .cleanup, .monitor: nil
        case .uninstaller, .spaceLens: "Fase 2"
        case .security: "Fase 3"
        }
    }

    var isAvailable: Bool {
        phaseBadge == nil
    }
}
