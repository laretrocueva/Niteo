import Foundation

actor SpaceLensService {
    static var defaultUserFolders: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let candidates = ["Desktop", "Documents", "Downloads", "Movies", "Music", "Pictures"]
        return candidates
            .map { home.appendingPathComponent($0, isDirectory: true) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    func scanDirectoryBreakdown(at rootURL: URL) async -> [SpaceLensEntry] {
        let fm = FileManager.default
        guard let children = try? fm.contentsOfDirectory(
            at: rootURL,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var entries: [SpaceLensEntry] = []

        for child in children {
            if Task.isCancelled { break }
            let values = try? child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            if values?.isSymbolicLink == true { continue }

            let isDir = values?.isDirectory == true
            let size = JunkScannerService.calculateSize(of: child, fileManager: fm)
            guard size > 0 else { continue }

            entries.append(
                SpaceLensEntry(
                    name: child.lastPathComponent,
                    url: child,
                    sizeBytes: size,
                    isDirectory: isDir
                )
            )
        }

        entries.sort { $0.sizeBytes > $1.sizeBytes }
        return entries
    }

    func scanLargeFiles(
        in roots: [URL],
        minimumSizeBytes: Int64
    ) async -> [LargeFileItem] {
        Self.collectLargeFiles(in: roots, minimumSizeBytes: minimumSizeBytes)
    }

    private static func collectLargeFiles(
        in roots: [URL],
        minimumSizeBytes: Int64
    ) -> [LargeFileItem] {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [
            .isRegularFileKey,
            .isSymbolicLinkKey,
            .isPackageKey,
            .fileSizeKey,
            .totalFileAllocatedSizeKey,
            .contentModificationDateKey
        ]

        var results: [LargeFileItem] = []

        for root in roots {
            guard fm.fileExists(atPath: root.path),
                  let enumerator = fm.enumerator(
                      at: root,
                      includingPropertiesForKeys: keys,
                      options: [.skipsHiddenFiles, .skipsPackageDescendants],
                      errorHandler: { _, _ in true }
                  ) else {
                continue
            }

            while let next = enumerator.nextObject() as? URL {
                guard let values = try? next.resourceValues(forKeys: Set(keys)) else { continue }
                if values.isSymbolicLink == true {
                    enumerator.skipDescendants()
                    continue
                }
                guard values.isRegularFile == true else { continue }

                let size = Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
                guard size >= minimumSizeBytes else { continue }

                let typeCategory = LargeFileTypeFilter.classify(fileExtension: next.pathExtension)
                results.append(
                    LargeFileItem(
                        name: next.lastPathComponent,
                        url: next,
                        sizeBytes: size,
                        modifiedDate: values.contentModificationDate,
                        typeCategory: typeCategory
                    )
                )
            }
        }

        results.sort { $0.sizeBytes > $1.sizeBytes }
        return results
    }

    func moveFilesToTrash(_ urls: [URL]) async -> CleanReport {
        let fm = FileManager.default
        var count = 0
        var freed: Int64 = 0
        var failures: [CleanFailure] = []

        for url in urls {
            guard fm.fileExists(atPath: url.path) else { continue }
            let size = JunkScannerService.calculateSize(of: url, fileManager: fm)
            do {
                try fm.trashItem(at: url, resultingItemURL: nil)
                count += 1
                freed += size
            } catch {
                failures.append(CleanFailure(itemName: url.lastPathComponent, reason: error.localizedDescription))
            }
        }

        return CleanReport(
            cleanedCount: count,
            freedBytes: freed,
            movedToTrashCount: count,
            permanentlyRemovedCount: 0,
            failures: failures
        )
    }
}
