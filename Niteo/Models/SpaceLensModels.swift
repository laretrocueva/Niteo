import Foundation

enum LargeFileTypeFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "Todos"
    case video = "Vídeos"
    case images = "Imágenes"
    case archives = "Comprimidos / DMG"
    case documents = "Documentos"
    case audio = "Audio"
    case other = "Otros"

    var id: String { rawValue }

    static func classify(fileExtension ext: String) -> LargeFileTypeFilter {
        switch ext.lowercased() {
        case "mp4", "mov", "mkv", "avi", "webm", "m4v": .video
        case "png", "jpg", "jpeg", "heic", "webp", "tiff", "psd", "raw", "dng": .images
        case "zip", "dmg", "pkg", "tar", "gz", "tgz", "7z", "rar", "iso", "xz": .archives
        case "pdf", "doc", "docx", "pages", "key", "ppt", "pptx", "xls", "xlsx", "csv": .documents
        case "mp3", "wav", "flac", "aac", "m4a", "aiff": .audio
        default: .other
        }
    }
}

enum LargeFileSizeThreshold: Int64, CaseIterable, Identifiable, Sendable {
    case mb25 = 25_000_000
    case mb50 = 50_000_000
    case mb100 = 100_000_000
    case mb500 = 500_000_000
    case gb1 = 1_000_000_000

    var id: Int64 { rawValue }

    var label: String {
        switch self {
        case .mb25: "> 25 MB"
        case .mb50: "> 50 MB"
        case .mb100: "> 100 MB"
        case .mb500: "> 500 MB"
        case .gb1: "> 1 GB"
        }
    }
}

struct LargeFileItem: Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    let url: URL
    let sizeBytes: Int64
    let modifiedDate: Date?
    let typeCategory: LargeFileTypeFilter
    var isSelected: Bool

    init(
        id: UUID = UUID(),
        name: String,
        url: URL,
        sizeBytes: Int64,
        modifiedDate: Date?,
        typeCategory: LargeFileTypeFilter,
        isSelected: Bool = false
    ) {
        self.id = id
        self.name = name
        self.url = url
        self.sizeBytes = sizeBytes
        self.modifiedDate = modifiedDate
        self.typeCategory = typeCategory
        self.isSelected = isSelected
    }
}

struct SpaceLensEntry: Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    let url: URL
    let sizeBytes: Int64
    let isDirectory: Bool

    init(id: UUID = UUID(), name: String, url: URL, sizeBytes: Int64, isDirectory: Bool) {
        self.id = id
        self.name = name
        self.url = url
        self.sizeBytes = sizeBytes
        self.isDirectory = isDirectory
    }
}

struct DuplicateFileEntry: Identifiable, Hashable, Sendable {
    let id: UUID
    let url: URL
    let name: String
    let modifiedDate: Date?
    var isSelectedForRemoval: Bool

    init(
        id: UUID = UUID(),
        url: URL,
        name: String,
        modifiedDate: Date?,
        isSelectedForRemoval: Bool
    ) {
        self.id = id
        self.url = url
        self.name = name
        self.modifiedDate = modifiedDate
        self.isSelectedForRemoval = isSelectedForRemoval
    }
}

struct DuplicateGroup: Identifiable, Sendable {
    let id: UUID
    let sha256: String
    let fileSizeBytes: Int64
    var files: [DuplicateFileEntry]

    init(id: UUID = UUID(), sha256: String, fileSizeBytes: Int64, files: [DuplicateFileEntry]) {
        self.id = id
        self.sha256 = sha256
        self.fileSizeBytes = fileSizeBytes
        self.files = files
    }

    var reclaimableBytes: Int64 {
        let removableCount = files.filter(\.isSelectedForRemoval).count
        return Int64(removableCount) * fileSizeBytes
    }

    var maxSafeRemovableCount: Int {
        max(0, files.count - 1)
    }
}
