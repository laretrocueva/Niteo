import Foundation

struct ScanLocations: Sendable {
    let userCaches: URL
    let userLogs: URL
    let xcodeDerivedData: URL
    let homebrewCache: URL
    let trash: URL

    static var standard: ScanLocations {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let library = home.appendingPathComponent("Library", isDirectory: true)
        let caches = library.appendingPathComponent("Caches", isDirectory: true)
        return ScanLocations(
            userCaches: caches,
            userLogs: library.appendingPathComponent("Logs", isDirectory: true),
            xcodeDerivedData: library
                .appendingPathComponent("Developer", isDirectory: true)
                .appendingPathComponent("Xcode", isDirectory: true)
                .appendingPathComponent("DerivedData", isDirectory: true),
            homebrewCache: caches.appendingPathComponent("Homebrew", isDirectory: true),
            trash: home.appendingPathComponent(".Trash", isDirectory: true)
        )
    }

    func url(for kind: CleanupCategoryKind) -> URL {
        switch kind {
        case .userCaches: userCaches
        case .userLogs: userLogs
        case .xcodeDerivedData: xcodeDerivedData
        case .homebrewCache: homebrewCache
        case .trash: trash
        }
    }

    var allRoots: [URL] {
        CleanupCategoryKind.allCases.map { url(for: $0).standardizedFileURL }
    }
}

actor JunkScannerService {
    private let locations: ScanLocations

    /// System-critical caches that Niteo never touches.
    private static let protectedCacheNames: Set<String> = [
        "CloudKit",
        "FamilyCircle",
        "GameKit",
        "Homebrew", // Handled in its own dedicated category
        "com.apple.HomeKit",
        "com.apple.Safari",
        "com.apple.Spotlight",
        "com.apple.akd",
        "com.apple.ap.adprivacyd",
        "com.apple.bird",
        "com.apple.cloudd",
        "com.apple.containermanagerd",
        "com.apple.iCloudHelper",
        "com.apple.nsurlsessiond",
        "com.apple.parsecd",
        "io.github.laretrocueva.niteo"
    ]

    init(locations: ScanLocations = .standard) {
        self.locations = locations
    }

    func scanAll(
        onProgress: (@Sendable (CleanupCategoryKind) -> Void)? = nil
    ) async -> [CleanupCategoryResult] {
        var results: [CleanupCategoryResult] = []
        for kind in CleanupCategoryKind.allCases {
            if Task.isCancelled { break }
            onProgress?(kind)
            let result = scanCategory(kind)
            results.append(result)
        }
        return results
    }

    func scanCategory(_ kind: CleanupCategoryKind) -> CleanupCategoryResult {
        let rootURL = locations.url(for: kind)
        let fm = FileManager.default

        guard fm.fileExists(atPath: rootURL.path) else {
            return CleanupCategoryResult(kind: kind, items: [], accessDenied: false)
        }

        let entries: [URL]
        do {
            entries = try fm.contentsOfDirectory(
                at: rootURL,
                includingPropertiesForKeys: [
                    .isDirectoryKey,
                    .isSymbolicLinkKey,
                    .totalFileAllocatedSizeKey,
                    .fileAllocatedSizeKey,
                    .fileSizeKey,
                    .contentModificationDateKey
                ],
                options: [.skipsSubdirectoryDescendants]
            )
        } catch let error as NSError {
            let denied = error.domain == NSCocoaErrorDomain &&
                (error.code == NSFileReadNoPermissionError || error.code == NSFileNoSuchFileError)
                || (error.domain == NSPOSIXErrorDomain && error.code == Int(EPERM))
            return CleanupCategoryResult(kind: kind, items: [], accessDenied: denied)
        }

        var items: [CleanupItem] = []

        for entry in entries {
            let name = entry.lastPathComponent
            if name == ".DS_Store" || name == ".localized" {
                continue
            }
            if kind == .userCaches && Self.protectedCacheNames.contains(name) {
                continue
            }

            let values = try? entry.resourceValues(forKeys: [
                .isSymbolicLinkKey,
                .contentModificationDateKey
            ])
            if values?.isSymbolicLink == true {
                continue
            }

            let size = Self.calculateSize(of: entry, fileManager: fm)
            guard size > 0 else { continue }

            items.append(
                CleanupItem(
                    name: name,
                    url: entry,
                    sizeBytes: size,
                    category: kind,
                    modifiedDate: values?.contentModificationDate
                )
            )
        }

        items.sort { $0.sizeBytes > $1.sizeBytes }
        return CleanupCategoryResult(kind: kind, items: items, accessDenied: false)
    }

    nonisolated static func calculateSize(of url: URL, fileManager: FileManager = .default) -> Int64 {
        let keys: Set<URLResourceKey> = [
            .isRegularFileKey,
            .isSymbolicLinkKey,
            .isDirectoryKey,
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .fileSizeKey
        ]

        guard let values = try? url.resourceValues(forKeys: keys) else {
            return 0
        }
        if values.isSymbolicLink == true {
            return 0
        }
        if values.isRegularFile == true {
            return Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? values.fileSize ?? 0)
        }
        guard values.isDirectory == true else {
            return 0
        }

        var total: Int64 = 0
        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: Array(keys),
            options: [],
            errorHandler: { _, _ in true }
        ) else {
            return 0
        }

        for case let fileURL as URL in enumerator {
            guard let itemValues = try? fileURL.resourceValues(forKeys: keys) else {
                continue
            }
            if itemValues.isSymbolicLink == true {
                enumerator.skipDescendants()
                continue
            }
            if itemValues.isRegularFile == true {
                let bytes = itemValues.totalFileAllocatedSize
                    ?? itemValues.fileAllocatedSize
                    ?? itemValues.fileSize
                    ?? 0
                total += Int64(bytes)
            }
        }
        return total
    }
}
