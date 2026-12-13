import SwiftUI

struct MaintenanceView: View {
    @Environment(AppState.self) private var appState
    @State private var confirmDownloadsArchive = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Mantenimiento y Salud del Mac")
                            .font(.title2.bold())
                        Text("Acciones nativas seguras sin modificar archivos protegidos de macOS")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        appState.exportHealthReport()
                    } label: {
                        Label("Exportar informe Markdown", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.borderedProminent)
                }

                batteryHealthCard

                Text("Tareas rápidas de mantenimiento")
                    .font(.headline)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 14)], spacing: 14) {
                    ForEach(MaintenanceTaskKind.allCases) { kind in
                        maintenanceTaskCard(kind)
                    }
                }
            }
            .padding(24)
        }
        .alert("Archivar descargas antiguas", isPresented: $confirmDownloadsArchive) {
            Button("Cancelar", role: .cancel) {}
            Button("Mover a la Papelera", role: .destructive) {
                Task { await appState.runMaintenanceTask(.cleanOldDownloads) }
            }
        } message: {
            Text("Se moverán a la Papelera los elementos de ~/Downloads que lleven más de 60 días sin modificarse.")
        }
    }

    private var batteryHealthCard: some View {
        let battery = appState.systemSnapshot.battery
        return HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.green.opacity(0.14))
                    .frame(width: 48, height: 48)
                Image(systemName: battery.hasBattery ? (battery.isCharging ? "battery.100percent.bolt" : "battery.100percent") : "desktopcomputer")
                    .font(.title2)
                    .foregroundStyle(.green)
            }

            if battery.hasBattery {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Salud de la batería")
                        .font(.headline)
                    HStack(spacing: 16) {
                        Text("Carga: \(battery.currentPercent)%")
                        Text("Ciclos: \(battery.cycleCount)")
                        if let health = battery.healthPercent {
                            Text("Capacidad máxima: \(health)%")
                        }
                        if let temp = battery.temperatureCelsius {
                            Text(String(format: "Temp: %.1f °C", temp))
                        }
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Mac de escritorio")
                        .font(.headline)
                    Text("Conectado a corriente continua · \(appState.systemSnapshot.architecture) · Encendido \(appState.systemSnapshot.formattedUptime)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
        )
    }

    private func maintenanceTaskCard(_ kind: MaintenanceTaskKind) -> some View {
        let isRunning = appState.runningMaintenanceTask == kind
        let result = appState.maintenanceResults[kind]

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: kind.systemImage)
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                Text(kind.title)
                    .font(.headline)
                Spacer()
            }

            Text(kind.subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let result {
                HStack(spacing: 6) {
                    Image(systemName: result.succeeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(result.succeeded ? .green : .orange)
                    Text(result.message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill((result.succeeded ? Color.green : Color.orange).opacity(0.10)))
            }

            HStack {
                Spacer()
                Button {
                    if kind.requiresConfirmation {
                        confirmDownloadsArchive = true
                    } else {
                        Task { await appState.runMaintenanceTask(kind) }
                    }
                } label: {
                    if isRunning {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Text("Ejecutar")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(appState.runningMaintenanceTask != nil)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
        )
    }
}
