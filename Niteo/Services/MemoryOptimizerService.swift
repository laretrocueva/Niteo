import AppKit
import Foundation

actor MemoryOptimizerService {
    struct RawProcessMemory: Sendable {
        let pid: Int32
        let rssBytes: Int64
        let commandPath: String
    }

    /// Runs macOS's official `/usr/sbin/purge` using the native macOS admin authentication dialog,
    /// freeing inactive disk cache & purgeable memory and measuring the delta honestly.
    func purgeInactiveMemory(using monitor: SystemMonitorService) async -> MemoryPurgeResult {
        let before = await monitor.captureSnapshot(includeProcesses: false).memory

        let out = CommandRunner.run(
            "/usr/bin/osascript",
            arguments: [
                "-e",
                "do shell script \"/usr/sbin/purge\" with administrator privileges"
            ]
        )

        if out.exitCode != 0 {
            let combined = out.combined.lowercased()
            let cancelled = combined.contains("user canceled") || combined.contains("-128")
            return MemoryPurgeResult(
                succeeded: false,
                wasCancelled: cancelled,
                freedBytes: 0,
                beforeReclaimableBytes: before.reclaimableBytes,
                afterReclaimableBytes: before.reclaimableBytes,
                message: cancelled
                    ? "Operación cancelada por el usuario."
                    : "No se pudo ejecutar purge: \(out.combined)"
            )
        }

        // Let VM counters settle briefly after purge completes
        try? await Task.sleep(for: .milliseconds(450))
        let after = await monitor.captureSnapshot(includeProcesses: false).memory

        let reclaimableDelta: Int64 = before.reclaimableBytes > after.reclaimableBytes
            ? Int64(before.reclaimableBytes - after.reclaimableBytes)
            : 0
        let usedDelta: Int64 = before.usedBytes > after.usedBytes
            ? Int64(before.usedBytes - after.usedBytes)
            : 0
        let freed = max(reclaimableDelta, usedDelta)

        let msg: String
        if freed > 0 {
            msg = "Memoria inactiva purgada: \(ByteFormatting.format(freed)) liberados."
        } else {
            msg = "Caché de memoria purgada correctamente (tu RAM ya estaba optimizada)."
        }

        return MemoryPurgeResult(
            succeeded: true,
            freedBytes: freed,
            beforeReclaimableBytes: before.reclaimableBytes,
            afterReclaimableBytes: after.reclaimableBytes,
            message: msg
        )
    }

    /// Lists regular user GUI apps sorted by their true total RAM (including helper/renderer processes inside their `.app` bundle).
    func listRunningAppsByMemory() async -> [RunningUserApp] {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let guiApps: [(pid: Int32, name: String, bundleID: String?, bundleURL: URL?)] = await MainActor.run {
            NSWorkspace.shared.runningApplications.compactMap { app in
                guard app.activationPolicy == .regular,
                      app.processIdentifier != ownPID,
                      app.bundleIdentifier != "com.apple.finder" else {
                    return nil
                }
                let name = app.localizedName ?? app.bundleURL?.deletingPathExtension().lastPathComponent ?? "App"
                return (app.processIdentifier, name, app.bundleIdentifier, app.bundleURL)
            }
        }

        let psOut = CommandRunner.run("/bin/ps", arguments: ["-axo", "pid=,rss=,comm="])
        let processes = Self.parseProcessMemoryLines(psOut.stdout)

        return Self.aggregateAppMemory(guiApps: guiApps, processes: processes)
    }

    nonisolated static func parseProcessMemoryLines(_ output: String) -> [RawProcessMemory] {
        var result: [RawProcessMemory] = []
        for line in output.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            let parts = trimmed.split(maxSplits: 2, omittingEmptySubsequences: true, whereSeparator: \.isWhitespace)
            guard parts.count == 3,
                  let pid = Int32(parts[0]),
                  let rssKB = Int64(parts[1]) else {
                continue
            }
            result.append(
                RawProcessMemory(
                    pid: pid,
                    rssBytes: rssKB * 1024,
                    commandPath: String(parts[2])
                )
            )
        }
        return result
    }

    nonisolated static func aggregateAppMemory(
        guiApps: [(pid: Int32, name: String, bundleID: String?, bundleURL: URL?)],
        processes: [RawProcessMemory]
    ) -> [RunningUserApp] {
        var results: [RunningUserApp] = []

        for app in guiApps {
            var totalBytes: Int64 = 0
            let bundlePrefix = app.bundleURL.map { path in
                let p = path.path
                return p.hasSuffix("/") ? p : p + "/"
            }

            for proc in processes {
                if proc.pid == app.pid {
                    totalBytes += proc.rssBytes
                } else if let bundlePrefix, proc.commandPath.hasPrefix(bundlePrefix) {
                    totalBytes += proc.rssBytes
                }
            }

            guard totalBytes > 0 else { continue }
            results.append(
                RunningUserApp(
                    id: app.pid,
                    name: app.name,
                    bundleIdentifier: app.bundleID,
                    bundleURL: app.bundleURL,
                    memoryBytes: totalBytes
                )
            )
        }

        results.sort { $0.memoryBytes > $1.memoryBytes }
        return results
    }
}
