import AppKit
import Foundation

actor AppUninstallerService {
    private let applicationDirectories: [URL]
    private let userLibraryURL: URL

    init(
        applicationDirectories: [URL]? = nil,
        userLibraryURL: URL? = nil
    ) {
        let home = FileManager.default.homeDirectoryForCurrentUser
        self.applicationDirectories = applicationDirectories ?? [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            home.appendingPathComponent("Applications", isDirectory: true)
        ]
        self.userLibraryURL = userLibraryURL ?? home.appendingPathComponent("Library", isDirectory: true)
    }

    func scanInstalledApps() async -> [InstalledAppInfo] {
        let fm = FileManager.default
        let ownBundleID = Bundle.main.bundleIdentifier ?? "io.github.laretrocueva.niteo"
        let runningBundleIDs: Set<String> = await MainActor.run {
            Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        }

        var apps: [InstalledAppInfo] = []

        for dir in applicationDirectories {
            guard fm.fileExists(atPath: dir.path),
                  let entries = try? fm.contentsOfDirectory(
                      at: dir,
                      includingPropertiesForKeys: [.isDirectoryKey],
                      options: [.skipsHiddenFiles]
                  ) else {
                continue
            }

            for entry in entries where entry.pathExtension.lowercased() == "app" {
                if Task.isCancelled { break }
                let infoPlistURL = entry.appendingPathComponent("Contents/Info.plist")
                let plist = (try? Data(contentsOf: infoPlistURL))
                    .flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) as? [String: Any] }

                let bundleID = plist?["CFBundleIdentifier"] as? String
                if bundleID == ownBundleID {
                    continue
                }

                let displayName = (plist?["CFBundleDisplayName"] as? String)
                    ?? (plist?["CFBundleName"] as? String)
                    ?? entry.deletingPathExtension().lastPathComponent
                let version = (plist?["CFBundleShortVersionString"] as? String)
                    ?? (plist?["CFBundleVersion"] as? String)
                    ?? "—"

                let appSize = JunkScannerService.calculateSize(of: entry, fileManager: fm)
                let residuals = findResiduals(appName: displayName, bundleIdentifier: bundleID)
                let isRunning = bundleID.map { runningBundleIDs.contains($0) } ?? false

                apps.append(
                    InstalledAppInfo(
                        name: displayName,
                        bundleIdentifier: bundleID,
                        version: version,
                        appURL: entry,
                        appSizeBytes: appSize,
                        isRunning: isRunning,
                        residuals: residuals
                    )
                )
            }
        }

        apps.sort { $0.totalBytes > $1.totalBytes }
        return apps
    }

    func findResiduals(appName: String, bundleIdentifier: String?) -> [AppResidualItem] {
        let fm = FileManager.default
        let cleanName = appName.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowerName = cleanName.lowercased()
        let lowerBundleID = bundleIdentifier?.lowercased()

        // Guard against tiny app names causing overly broad matches
        let allowNameMatch = lowerName.count >= 4

        let searchTargets: [(ResidualKind, URL)] = [
            (.appSupport, userLibraryURL.appendingPathComponent("Application Support", isDirectory: true)),
            (.caches, userLibraryURL.appendingPathComponent("Caches", isDirectory: true)),
            (.preferences, userLibraryURL.appendingPathComponent("Preferences", isDirectory: true)),
            (.savedState, userLibraryURL.appendingPathComponent("Saved Application State", isDirectory: true)),
            (.logs, userLibraryURL.appendingPathComponent("Logs", isDirectory: true)),
            (.containers, userLibraryURL.appendingPathComponent("Containers", isDirectory: true)),
            (.httpStorage, userLibraryURL.appendingPathComponent("HTTPStorages", isDirectory: true)),
            (.webKit, userLibraryURL.appendingPathComponent("WebKit", isDirectory: true))
        ]

        var found: [AppResidualItem] = []

        for (kind, folder) in searchTargets {
            guard fm.fileExists(atPath: folder.path),
                  let entries = try? fm.contentsOfDirectory(
                      at: folder,
                      includingPropertiesForKeys: [.isSymbolicLinkKey],
                      options: [.skipsSubdirectoryDescendants]
                  ) else {
                continue
            }

            for entry in entries {
                let entryName = entry.lastPathComponent
                if entryName == ".DS_Store" { continue }
                let lowerEntry = entryName.lowercased()
                let entryStem = entry.deletingPathExtension().lastPathComponent.lowercased()

                let matchesBundleID: Bool
                if let lowerBundleID, !lowerBundleID.isEmpty {
                    matchesBundleID = lowerEntry == lowerBundleID
                        || lowerEntry.hasPrefix(lowerBundleID + ".")
                        || entryStem == lowerBundleID
                } else {
                    matchesBundleID = false
                }

                let matchesAppName: Bool
                if allowNameMatch {
                    matchesAppName = lowerEntry == lowerName || entryStem == lowerName
                } else {
                    matchesAppName = false
                }

                guard matchesBundleID || matchesAppName else { continue }

                let size = JunkScannerService.calculateSize(of: entry, fileManager: fm)
                found.append(
                    AppResidualItem(
                        url: entry,
                        name: entryName,
                        kind: kind,
                        sizeBytes: size
                    )
                )
            }
        }

        found.sort { $0.sizeBytes > $1.sizeBytes }
        return found
    }

    func uninstall(app: InstalledAppInfo, includeAppBundle: Bool = true) async -> UninstallReport {
        let fm = FileManager.default
        var trashedCount = 0
        var freedBytes: Int64 = 0
        var failures: [CleanFailure] = []

        if includeAppBundle && fm.fileExists(atPath: app.appURL.path) {
            do {
                try fm.trashItem(at: app.appURL, resultingItemURL: nil)
                trashedCount += 1
                freedBytes += app.appSizeBytes
            } catch {
                failures.append(CleanFailure(itemName: app.name, reason: error.localizedDescription))
            }
        }

        for residual in app.residuals where residual.isSelected {
            guard fm.fileExists(atPath: residual.url.path) else { continue }
            do {
                try fm.trashItem(at: residual.url, resultingItemURL: nil)
                trashedCount += 1
                freedBytes += residual.sizeBytes
            } catch {
                failures.append(CleanFailure(itemName: residual.name, reason: error.localizedDescription))
            }
        }

        return UninstallReport(
            appName: app.name,
            trashedCount: trashedCount,
            freedBytes: freedBytes,
            failures: failures
        )
    }
}
