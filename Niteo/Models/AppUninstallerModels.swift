import Foundation

enum ResidualKind: String, Sendable {
    case appBundle = "Aplicación"
    case appSupport = "Application Support"
    case caches = "Caché"
    case preferences = "Preferencias"
    case savedState = "Estado guardado"
    case logs = "Registros"
    case containers = "Contenedor"
    case httpStorage = "Almacenamiento HTTP"
    case webKit = "WebKit"
}

struct AppResidualItem: Identifiable, Hashable, Sendable {
    let id: UUID
    let url: URL
    let name: String
    let kind: ResidualKind
    let sizeBytes: Int64
    var isSelected: Bool

    init(
        id: UUID = UUID(),
        url: URL,
        name: String,
        kind: ResidualKind,
        sizeBytes: Int64,
        isSelected: Bool = true
    ) {
        self.id = id
        self.url = url
        self.name = name
        self.kind = kind
        self.sizeBytes = sizeBytes
        self.isSelected = isSelected
    }
}

struct InstalledAppInfo: Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    let bundleIdentifier: String?
    let version: String
    let appURL: URL
    let appSizeBytes: Int64
    let isRunning: Bool
    var residuals: [AppResidualItem]

    init(
        id: UUID = UUID(),
        name: String,
        bundleIdentifier: String?,
        version: String,
        appURL: URL,
        appSizeBytes: Int64,
        isRunning: Bool = false,
        residuals: [AppResidualItem] = []
    ) {
        self.id = id
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.version = version
        self.appURL = appURL
        self.appSizeBytes = appSizeBytes
        self.isRunning = isRunning
        self.residuals = residuals
    }

    var totalBytes: Int64 {
        appSizeBytes + residuals.reduce(0) { $0 + $1.sizeBytes }
    }

    var selectedResidualBytes: Int64 {
        residuals.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
    }

    var totalSelectedBytes: Int64 {
        appSizeBytes + selectedResidualBytes
    }
}

struct UninstallReport: Sendable {
    let appName: String
    let trashedCount: Int
    let freedBytes: Int64
    let failures: [CleanFailure]
}
