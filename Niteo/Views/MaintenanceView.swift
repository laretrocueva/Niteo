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
                    ramPurgeMaintenanceCard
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
        let realHealth = battery.realHealthPercent ?? Double(battery.macOSHealthPercent ?? 100)
        let ringColor: Color = switch battery.condition {
        case .optimal: .green
        case .good: .teal
        case .degraded: .orange
        case .serviceRecommended: .red
        }

        return VStack(alignment: .leading, spacing: 14) {
            if battery.hasBattery {
                HStack(spacing: 18) {
                    ZStack {
                        Circle()
                            .stroke(ringColor.opacity(0.16), lineWidth: 10)
                        Circle()
                            .trim(from: 0, to: min(1.0, max(0.0, realHealth / 100.0)))
                            .stroke(ringColor, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        VStack(spacing: 1) {
                            Text(String(format: "%.1f%%", realHealth))
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                .monospacedDigit()
                            Text("vida real")
                                .font(.system(size: 9))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 84, height: 84)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Text("Salud real de la batería")
                                .font(.headline)
                            Text(battery.condition.rawValue)
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(ringColor.opacity(0.16)))
                                .foregroundStyle(ringColor)
                            Spacer()
                            if let macOSHealth = battery.macOSHealthPercent {
                                Text("Ajustes de macOS: \(macOSHealth)%")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 165), spacing: 10)], alignment: .leading, spacing: 8) {
                            if let rawMax = battery.rawMaxCapacityMAh, let design = battery.designCapacityMAh {
                                BatteryStatPill(
                                    label: "Capacidad real vs. fábrica",
                                    value: "\(rawMax) / \(design) mAh"
                                )
                            }

                            BatteryStatPill(
                                label: "Ciclos de carga",
                                value: "\(battery.cycleCount) / \(battery.designCycleCount) (\(String(format: "%.1f%%", battery.cycleUsagePercent)))"
                            )

                            let chargeState = battery.isCharging
                                ? "Cargando"
                                : (battery.isPluggedIn ? "Conectado" : (battery.formattedTimeRemaining.map { "\($0) restantes" } ?? "En batería"))
                            BatteryStatPill(
                                label: "Carga actual",
                                value: "\(battery.currentPercent)% · \(chargeState)"
                            )

                            if let watts = battery.powerWatts, let volts = battery.voltageVolts {
                                BatteryStatPill(
                                    label: battery.isCharging ? "Potencia de carga" : "Consumo actual",
                                    value: String(format: "%.1f W · %.2f V", watts, volts)
                                )
                            } else if let temp = battery.temperatureCelsius {
                                BatteryStatPill(
                                    label: "Temperatura",
                                    value: String(format: "%.1f °C", temp)
                                )
                            }
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text("Desgaste por ciclos")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text("\(max(0, battery.designCycleCount - battery.cycleCount)) ciclos restantes estimados")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            ProgressView(value: battery.cycleUsagePercent, total: 100)
                                .tint(ringColor)
                        }
                    }
                }
            } else {
                HStack(spacing: 16) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.green.opacity(0.14))
                            .frame(width: 48, height: 48)
                        Image(systemName: "desktopcomputer")
                            .font(.title2)
                            .foregroundStyle(.green)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Mac de escritorio")
                            .font(.headline)
                        Text("Conectado a corriente continua · \(appState.systemSnapshot.architecture) · Encendido \(appState.systemSnapshot.formattedUptime)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
        )
    }

    private var ramPurgeMaintenanceCard: some View {
        let mem = appState.systemSnapshot.memory
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "memorychip")
                    .font(.title2)
                    .foregroundStyle(.indigo)
                Text("Liberar memoria RAM inactiva")
                    .font(.headline)
                Spacer()
            }

            Text("Ejecuta /usr/sbin/purge con autorización de macOS para vaciar memoria inactiva y caché de disco (\(ByteFormatting.format(mem.reclaimableBytes)) purgable ahora).")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let result = appState.lastMemoryPurgeResult {
                HStack(spacing: 6) {
                    Image(systemName: result.succeeded ? "checkmark.circle.fill" : "info.circle.fill")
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
                    Task { await appState.purgeInactiveMemory() }
                } label: {
                    if appState.isPurgingMemory {
                        ProgressView().controlSize(.small)
                    } else {
                        Text("Liberar RAM")
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.indigo)
                .disabled(appState.isPurgingMemory)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.indigo.opacity(0.20), lineWidth: 1))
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

private struct BatteryStatPill: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.weight(.semibold).monospacedDigit())
        }
    }
}
