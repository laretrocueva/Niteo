import SwiftUI

private enum SecurityDetailTab: String, CaseIterable, Identifiable {
    case launchItems = "Ítems de inicio (LaunchAgents)"
    case appSignatures = "Firmas de Apps (/Applications)"

    var id: String { rawValue }
}

struct SecurityAuditView: View {
    @Environment(AppState.self) private var appState
    @State private var activeTab: SecurityDetailTab = .launchItems
    @State private var agentToRemove: LaunchItemInfo?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                headerRow

                if let feedback = appState.securityFeedback {
                    HStack {
                        Image(systemName: "info.circle.fill")
                            .foregroundStyle(Color.accentColor)
                        Text(feedback)
                            .font(.subheadline)
                        Spacer()
                        Button("Cerrar") { appState.securityFeedback = nil }
                            .buttonStyle(.borderless)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.accentColor.opacity(0.10)))
                }

                if appState.isRunningSecurityAudit && appState.securityAudit == nil {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Comprobando FileVault, Gatekeeper, SIP, Firewall e ítems de inicio...")
                            .foregroundStyle(.secondary)
                    }
                    .padding(24)
                } else if let audit = appState.securityAudit {
                    postureChecksGrid(audit)

                    Divider()

                    HStack {
                        Picker("Inspección", selection: $activeTab) {
                            ForEach(SecurityDetailTab.allCases) { tab in
                                Text(tab.rawValue).tag(tab)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 460)

                        Spacer()

                        if activeTab == .appSignatures {
                            Button {
                                Task { await appState.scanAppSignatures() }
                            } label: {
                                Label(
                                    appState.isScanningSignatures ? "Verificando..." : "Verificar firmas",
                                    systemImage: "signature"
                                )
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(appState.isScanningSignatures)
                        }
                    }

                    if activeTab == .launchItems {
                        launchItemsSection(audit.launchItems)
                    } else {
                        appSignaturesSection
                    }
                }
            }
            .padding(24)
        }
        .task {
            if appState.securityAudit == nil && !appState.isRunningSecurityAudit {
                await appState.runSecurityAudit()
            }
        }
        .alert("Eliminar LaunchAgent de usuario", isPresented: Binding(
            get: { agentToRemove != nil },
            set: { if !$0 { agentToRemove = nil } }
        )) {
            Button("Cancelar", role: .cancel) { agentToRemove = nil }
            Button("Desactivar y mover a Papelera", role: .destructive) {
                if let item = agentToRemove {
                    Task { await appState.removeUserLaunchAgent(item) }
                }
                agentToRemove = nil
            }
        } message: {
            if let item = agentToRemove {
                Text("Se descargará el agente «\(item.label)» de launchd y su archivo .plist se moverá a la Papelera.")
            }
        }
    }

    private var headerRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Auditoría de Seguridad de macOS")
                    .font(.title2.bold())
                Text("Verificación real de defensas del sistema, agentes en segundo plano y firmas digitales")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()

            if let audit = appState.securityAudit {
                HStack(spacing: 6) {
                    Image(systemName: audit.scorePercent >= 80 ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                        .foregroundStyle(audit.scorePercent >= 80 ? .green : .orange)
                    Text("\(audit.scorePercent)% protegido")
                        .font(.headline.monospacedDigit())
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill((audit.scorePercent >= 80 ? Color.green : Color.orange).opacity(0.14)))
            }

            Button("Ajustes de Seguridad") {
                appState.openSecuritySettings()
            }
            .buttonStyle(.bordered)

            Button {
                Task { await appState.runSecurityAudit() }
            } label: {
                Label("Re-auditar", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.borderedProminent)
            .disabled(appState.isRunningSecurityAudit)
        }
    }

    private func postureChecksGrid(_ audit: SecurityAuditSnapshot) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 270), spacing: 14)], spacing: 14) {
            ForEach(audit.checks) { check in
                let color: Color = switch check.status {
                case .secure: .green
                case .warning: .orange
                case .info: .blue
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: check.systemImage)
                            .font(.title3)
                            .foregroundStyle(color)
                        Text(check.title)
                            .font(.headline)
                        Spacer()
                        Text(check.status.label)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(color.opacity(0.15)))
                            .foregroundStyle(color)
                    }
                    Text(check.summary)
                        .font(.subheadline)
                    Text(check.recommendation)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(color.opacity(0.22), lineWidth: 1))
                )
            }
        }
    }

    private func launchItemsSection(_ items: [LaunchItemInfo]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if items.isEmpty {
                Text("No se han detectado LaunchAgents ni LaunchDaemons de terceros.")
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 12)
            } else {
                ForEach(items) { item in
                    HStack(spacing: 12) {
                        Image(systemName: item.scope.canUserRemove ? "person.crop.circle" : "gearshape.2")
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 22)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(item.label)
                                    .font(.subheadline.weight(.semibold))
                                Text(item.scope.rawValue)
                                    .font(.caption2)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(Color.secondary.opacity(0.14)))
                                    .foregroundStyle(.secondary)
                                if item.runAtLoad {
                                    Text("Al iniciar")
                                        .font(.caption2)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1)
                                        .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                            Text(item.executablePath ?? item.plistURL.path)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        Spacer()

                        signatureBadge(item.signatureTrust)

                        Button {
                            appState.revealInFinder(item.plistURL)
                        } label: {
                            Image(systemName: "magnifyingglass.circle")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Mostrar .plist en Finder")

                        if item.scope.canUserRemove {
                            Button {
                                agentToRemove = item
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(.red)
                            }
                            .buttonStyle(.plain)
                            .help("Desactivar y mover a la Papelera")
                        }
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor))
                    )
                }
            }
        }
    }

    private var appSignaturesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            if appState.isScanningSignatures {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Ejecutando codesign en /Applications...")
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 16)
            } else if appState.appSignatures.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Pulsa «Verificar firmas» para inspeccionar con codesign todas las aplicaciones instaladas en /Applications.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 12)
            } else {
                ForEach(appState.appSignatures) { item in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.appName)
                                .font(.subheadline.weight(.semibold))
                            Text(item.authority)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        signatureBadge(item.trust)
                        Button {
                            appState.revealInFinder(item.appURL)
                        } label: {
                            Image(systemName: "magnifyingglass.circle")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor))
                    )
                }
            }
        }
    }

    private func signatureBadge(_ trust: CodeSignTrust) -> some View {
        let color: Color = switch trust {
        case .appleSigned, .developerSigned: .green
        case .adHoc: .blue
        case .unsigned: .orange
        case .unknown: .secondary
        }
        return Text(trust.rawValue)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.14)))
            .foregroundStyle(color)
    }
}
