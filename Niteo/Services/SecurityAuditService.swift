import Foundation

actor SecurityAuditService {
    func runFullAudit() async -> SecurityAuditSnapshot {
        let checks = [
            checkFileVault(),
            checkGatekeeper(),
            checkSIP(),
            checkFirewall(),
            checkAutoUpdates()
        ]
        let launchItems = scanLaunchItems()
        return SecurityAuditSnapshot(
            timestamp: Date(),
            checks: checks,
            launchItems: launchItems
        )
    }

    func scanAppSignatures(in applicationsDir: URL = URL(fileURLWithPath: "/Applications")) async -> [AppSignatureResult] {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: applicationsDir,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var results: [AppSignatureResult] = []
        for entry in entries where entry.pathExtension.lowercased() == "app" {
            if Task.isCancelled { break }
            let name = entry.deletingPathExtension().lastPathComponent
            let (trust, authority) = inspectSignature(at: entry.path)
            results.append(
                AppSignatureResult(appName: name, appURL: entry, trust: trust, authority: authority)
            )
        }

        results.sort { lhs, rhs in
            if lhs.trust == rhs.trust {
                return lhs.appName.localizedCaseInsensitiveCompare(rhs.appName) == .orderedAscending
            }
            return signatureRank(lhs.trust) < signatureRank(rhs.trust)
        }
        return results
    }

    func removeUserLaunchAgent(_ item: LaunchItemInfo) -> Result<Void, Error> {
        guard item.scope == .userAgent else {
            return .failure(SafeCleanerError.protectedPath(item.plistURL.path))
        }
        let userAgentsDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
            .resolvingSymlinksInPath()
            .standardizedFileURL
        let target = item.plistURL.resolvingSymlinksInPath().standardizedFileURL
        guard target.path.hasPrefix(userAgentsDir.path + "/") else {
            return .failure(SafeCleanerError.protectedPath(target.path))
        }

        // Best-effort unload before trashing
        let uid = getuid()
        _ = CommandRunner.run("/bin/launchctl", arguments: ["bootout", "gui/\(uid)", target.path])

        do {
            try FileManager.default.trashItem(at: target, resultingItemURL: nil)
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    // MARK: - Individual Posture Checks

    private func checkFileVault() -> SecurityCheckItem {
        let out = CommandRunner.run("/usr/bin/fdesetup", arguments: ["status"])
        let lower = out.combined.lowercased()
        let enabled = lower.contains("filevault is on")
        return SecurityCheckItem(
            id: "filevault",
            title: "Cifrado de disco FileVault",
            status: enabled ? .secure : .warning,
            summary: enabled ? "Activado: tu disco está cifrado." : "Desactivado o no verificable (\(out.combined.isEmpty ? "sin estado" : out.combined)).",
            recommendation: enabled ? "Tu información está protegida en caso de robo o pérdida." : "Actívalo en Ajustes del Sistema > Privacidad y seguridad > FileVault.",
            systemImage: "lock.doc"
        )
    }

    private func checkGatekeeper() -> SecurityCheckItem {
        let out = CommandRunner.run("/usr/sbin/spctl", arguments: ["--status"])
        let lower = out.combined.lowercased()
        let enabled = lower.contains("assessments enabled")
        return SecurityCheckItem(
            id: "gatekeeper",
            title: "Gatekeeper de macOS",
            status: enabled ? .secure : .warning,
            summary: enabled ? "Activo: verifica firmas antes de abrir apps descargadas." : "Desactivado (\(out.combined)).",
            recommendation: enabled ? "Mantiene bloqueadas las aplicaciones no verificadas." : "Recomendable reactivar Gatekeeper para proteger la ejecución de apps.",
            systemImage: "checkmark.seal"
        )
    }

    private func checkSIP() -> SecurityCheckItem {
        let out = CommandRunner.run("/usr/bin/csrutil", arguments: ["status"])
        let lower = out.combined.lowercased()
        let enabled = lower.contains("enabled")
        return SecurityCheckItem(
            id: "sip",
            title: "System Integrity Protection (SIP)",
            status: enabled ? .secure : .warning,
            summary: enabled ? "Activo: los archivos del sistema están protegidos." : "Desactivado o personalizado.",
            recommendation: enabled ? "Impide que software malicioso modifique rutas críticas de macOS." : "Solo desactiva SIP si desarrollas extensiones de kernel específicas.",
            systemImage: "shield.lefthalf.filled"
        )
    }

    private func checkFirewall() -> SecurityCheckItem {
        let out = CommandRunner.run("/usr/libexec/ApplicationFirewall/socketfilterfw", arguments: ["--getglobalstate"])
        let lower = out.combined.lowercased()
        let enabled = lower.contains("enabled") || lower.contains("state = 1") || lower.contains("state = 2")
        return SecurityCheckItem(
            id: "firewall",
            title: "Firewall de macOS",
            status: enabled ? .secure : .warning,
            summary: enabled ? "Activado: filtra conexiones entrantes." : "Desactivado actualmente.",
            recommendation: enabled ? "Protege tu Mac especialmente en redes Wi-Fi públicas." : "Actívalo en Ajustes del Sistema > Red > Firewall.",
            systemImage: "flame"
        )
    }

    private func checkAutoUpdates() -> SecurityCheckItem {
        let plistPath = "/Library/Preferences/com.apple.SoftwareUpdate.plist"
        let dict = NSDictionary(contentsOfFile: plistPath) as? [String: Any]
        let autoCheck = (dict?["AutomaticCheckEnabled"] as? Bool) ?? true
        let critical = (dict?["CriticalUpdateInstall"] as? Bool) ?? true
        let ok = autoCheck && critical
        return SecurityCheckItem(
            id: "updates",
            title: "Actualizaciones de seguridad",
            status: ok ? .secure : .info,
            summary: ok ? "Comprobación automática y parches críticos activos." : "Algunas actualizaciones automáticas están desactivadas.",
            recommendation: ok ? "Recibirás respuestas rápidas de seguridad de Apple." : "Revisa Ajustes del Sistema > General > Actualización de software.",
            systemImage: "arrow.triangle.2.circlepath.doc.on.clipboard"
        )
    }

    // MARK: - LaunchAgents & LaunchDaemons

    private func scanLaunchItems() -> [LaunchItemInfo] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let roots: [(LaunchItemScope, URL)] = [
            (.userAgent, home.appendingPathComponent("Library/LaunchAgents", isDirectory: true)),
            (.globalAgent, URL(fileURLWithPath: "/Library/LaunchAgents", isDirectory: true)),
            (.globalDaemon, URL(fileURLWithPath: "/Library/LaunchDaemons", isDirectory: true))
        ]

        let fm = FileManager.default
        var items: [LaunchItemInfo] = []

        for (scope, dir) in roots {
            guard fm.fileExists(atPath: dir.path),
                  let files = try? fm.contentsOfDirectory(
                      at: dir,
                      includingPropertiesForKeys: nil,
                      options: [.skipsHiddenFiles]
                  ) else {
                continue
            }

            for file in files where file.pathExtension.lowercased() == "plist" {
                guard let data = try? Data(contentsOf: file),
                      let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
                    continue
                }

                let label = (plist["Label"] as? String) ?? file.deletingPathExtension().lastPathComponent
                let programArgs = plist["ProgramArguments"] as? [String]
                let executable = (plist["Program"] as? String) ?? programArgs?.first
                let runAtLoad = (plist["RunAtLoad"] as? Bool) ?? false
                let keepAlive: Bool
                if let boolVal = plist["KeepAlive"] as? Bool {
                    keepAlive = boolVal
                } else {
                    keepAlive = plist["KeepAlive"] != nil
                }
                let isDisabled = (plist["Disabled"] as? Bool) ?? false

                let trust: CodeSignTrust
                if let executable, fm.fileExists(atPath: executable) {
                    trust = inspectSignature(at: executable).0
                } else {
                    trust = .unknown
                }

                items.append(
                    LaunchItemInfo(
                        label: label,
                        plistURL: file,
                        executablePath: executable,
                        scope: scope,
                        runAtLoad: runAtLoad,
                        keepAlive: keepAlive,
                        isDisabled: isDisabled,
                        signatureTrust: trust
                    )
                )
            }
        }

        items.sort { lhs, rhs in
            if lhs.scope == rhs.scope {
                return lhs.label.localizedCaseInsensitiveCompare(rhs.label) == .orderedAscending
            }
            return lhs.scope == .userAgent && rhs.scope != .userAgent
        }
        return items
    }

    private func inspectSignature(at path: String) -> (CodeSignTrust, String) {
        let out = CommandRunner.run("/usr/bin/codesign", arguments: ["-dv", "--verbose=2", path])
        let text = out.combined
        if out.exitCode != 0 || text.localizedCaseInsensitiveContains("code object is not signed") {
            return (.unsigned, "Sin firma digital")
        }

        let authorities = text
            .components(separatedBy: .newlines)
            .filter { $0.hasPrefix("Authority=") }
            .map { $0.replacingOccurrences(of: "Authority=", with: "") }

        if let first = authorities.first {
            if first.contains("Apple") && !first.contains("Developer ID") {
                return (.appleSigned, first)
            }
            return (.developerSigned, first)
        }

        if text.contains("Signature=adhoc") {
            return (.adHoc, "Firma local ad-hoc")
        }

        return (.unknown, "Firma no identificada")
    }

    private func signatureRank(_ trust: CodeSignTrust) -> Int {
        switch trust {
        case .unsigned: 0
        case .adHoc: 1
        case .unknown: 2
        case .developerSigned: 3
        case .appleSigned: 4
        }
    }
}
