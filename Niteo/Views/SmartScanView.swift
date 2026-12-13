import SwiftUI

struct SmartScanView: View {
    @Environment(AppState.self) private var appState
    @State private var pulse = false

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                heroSection
                    .padding(.top, 24)

                if let report = appState.lastCleanReport {
                    cleanReportBanner(report)
                }

                if appState.hasCompletedScan {
                    unifiedPillarsRow
                    scanSummaryCards
                } else {
                    quickLaunchGrid
                }
            }
            .padding(.horizontal, 30)
            .padding(.bottom, 30)
        }
    }

    private var heroSection: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color.accentColor.opacity(appState.isScanning ? 0.30 : 0.16),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 20,
                            endRadius: 96
                        )
                    )
                    .frame(width: 188, height: 188)
                    .scaleEffect(appState.isScanning && pulse ? 1.08 : 0.96)
                    .animation(
                        appState.isScanning
                            ? .easeInOut(duration: 1.0).repeatForever(autoreverses: true)
                            : .default,
                        value: pulse
                    )

                Circle()
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color(red: 0.05, green: 0.78, blue: 0.88), Color(red: 0.24, green: 0.42, blue: 0.96)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 3.5
                    )
                    .frame(width: 130, height: 130)
                    .background(Circle().fill(.ultraThinMaterial))

                VStack(spacing: 4) {
                    if appState.isScanning || appState.isCleaning {
                        ProgressView()
                            .controlSize(.regular)
                    } else if appState.hasCompletedScan {
                        Text(ByteFormatting.format(appState.totalSelectedBytes))
                            .font(.system(size: 21, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text("recuperables")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Image(systemName: "sparkles")
                            .font(.system(size: 38, weight: .light))
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [Color(red: 0.05, green: 0.78, blue: 0.88), Color(red: 0.24, green: 0.42, blue: 0.96)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    }
                }
            }
            .onChange(of: appState.isScanning) { _, scanning in
                pulse = scanning
            }

            VStack(spacing: 6) {
                Text(heroTitle)
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                Text(heroSubtitle)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 540)
            }

            HStack(spacing: 12) {
                if appState.hasCompletedScan && appState.totalSelectedCount > 0 {
                    Button {
                        appState.showCleanConfirmation = true
                    } label: {
                        Label("Limpiar \(ByteFormatting.format(appState.totalSelectedBytes))", systemImage: "sparkles")
                            .font(.headline)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(appState.isScanning || appState.isCleaning)

                    Button {
                        appState.selectedSection = .cleanup
                    } label: {
                        Label("Ver archivos", systemImage: "list.bullet.rectangle")
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)

                    Button {
                        Task { await appState.runSmartScan() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .help("Volver a analizar")
                    .disabled(appState.isScanning || appState.isCleaning)
                } else {
                    Button {
                        Task { await appState.runSmartScan() }
                    } label: {
                        Label(
                            appState.isScanning ? "Analizando..." : "Escaneo Inteligente",
                            systemImage: "sparkles"
                        )
                        .font(.headline)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(appState.isScanning || appState.isCleaning)
                }
            }
        }
    }

    private var unifiedPillarsRow: some View {
        HStack(spacing: 14) {
            PillarSummaryCard(
                title: "Limpieza",
                value: ByteFormatting.format(appState.totalScannedBytes),
                subtitle: "\(appState.totalItemCount) elementos detectados",
                icon: "trash.circle",
                tint: .cyan
            ) {
                appState.selectedSection = .cleanup
            }

            PillarSummaryCard(
                title: "Seguridad",
                value: appState.securityAudit.map { "\($0.scorePercent)%" } ?? "—",
                subtitle: appState.securityAudit.map { "\($0.launchItems.count) ítems de inicio" } ?? "Sin auditar",
                icon: "checkmark.shield",
                tint: (appState.securityAudit?.scorePercent ?? 100) >= 80 ? .green : .orange
            ) {
                appState.selectedSection = .security
            }

            PillarSummaryCard(
                title: "Rendimiento",
                value: "\(Int(appState.systemSnapshot.cpu.usagePercent.rounded()))% CPU",
                subtitle: "\(ByteFormatting.format(appState.systemSnapshot.disk.availableBytes)) libres en disco",
                icon: "gauge.with.dots.needle.67percent",
                tint: .indigo
            ) {
                appState.selectedSection = .monitor
            }
        }
    }

    private var heroTitle: String {
        if appState.isCleaning { return "Limpiando de forma segura..." }
        if appState.isScanning { return "Analizando tu Mac..." }
        if appState.hasCompletedScan {
            return appState.totalScannedBytes == 0 ? "Tu Mac está impecable" : "Diagnóstico completado"
        }
        return "Cuida tu Mac en un solo clic"
    }

    private var heroSubtitle: String {
        if appState.isScanning, let current = appState.scanningCategory {
            return "Revisando \(current.title) y postura de seguridad de macOS..."
        }
        if appState.hasCompletedScan {
            return "Hemos analizado tus cachés, herramientas de desarrollo y seguridad de macOS. Todo se mueve de forma segura a la Papelera por defecto."
        }
        return "Escaneo rápido de cachés, desarrollo, seguridad de macOS (FileVault, Gatekeeper, SIP, Firewall) y telemetría en vivo."
    }

    private func cleanReportBanner(_ report: CleanReport) -> some View {
        HStack(spacing: 12) {
            Image(systemName: report.failures.isEmpty ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.title2)
                .foregroundStyle(report.failures.isEmpty ? .green : .orange)

            VStack(alignment: .leading, spacing: 2) {
                Text("Limpieza completada: \(ByteFormatting.format(report.freedBytes)) liberados")
                    .font(.headline)
                Text("\(report.cleanedCount) elementos procesados (\(report.movedToTrashCount) a la Papelera, \(report.permanentlyRemovedCount) eliminados).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Cerrar") { appState.lastCleanReport = nil }
                .buttonStyle(.borderless)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.green.opacity(0.10))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.green.opacity(0.25), lineWidth: 1))
        )
    }

    private var scanSummaryCards: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 14)], spacing: 14) {
            ForEach(appState.categoryResults) { result in
                Button {
                    appState.selectedCleanupCategory = result.kind
                    appState.selectedSection = .cleanup
                } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Image(systemName: result.kind.systemImage)
                                .font(.title3)
                                .foregroundStyle(Color.accentColor)
                            Spacer()
                            Text(result.accessDenied ? "Requiere permiso" : ByteFormatting.format(result.totalBytes))
                                .font(.headline.monospacedDigit())
                                .foregroundStyle(result.accessDenied ? .orange : .primary)
                        }

                        Text(result.kind.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)

                        Text("\(result.items.count) elementos · \(result.selectedCount) seleccionados")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var quickLaunchGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 14)], spacing: 14) {
            ForEach([NavigationSection.cleanup, .uninstaller, .spaceLens, .security, .maintenance, .monitor]) { section in
                Button {
                    appState.selectedSection = section
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        Image(systemName: section.systemImage)
                            .font(.title2)
                            .foregroundStyle(Color.accentColor)
                        Text(section.title)
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text(section.subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct PillarSummaryCard: View {
    let title: String
    let value: String
    let subtitle: String
    let icon: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(tint.opacity(0.14))
                        .frame(width: 40, height: 40)
                    Image(systemName: icon)
                        .font(.title3)
                        .foregroundStyle(tint)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(value)
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
            )
        }
        .buttonStyle(.plain)
    }
}
