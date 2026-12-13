import Foundation

enum SecurityStatusLevel: String, Sendable {
    case secure
    case warning
    case info

    var label: String {
        switch self {
        case .secure: "Protegido"
        case .warning: "Revisar"
        case .info: "Información"
        }
    }
}

struct SecurityCheckItem: Identifiable, Sendable {
    let id: String
    let title: String
    let status: SecurityStatusLevel
    let summary: String
    let recommendation: String
    let systemImage: String
}

enum LaunchItemScope: String, Sendable {
    case userAgent = "Usuario (LaunchAgent)"
    case globalAgent = "Sistema (LaunchAgent)"
    case globalDaemon = "Sistema (LaunchDaemon)"

    var canUserRemove: Bool {
        self == .userAgent
    }
}

enum CodeSignTrust: String, Sendable {
    case appleSigned = "Firmado por Apple"
    case developerSigned = "Firmado (Desarrollador)"
    case adHoc = "Firma local / Ad-hoc"
    case unsigned = "Sin firma"
    case unknown = "Sin binario verificable"
}

struct LaunchItemInfo: Identifiable, Hashable, Sendable {
    let id: UUID
    let label: String
    let plistURL: URL
    let executablePath: String?
    let scope: LaunchItemScope
    let runAtLoad: Bool
    let keepAlive: Bool
    let isDisabled: Bool
    let signatureTrust: CodeSignTrust

    init(
        id: UUID = UUID(),
        label: String,
        plistURL: URL,
        executablePath: String?,
        scope: LaunchItemScope,
        runAtLoad: Bool,
        keepAlive: Bool,
        isDisabled: Bool,
        signatureTrust: CodeSignTrust
    ) {
        self.id = id
        self.label = label
        self.plistURL = plistURL
        self.executablePath = executablePath
        self.scope = scope
        self.runAtLoad = runAtLoad
        self.keepAlive = keepAlive
        self.isDisabled = isDisabled
        self.signatureTrust = signatureTrust
    }
}

struct AppSignatureResult: Identifiable, Sendable {
    let id: UUID
    let appName: String
    let appURL: URL
    let trust: CodeSignTrust
    let authority: String

    init(id: UUID = UUID(), appName: String, appURL: URL, trust: CodeSignTrust, authority: String) {
        self.id = id
        self.appName = appName
        self.appURL = appURL
        self.trust = trust
        self.authority = authority
    }
}

struct SecurityAuditSnapshot: Sendable {
    let timestamp: Date
    let checks: [SecurityCheckItem]
    let launchItems: [LaunchItemInfo]

    var scorePercent: Int {
        guard !checks.isEmpty else { return 0 }
        let passed = checks.filter { $0.status == .secure }.count
        return Int((Double(passed) / Double(checks.count) * 100).rounded())
    }
}

enum MaintenanceTaskKind: String, CaseIterable, Identifiable, Sendable {
    case flushQuickLook
    case rebuildLaunchServices
    case flushDNSCache
    case cleanOldDownloads

    var id: String { rawValue }

    var title: String {
        switch self {
        case .flushQuickLook: "Reiniciar caché de Quick Look"
        case .rebuildLaunchServices: "Reconstruir menú «Abrir con…»"
        case .flushDNSCache: "Vaciar caché DNS de macOS"
        case .cleanOldDownloads: "Archivar descargas de más de 60 días"
        }
    }

    var subtitle: String {
        switch self {
        case .flushQuickLook: "Soluciona miniaturas corruptas o lentas en Finder usando qlmanage."
        case .rebuildLaunchServices: "Elimina apps duplicadas en el menú contextual «Abrir con…»."
        case .flushDNSCache: "Refresca la resolución DNS local para corregir fallos de conexión."
        case .cleanOldDownloads: "Mueve de forma segura a la Papelera archivos de ~/Downloads sin modificar en 60+ días."
        }
    }

    var systemImage: String {
        switch self {
        case .flushQuickLook: "eye.circle"
        case .rebuildLaunchServices: "arrow.triangle.2.circlepath.circle"
        case .flushDNSCache: "network"
        case .cleanOldDownloads: "arrow.down.doc"
        }
    }

    var requiresConfirmation: Bool {
        self == .cleanOldDownloads
    }
}

struct MaintenanceTaskResult: Identifiable, Sendable {
    let id: UUID
    let kind: MaintenanceTaskKind
    let succeeded: Bool
    let message: String
    let timestamp: Date

    init(id: UUID = UUID(), kind: MaintenanceTaskKind, succeeded: Bool, message: String, timestamp: Date = Date()) {
        self.id = id
        self.kind = kind
        self.succeeded = succeeded
        self.message = message
        self.timestamp = timestamp
    }
}
