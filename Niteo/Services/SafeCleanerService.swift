import Foundation

enum SafeCleanerError: LocalizedError {
    case protectedPath(String)

    var errorDescription: String? {
        switch self {
        case .protectedPath(let path):
            "Ruta protegida fuera de las carpetas permitidas: \(path)"
        }
    }
}

actor SafeCleanerService {
    private let locations: ScanLocations

    init(locations: ScanLocations = .standard) {
        self.locations = locations
    }

    func clean(items: [CleanupItem], moveNonTrashItemsToTrash: Bool = true) async -> CleanReport {
        let fm = FileManager.default
        var cleanedCount = 0
        var freedBytes: Int64 = 0
        var movedToTrashCount = 0
        var permanentlyRemovedCount = 0
        var failures: [CleanFailure] = []

        for item in items {
            if Task.isCancelled { break }
            do {
                try validateSafePath(item.url, for: item.category)
                guard fm.fileExists(atPath: item.url.path) else {
                    continue
                }

                if item.category == .trash || !moveNonTrashItemsToTrash {
                    try fm.removeItem(at: item.url)
                    permanentlyRemovedCount += 1
                } else {
                    try fm.trashItem(at: item.url, resultingItemURL: nil)
                    movedToTrashCount += 1
                }

                cleanedCount += 1
                freedBytes += item.sizeBytes
            } catch {
                failures.append(
                    CleanFailure(itemName: item.name, reason: error.localizedDescription)
                )
            }
        }

        return CleanReport(
            cleanedCount: cleanedCount,
            freedBytes: freedBytes,
            movedToTrashCount: movedToTrashCount,
            permanentlyRemovedCount: permanentlyRemovedCount,
            failures: failures
        )
    }

    nonisolated func validateSafePath(_ targetURL: URL, for category: CleanupCategoryKind) throws {
        let target = targetURL.resolvingSymlinksInPath().standardizedFileURL
        let allowedRoots = locations.roots(for: category).map {
            $0.resolvingSymlinksInPath().standardizedFileURL
        }

        if category == .developerCaches {
            // Developer cache targets are the exact configured cache directories themselves or children inside them
            let isAllowed = allowedRoots.contains { root in
                let rootPath = root.path.hasSuffix("/") ? root.path : root.path + "/"
                return target.path == root.path || target.path.hasPrefix(rootPath)
            }
            guard isAllowed else {
                throw SafeCleanerError.protectedPath(target.path)
            }
            return
        }

        let isInsideAllowedRoot = allowedRoots.contains { root in
            let rootPath = root.path.hasSuffix("/") ? root.path : root.path + "/"
            return target.path != root.path && target.path.hasPrefix(rootPath)
        }
        guard isInsideAllowedRoot else {
            throw SafeCleanerError.protectedPath(target.path)
        }
    }
}
