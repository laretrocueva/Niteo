import Foundation

actor MaintenanceService {
    func runTask(_ kind: MaintenanceTaskKind) async -> MaintenanceTaskResult {
        switch kind {
        case .flushQuickLook:
            let reset = CommandRunner.run("/usr/bin/qlmanage", arguments: ["-r"])
            let cache = CommandRunner.run("/usr/bin/qlmanage", arguments: ["-r", "cache"])
            let ok = reset.exitCode == 0 && cache.exitCode == 0
            return MaintenanceTaskResult(
                kind: kind,
                succeeded: ok,
                message: ok
                    ? "Caché de miniaturas y vistas previas de Quick Look reiniciada."
                    : "No se pudo reiniciar Quick Look: \(cache.combined)"
            )

        case .rebuildLaunchServices:
            let lsregister = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
            let out = CommandRunner.run(lsregister, arguments: ["-r", "-domain", "local", "-domain", "user"])
            let ok = out.exitCode == 0
            return MaintenanceTaskResult(
                kind: kind,
                succeeded: ok,
                message: ok
                    ? "Base de datos de LaunchServices reconstruida. Las entradas duplicadas en «Abrir con…» desaparecerán."
                    : "Error al ejecutar lsregister: \(out.combined)"
            )

        case .flushDNSCache:
            let out = CommandRunner.run("/usr/bin/dscacheutil", arguments: ["-flushcache"])
            let ok = out.exitCode == 0
            return MaintenanceTaskResult(
                kind: kind,
                succeeded: ok,
                message: ok
                    ? "Caché local de dscacheutil vaciada correctamente."
                    : "No se pudo vaciar la caché DNS: \(out.combined)"
            )

        case .cleanOldDownloads:
            return archiveOldDownloads(olderThanDays: 60)
        }
    }

    func archiveOldDownloads(
        in downloadsURL: URL? = nil,
        olderThanDays days: Int = 60
    ) -> MaintenanceTaskResult {
        let fm = FileManager.default
        let targetDir = downloadsURL ?? fm.homeDirectoryForCurrentUser.appendingPathComponent("Downloads", isDirectory: true)
        guard fm.fileExists(atPath: targetDir.path),
              let entries = try? fm.contentsOfDirectory(
                  at: targetDir,
                  includingPropertiesForKeys: [.contentModificationDateKey, .isSymbolicLinkKey],
                  options: [.skipsHiddenFiles]
              ) else {
            return MaintenanceTaskResult(
                kind: .cleanOldDownloads,
                succeeded: false,
                message: "No se pudo acceder a la carpeta de Descargas."
            )
        }

        let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date()
        var moved = 0
        var freedBytes: Int64 = 0

        for entry in entries {
            let values = try? entry.resourceValues(forKeys: [.contentModificationDateKey, .isSymbolicLinkKey])
            if values?.isSymbolicLink == true { continue }
            guard let modified = values?.contentModificationDate, modified < cutoff else { continue }
            let size = JunkScannerService.calculateSize(of: entry, fileManager: fm)
            if (try? fm.trashItem(at: entry, resultingItemURL: nil)) != nil {
                moved += 1
                freedBytes += size
            }
        }

        let msg = moved == 0
            ? "No se encontraron descargas con más de \(days) días de antigüedad."
            : "Se movieron \(moved) elementos antiguos a la Papelera (\(ByteFormatting.format(freedBytes)))."
        return MaintenanceTaskResult(kind: .cleanOldDownloads, succeeded: true, message: msg)
    }

    nonisolated static func generateHealthReportMarkdown(
        snapshot: SystemSnapshot,
        security: SecurityAuditSnapshot?,
        totalReclaimableBytes: Int64
    ) -> String {
        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .medium
        dateFormatter.timeStyle = .short

        var lines: [String] = [
            "# Informe de Salud de macOS — Niteo v1.0.0",
            "",
            "- **Fecha:** \(dateFormatter.string(from: Date()))",
            "- **Sistema:** \(snapshot.macOSVersion)",
            "- **Arquitectura:** \(snapshot.architecture)",
            "- **Tiempo encendido:** \(snapshot.formattedUptime)",
            "",
            "## Recursos del Sistema",
            "- **CPU:** \(Int(snapshot.cpu.usagePercent.rounded()))% (\(snapshot.cpu.coreCount) núcleos)",
            "- **Memoria RAM:** \(ByteFormatting.format(snapshot.memory.usedBytes)) / \(ByteFormatting.format(snapshot.memory.totalBytes)) (\(Int(snapshot.memory.usagePercent.rounded()))%)",
            "- **Almacenamiento (\(snapshot.disk.volumeName)):** \(ByteFormatting.format(snapshot.disk.availableBytes)) libres de \(ByteFormatting.format(snapshot.disk.totalBytes))",
            "- **Espacio recuperable detectado:** \(ByteFormatting.format(totalReclaimableBytes))"
        ]

        if snapshot.battery.hasBattery {
            let realHealth = snapshot.battery.realHealthPercent.map { String(format: "%.1f%%", $0) } ?? "N/D"
            let macHealth = snapshot.battery.macOSHealthPercent.map { "\($0)%" } ?? "N/D"
            let capDetail: String
            if let raw = snapshot.battery.rawMaxCapacityMAh, let design = snapshot.battery.designCapacityMAh {
                capDetail = " (\(raw) / \(design) mAh)"
            } else {
                capDetail = ""
            }
            lines.append("- **Batería:** \(snapshot.battery.currentPercent)% · Salud real: \(realHealth)\(capDetail) · Salud macOS: \(macHealth) · Ciclos: \(snapshot.battery.cycleCount)/\(snapshot.battery.designCycleCount) · Estado: \(snapshot.battery.condition.rawValue)")
        } else {
            lines.append("- **Batería:** Mac de escritorio (sin batería interna)")
        }

        if let security {
            lines.append("")
            lines.append("## Auditoría de Seguridad (Puntuación: \(security.scorePercent)%)")
            for check in security.checks {
                lines.append("- **\(check.title):** \(check.status.label) — \(check.summary)")
            }
            lines.append("- **Ítems de inicio (LaunchAgents / Daemons):** \(security.launchItems.count) detectados")
        }

        lines.append("")
        lines.append("_Generado localmente con Niteo (https://github.com/laretrocueva/Niteo)_")
        return lines.joined(separator: "\n")
    }
}
