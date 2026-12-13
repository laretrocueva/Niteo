import Foundation

enum CleanupCategoryKind: String, CaseIterable, Identifiable, Sendable {
    case userCaches
    case userLogs
    case xcodeDerivedData
    case homebrewCache
    case developerCaches
    case trash

    var id: String { rawValue }

    var title: String {
        switch self {
        case .userCaches: "Cachés de usuario"
        case .userLogs: "Registros (Logs)"
        case .xcodeDerivedData: "Caché de Xcode"
        case .homebrewCache: "Caché de Homebrew"
        case .developerCaches: "Cachés de desarrollo"
        case .trash: "Papelera"
        }
    }

    var description: String {
        switch self {
        case .userCaches: "Archivos temporales que las aplicaciones regeneran automáticamente."
        case .userLogs: "Registros antiguos de diagnóstico y actividad de aplicaciones."
        case .xcodeDerivedData: "Compilaciones intermedias e índices en DerivedData de Xcode."
        case .homebrewCache: "Paquetes descargados previamente por Homebrew."
        case .developerCaches: "Cachés de npm, pip, CocoaPods, uv y TypeScript si están presentes."
        case .trash: "Elementos que ya están esperando en la Papelera de macOS."
        }
    }

    var systemImage: String {
        switch self {
        case .userCaches: "folder.badge.gearshape"
        case .userLogs: "doc.text.magnifyingglass"
        case .xcodeDerivedData: "hammer.circle"
        case .homebrewCache: "shippingbox"
        case .developerCaches: "terminal"
        case .trash: "trash"
        }
    }

    var displayPath: String {
        switch self {
        case .userCaches: "~/Library/Caches"
        case .userLogs: "~/Library/Logs"
        case .xcodeDerivedData: "~/Library/Developer/Xcode/DerivedData"
        case .homebrewCache: "~/Library/Caches/Homebrew"
        case .developerCaches: "~/.npm, pip, CocoaPods, uv"
        case .trash: "~/.Trash"
        }
    }

    var defaultSelected: Bool {
        switch self {
        case .userCaches, .userLogs, .xcodeDerivedData, .homebrewCache, .developerCaches: true
        case .trash: false
        }
    }
}

struct CleanupItem: Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    let url: URL
    let sizeBytes: Int64
    let category: CleanupCategoryKind
    var isSelected: Bool
    let modifiedDate: Date?

    init(
        id: UUID = UUID(),
        name: String,
        url: URL,
        sizeBytes: Int64,
        category: CleanupCategoryKind,
        isSelected: Bool? = nil,
        modifiedDate: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.url = url
        self.sizeBytes = sizeBytes
        self.category = category
        self.isSelected = isSelected ?? category.defaultSelected
        self.modifiedDate = modifiedDate
    }
}

struct CleanupCategoryResult: Identifiable, Sendable {
    let kind: CleanupCategoryKind
    var items: [CleanupItem]
    let accessDenied: Bool

    var id: CleanupCategoryKind { kind }

    var totalBytes: Int64 {
        items.reduce(0) { $0 + $1.sizeBytes }
    }

    var selectedBytes: Int64 {
        items.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
    }

    var selectedCount: Int {
        items.filter(\.isSelected).count
    }

    var allSelected: Bool {
        !items.isEmpty && items.allSatisfy(\.isSelected)
    }
}

struct CleanFailure: Identifiable, Sendable {
    let id: UUID
    let itemName: String
    let reason: String

    init(id: UUID = UUID(), itemName: String, reason: String) {
        self.id = id
        self.itemName = itemName
        self.reason = reason
    }
}

struct CleanReport: Sendable {
    let cleanedCount: Int
    let freedBytes: Int64
    let movedToTrashCount: Int
    let permanentlyRemovedCount: Int
    let failures: [CleanFailure]
    let timestamp: Date

    init(
        cleanedCount: Int,
        freedBytes: Int64,
        movedToTrashCount: Int,
        permanentlyRemovedCount: Int,
        failures: [CleanFailure],
        timestamp: Date = Date()
    ) {
        self.cleanedCount = cleanedCount
        self.freedBytes = freedBytes
        self.movedToTrashCount = movedToTrashCount
        self.permanentlyRemovedCount = permanentlyRemovedCount
        self.failures = failures
        self.timestamp = timestamp
    }
}

enum ByteFormatting {
    static func format(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useBytes, .useKB, .useMB, .useGB, .useTB]
        return formatter.string(fromByteCount: max(0, bytes))
    }

    static func format(_ bytes: UInt64) -> String {
        let clamped = bytes > UInt64(Int64.max) ? Int64.max : Int64(bytes)
        return format(clamped)
    }

    static func formatSpeed(_ bytesPerSecond: Double) -> String {
        let clamped = Int64(max(0, bytesPerSecond))
        return "\(format(clamped))/s"
    }
}
