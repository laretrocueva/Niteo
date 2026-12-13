import AppKit
import SwiftUI

struct UninstallerView: View {
    @Environment(AppState.self) private var appState
    @State private var searchText = ""
    @State private var includeAppBundle = true
    @State private var confirmUninstall = false

    private var filteredApps: [InstalledAppInfo] {
        if searchText.isEmpty { return appState.installedApps }
        return appState.installedApps.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
                || ($0.bundleIdentifier?.localizedCaseInsensitiveContains(searchText) ?? false)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if let report = appState.lastUninstallReport {
                HStack(spacing: 10) {
                    Image(systemName: report.failures.isEmpty ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(report.failures.isEmpty ? .green : .orange)
                    Text("«\(report.appName)»: \(report.trashedCount) elementos movidos a la Papelera (\(ByteFormatting.format(report.freedBytes))).")
                        .font(.subheadline)
                    Spacer()
                    Button("Cerrar") { appState.lastUninstallReport = nil }
                        .buttonStyle(.borderless)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color.green.opacity(0.10))
                Divider()
            }

            HSplitView {
                appsListPane
                    .frame(minWidth: 260, idealWidth: 290, maxWidth: 340)
                selectedAppDetailPane
                    .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task {
            if appState.installedApps.isEmpty && !appState.isScanningApps {
                await appState.scanInstalledApps()
            }
        }
        .alert("Desinstalar aplicación", isPresented: $confirmUninstall) {
            Button("Cancelar", role: .cancel) {}
            Button("Mover a la Papelera", role: .destructive) {
                Task { await appState.uninstallSelectedApp(includeAppBundle: includeAppBundle) }
            }
        } message: {
            if let app = appState.selectedApp {
                let bytes = includeAppBundle ? app.totalSelectedBytes : app.selectedResidualBytes
                Text("Se moverán a la Papelera «\(app.name)» y los restos seleccionados (\(ByteFormatting.format(bytes))). Podrás restaurarlos desde la Papelera si cambias de opinión.")
            }
        }
    }

    private var appsListPane: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                TextField("Buscar aplicación...", text: $searchText)
                    .textFieldStyle(.roundedBorder)
                Button {
                    Task { await appState.scanInstalledApps() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .help("Volver a escanear aplicaciones")
                .disabled(appState.isScanningApps)
            }
            .padding(12)

            Divider()

            if appState.isScanningApps {
                VStack(spacing: 10) {
                    ProgressView()
                    Text("Analizando /Applications y restos...")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filteredApps.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "app.dashed")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("Sin aplicaciones encontradas")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(filteredApps) { app in
                    let isSelected = appState.selectedApp?.id == app.id
                    HStack(spacing: 10) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: app.appURL.path))
                            .resizable()
                            .frame(width: 30, height: 30)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text(app.name)
                                    .font(.subheadline.weight(.medium))
                                    .lineLimit(1)
                                if app.isRunning {
                                    Circle()
                                        .fill(.green)
                                        .frame(width: 6, height: 6)
                                        .help("En ejecución")
                                }
                            }
                            Text("v\(app.version) · \(app.residuals.count) restos")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Text(ByteFormatting.format(app.totalBytes))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 5)
                    .padding(.horizontal, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.clear)
                    )
                    .contentShape(Rectangle())
                    .onTapGesture {
                        appState.selectedAppID = app.id
                        includeAppBundle = true
                    }
                    .listRowSeparator(.hidden)
                }
                .listStyle(.inset)
            }
        }
    }

    @ViewBuilder
    private var selectedAppDetailPane: some View {
        if let app = appState.selectedApp {
            VStack(spacing: 0) {
                HStack(spacing: 14) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: app.appURL.path))
                        .resizable()
                        .frame(width: 52, height: 52)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(app.name)
                                .font(.title2.bold())
                            if app.isRunning {
                                Text("En ejecución")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.green.opacity(0.16)))
                                    .foregroundStyle(.green)
                            }
                        }
                        Text(app.bundleIdentifier ?? app.appURL.path)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                        Text("Versión \(app.version) · Total con restos: \(ByteFormatting.format(app.totalBytes))")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }

                    Spacer()

                    if app.isRunning, let bundleID = app.bundleIdentifier {
                        Button("Cerrar app") {
                            appState.quitRunningApp(bundleIdentifier: bundleID)
                        }
                        .buttonStyle(.bordered)
                    }

                    Button {
                        appState.revealInFinder(app.appURL)
                    } label: {
                        Image(systemName: "folder")
                    }
                    .buttonStyle(.bordered)
                    .help("Mostrar app en Finder")
                }
                .padding(18)

                Divider()

                List {
                    Section("Paquete principal") {
                        HStack(spacing: 10) {
                            Toggle("", isOn: $includeAppBundle)
                                .labelsHidden()
                                .toggleStyle(.checkbox)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(app.appURL.lastPathComponent)
                                    .font(.body.weight(.medium))
                                Text(app.appURL.path)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.tertiary)
                            }
                            Spacer()
                            Text(ByteFormatting.format(app.appSizeBytes))
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }

                    Section("Archivos residuales detectados (\(app.residuals.count))") {
                        if app.residuals.isEmpty {
                            Text("No se han encontrado restos asociados en ~/Library.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(app.residuals) { residual in
                                HStack(spacing: 10) {
                                    Button {
                                        appState.toggleResidual(residual.id, for: app.id)
                                    } label: {
                                        Image(systemName: residual.isSelected ? "checkmark.square.fill" : "square")
                                            .foregroundStyle(residual.isSelected ? Color.accentColor : Color.secondary)
                                    }
                                    .buttonStyle(.plain)

                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(residual.name)
                                                .lineLimit(1)
                                            Text(residual.kind.rawValue)
                                                .font(.caption2)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 1)
                                                .background(Capsule().fill(Color.secondary.opacity(0.14)))
                                                .foregroundStyle(.secondary)
                                        }
                                        Text(residual.url.path)
                                            .font(.caption2.monospaced())
                                            .foregroundStyle(.tertiary)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }

                                    Spacer()

                                    Text(ByteFormatting.format(residual.sizeBytes))
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)

                                    Button {
                                        appState.revealInFinder(residual.url)
                                    } label: {
                                        Image(systemName: "magnifyingglass.circle")
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                    .help("Mostrar en Finder")
                                }
                            }
                        }
                    }
                }
                .listStyle(.inset)

                Divider()

                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Espacio a recuperar")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(ByteFormatting.format(includeAppBundle ? app.totalSelectedBytes : app.selectedResidualBytes))
                            .font(.headline.monospacedDigit())
                    }
                    Spacer()
                    Button {
                        confirmUninstall = true
                    } label: {
                        Label(
                            includeAppBundle ? "Desinstalar app y restos" : "Limpiar solo restos",
                            systemImage: "trash"
                        )
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .disabled(
                        appState.isUninstallingApp
                            || (!includeAppBundle && app.residuals.filter(\.isSelected).isEmpty)
                    )
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(.bar)
            }
        } else {
            VStack(spacing: 12) {
                Image(systemName: "xmark.app")
                    .font(.system(size: 40))
                    .foregroundStyle(.secondary)
                Text("Selecciona una aplicación para inspeccionar sus restos")
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
