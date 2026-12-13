import SwiftUI

struct SmartScanView: View {
    @Environment(AppState.self) private var appState
    @State private var pulse = false

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                heroSection
                    .padding(.top, 28)

                if let report = appState.lastCleanReport {
                    cleanReportBanner(report)
                }

                if appState.hasCompletedScan {
                    scanSummaryCards
                } else {
                    featureHighlights
                }
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 32)
        }
    }

    private var heroSection: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color.accentColor.opacity(appState.isScanning ? 0.28 : 0.16),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 20,
                            endRadius: 96
                        )
                    )
                    .frame(width: 192, height: 192)
                    .scaleEffect(appState.isScanning && pulse ? 1.08 : 0.96)
                    .animation(
                        appState.isScanning
                            ? .easeInOut(duration: 1.1).repeatForever(autoreverses: true)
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
                    .frame(width: 132, height: 132)
                    .background(
                        Circle()
                            .fill(.ultraThinMaterial)
                    )

                VStack(spacing: 4) {
                    if appState.isScanning || appState.isCleaning {
                        ProgressView()
                            .controlSize(.regular)
                    } else if appState.hasCompletedScan {
                        Text(ByteFormatting.format(appState.totalSelectedBytes))
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text("recuperables")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Image(systemName: "sparkles")
                            .font(.system(size: 40, weight: .light))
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
                    .frame(maxWidth: 520)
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
                        Label("Revisar detalles", systemImage: "list.bullet.rectangle")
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
                    .help("Volver a escanear")
                    .disabled(appState.isScanning || appState.isCleaning)
                } else {
                    Button {
                        Task { await appState.runSmartScan() }
                    } label: {
                        Label(
                            appState.isScanning ? "Escaneando..." : "Analizar mi Mac",
                            systemImage: "magnifyingglass"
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

    private var heroTitle: String {
        if appState.isCleaning {
            return "Limpiando de forma segura..."
        }
        if appState.isScanning {
            return "Analizando tu Mac..."
        }
        if appState.hasCompletedScan {
            if appState.totalScannedBytes == 0 {
                return "Tu Mac está impecable"
            }
            return "Análisis completado"
        }
        return "Mantén tu Mac limpio y ágil"
    }

    private var heroSubtitle: String {
        if appState.isScanning, let current = appState.scanningCategory {
            return "Revisando \(current.title) (\(current.displayPath))..."
        }
        if appState.hasCompletedScan {
            if appState.totalScannedBytes == 0 {
                return "No se han encontrado archivos innecesarios en las rutas revisadas."
            }
            return "Hemos encontrado \(appState.totalItemCount) elementos (\(ByteFormatting.format(appState.totalScannedBytes))). Por seguridad, las cachés y registros se envían a la Papelera."
        }
        return "Niteo inspecciona tus cachés de usuario, registros y cachés de desarrollo mostrando cada archivo antes de tocar nada."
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
            Button("Cerrar") {
                appState.lastCleanReport = nil
            }
            .buttonStyle(.borderless)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.green.opacity(0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.green.opacity(0.25), lineWidth: 1)
                )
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
                            if result.accessDenied {
                                Text("Requiere permiso")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.orange)
                            } else {
                                Text(ByteFormatting.format(result.totalBytes))
                                    .font(.headline.monospacedDigit())
                                    .foregroundStyle(.primary)
                            }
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
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                            )
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var featureHighlights: some View {
        HStack(spacing: 14) {
            HighlightCard(
                icon: "shield.checkered",
                title: "100% transparente",
                text: "Siempre ves cada carpeta, su tamaño real y puedes abrirla en Finder antes de limpiar."
            )
            HighlightCard(
                icon: "hammer.circle",
                title: "Listo para desarrolladores",
                text: "Detecta gigabytes ocultos en DerivedData de Xcode y cachés de Homebrew."
            )
            HighlightCard(
                icon: "gauge.with.dots.needle.67percent",
                title: "Monitor en tiempo real",
                text: "CPU, RAM y disco visibles en la barra de menú sin demonios ocultos."
            )
        }
    }
}

private struct HighlightCard: View {
    let icon: String
    let title: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(Color.accentColor)
            Text(title)
                .font(.headline)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
        )
    }
}
