import CryptoKit
import Foundation

actor DuplicateFinderService {
    /// 3-stage exact duplicate finder:
    /// 1. Group by exact byte size
    /// 2. Compute fast partial SHA-256 (first 4 KB + last 4 KB)
    /// 3. Verify full streaming SHA-256 hash so matches are 100% exact
    func findDuplicates(
        in roots: [URL],
        minimumSizeBytes: Int64 = 1_000_000
    ) async -> [DuplicateGroup] {
        // Stage 1: Group by exact byte size (synchronous helper for Swift 6 enumerator safety)
        let bySize = Self.groupFilesBySize(in: roots, minimumSizeBytes: minimumSizeBytes)
        if Task.isCancelled { return [] }

        // Stage 2: Fast partial hash for size collisions
        var byPartialHash: [String: (size: Int64, files: [(url: URL, modified: Date?)])] = [:]
        for (size, candidates) in bySize where candidates.count > 1 {
            if Task.isCancelled { return [] }
            for item in candidates {
                guard let partial = Self.partialHash(url: item.url, size: size) else { continue }
                let key = "\(size)-\(partial)"
                var existing = byPartialHash[key] ?? (size: size, files: [])
                existing.files.append(item)
                byPartialHash[key] = existing
            }
        }

        // Stage 3: Full streaming SHA-256 verification
        var byFullHash: [String: (size: Int64, files: [(url: URL, modified: Date?)])] = [:]
        for (_, group) in byPartialHash where group.files.count > 1 {
            if Task.isCancelled { return [] }
            for item in group.files {
                guard let fullHash = Self.fullSHA256(url: item.url) else { continue }
                var existing = byFullHash[fullHash] ?? (size: group.size, files: [])
                existing.files.append(item)
                byFullHash[fullHash] = existing
            }
        }

        var groups: [DuplicateGroup] = []
        for (hash, group) in byFullHash where group.files.count > 1 {
            // Sort oldest first so we keep the original unselected and mark newer copies by default
            let sorted = group.files.sorted {
                ($0.modified ?? .distantPast) < ($1.modified ?? .distantPast)
            }
            let entries = sorted.enumerated().map { index, item in
                DuplicateFileEntry(
                    url: item.url,
                    name: item.url.lastPathComponent,
                    modifiedDate: item.modified,
                    isSelectedForRemoval: index > 0
                )
            }
            groups.append(
                DuplicateGroup(
                    sha256: hash,
                    fileSizeBytes: group.size,
                    files: entries
                )
            )
        }

        groups.sort { $0.reclaimableBytes > $1.reclaimableBytes }
        return groups
    }

    private static func groupFilesBySize(
        in roots: [URL],
        minimumSizeBytes: Int64
    ) -> [Int64: [(url: URL, modified: Date?)]] {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [
            .isRegularFileKey,
            .isSymbolicLinkKey,
            .fileSizeKey,
            .contentModificationDateKey
        ]

        var bySize: [Int64: [(url: URL, modified: Date?)]] = [:]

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

            while let fileURL = enumerator.nextObject() as? URL {
                guard let values = try? fileURL.resourceValues(forKeys: Set(keys)) else { continue }
                if values.isSymbolicLink == true {
                    enumerator.skipDescendants()
                    continue
                }
                guard values.isRegularFile == true else { continue }

                let size = Int64(values.fileSize ?? 0)
                guard size >= minimumSizeBytes else { continue }

                bySize[size, default: []].append((fileURL, values.contentModificationDate))
            }
        }
        return bySize
    }

    private static func partialHash(url: URL, size: Int64) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }

        let chunkSize = 4096
        var hasher = SHA256()

        if let head = try? handle.read(upToCount: chunkSize) {
            hasher.update(data: head)
        }
        if size > Int64(chunkSize * 2) {
            let tailOffset = UInt64(size - Int64(chunkSize))
            try? handle.seek(toOffset: tailOffset)
            if let tail = try? handle.read(upToCount: chunkSize) {
                hasher.update(data: tail)
            }
        }

        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func fullSHA256(url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }

        var hasher = SHA256()
        let bufferSize = 262_144 // 256 KB chunks

        while true {
            guard let chunk = try? handle.read(upToCount: bufferSize), !chunk.isEmpty else {
                break
            }
            hasher.update(data: chunk)
        }

        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
