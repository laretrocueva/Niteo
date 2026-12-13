import SwiftUI

struct ContentView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var state = appState

        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 230, ideal: 250, max: 285)
        } detail: {
            detailView
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .windowBackgroundColor))
        }
        .navigationTitle(appState.selectedSection.title)
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button {
                    appState.exportHealthReport()
                } label: {
                    Label("Exportar informe", systemImage: "square.and.arrow.up")
                }
                .help("Exportar informe de salud del Mac en Markdown")
            }
        }
        .alert("Confirmar limpieza segura", isPresented: $state.showCleanConfirmation) {
            Button("Cancelar", role: .cancel) {}
            Button("Limpiar ahora", role: .destructive) {
                Task { await appState.cleanSelected() }
            }
        } message: {
            let count = appState.totalSelectedCount
            let size = ByteFormatting.format(appState.totalSelectedBytes)
            let mode = appState.moveNonTrashToTrash
                ? "Los archivos de caché y registros se moverán a la Papelera (los de la Papelera se eliminarán definitivamente)."
                : "Los archivos seleccionados se eliminarán de forma permanente."
            Text("Se limpiarán \(count) elementos (\(size)).\n\n\(mode)")
        }
    }

    private var sidebar: some View {
        @Bindable var state = appState

        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 0.04, green: 0.78, blue: 0.86), Color(red: 0.16, green: 0.34, blue: 0.88)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 34, height: 34)
                    Image(systemName: "sparkles")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text("Niteo")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                    Text("v1.0.0 · Suite macOS")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)

            List(selection: $state.selectedSection) {
                ForEach(NavigationSection.Group.allCases, id: \.self) { group in
                    Section(group.rawValue) {
                        ForEach(NavigationSection.allCases.filter { $0.group == group }) { section in
                            SidebarRow(section: section, badgeText: badge(for: section))
                                .tag(section)
                        }
                    }
                }
            }
            .listStyle(.sidebar)

            Divider()

            diskMiniFooter
        }
    }

    private var diskMiniFooter: some View {
        let disk = appState.systemSnapshot.disk
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(disk.volumeName, systemImage: "internaldrive")
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                Spacer()
                Text("\(ByteFormatting.format(disk.availableBytes)) libres")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: disk.usagePercent, total: 100)
                .tint(disk.usagePercent > 85 ? .orange : .accentColor)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func badge(for section: NavigationSection) -> String? {
        switch section {
        case .cleanup:
            guard appState.hasCompletedScan, appState.totalScannedBytes > 0 else { return nil }
            return ByteFormatting.format(appState.totalScannedBytes)
        case .uninstaller:
            return appState.installedApps.isEmpty ? nil : "\(appState.installedApps.count)"
        case .security:
            guard let audit = appState.securityAudit else { return nil }
            return "\(audit.scorePercent)%"
        case .monitor:
            return "\(Int(appState.systemSnapshot.cpu.usagePercent.rounded()))%"
        default:
            return nil
        }
    }

    @ViewBuilder
    private var detailView: some View {
        switch appState.selectedSection {
        case .smartScan:
            SmartScanView()
        case .cleanup:
            JunkCleanupView()
        case .uninstaller:
            UninstallerView()
        case .spaceLens:
            SpaceLensView()
        case .security:
            SecurityAuditView()
        case .maintenance:
            MaintenanceView()
        case .monitor:
            SystemMonitorView()
        }
    }
}

private struct SidebarRow: View {
    let section: NavigationSection
    let badgeText: String?

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: section.systemImage)
                .frame(width: 18)
                .foregroundStyle(Color.accentColor)
            Text(section.title)
            Spacer()
            if let badgeText {
                Text(badgeText)
                    .font(.caption2.weight(.medium).monospacedDigit())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                    .foregroundStyle(Color.accentColor)
            }
        }
        .padding(.vertical, 2)
    }
}
