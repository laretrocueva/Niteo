import AppKit
import SwiftUI

struct SystemMonitorView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        let snapshot = appState.systemSnapshot

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Monitor de Rendimiento")
                            .font(.title2.bold())
                        Text("Telemetría nativa Darwin/Mach en tiempo real (CPU, RAM, disco, red y procesos)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Monitor de Actividad") {
                        appState.openActivityMonitor()
                    }
                    .buttonStyle(.bordered)

                    Label("En vivo", systemImage: "circle.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.green)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 245), spacing: 16)], spacing: 16) {
                    MetricGaugeCard(
                        title: "CPU",
                        icon: "cpu",
                        percentage: snapshot.cpu.usagePercent,
                        tint: .cyan,
                        primaryValue: "\(Int(snapshot.cpu.usagePercent.rounded()))%",
                        details: [
                            ("Usuario", String(format: "%.1f%%", snapshot.cpu.userPercent)),
                            ("Sistema", String(format: "%.1f%%", snapshot.cpu.systemPercent)),
                            ("Núcleos", "\(snapshot.cpu.coreCount)")
                        ]
                    )

                    MetricGaugeCard(
                        title: "Memoria RAM",
                        icon: "memorychip",
                        percentage: snapshot.memory.usagePercent,
                        tint: .indigo,
                        primaryValue: ByteFormatting.format(snapshot.memory.usedBytes),
                        details: [
                            ("Total", ByteFormatting.format(snapshot.memory.totalBytes)),
                            ("Activa", ByteFormatting.format(snapshot.memory.activeBytes)),
                            ("Comprimida", ByteFormatting.format(snapshot.memory.compressedBytes))
                        ]
                    )

                    MetricGaugeCard(
                        title: "Almacenamiento",
                        icon: "internaldrive",
                        percentage: snapshot.disk.usagePercent,
                        tint: snapshot.disk.usagePercent > 85 ? .orange : .teal,
                        primaryValue: ByteFormatting.format(snapshot.disk.availableBytes),
                        details: [
                            ("Volumen", snapshot.disk.volumeName),
                            ("Usado", ByteFormatting.format(snapshot.disk.usedBytes)),
                            ("Capacidad", ByteFormatting.format(snapshot.disk.totalBytes))
                        ]
                    )
                }

                memoryOptimizerCard(snapshot)

                HStack(spacing: 16) {
                    SparklineCard(
                        title: "Historial de CPU",
                        subtitle: "Último minuto",
                        values: appState.cpuHistory,
                        tint: .cyan
                    )
                    SparklineCard(
                        title: "Historial de Memoria",
                        subtitle: "Último minuto",
                        values: appState.memoryHistory,
                        tint: .indigo
                    )
                }

                networkAndProcessesRow(snapshot)

                systemInfoStrip(snapshot)
            }
            .padding(24)
        }
    }

    private func networkAndProcessesRow(_ snapshot: SystemSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                HStack(spacing: 12) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.cyan)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Red · Descarga")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(ByteFormatting.formatSpeed(snapshot.network.bytesInPerSec))
                            .font(.headline.monospacedDigit())
                    }
                    Spacer()
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor))
                )

                HStack(spacing: 12) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.indigo)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Red · Subida")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(ByteFormatting.formatSpeed(snapshot.network.bytesOutPerSec))
                            .font(.headline.monospacedDigit())
                    }
                    Spacer()
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor))
                )
            }

            HStack(alignment: .top, spacing: 16) {
                ProcessListCard(
                    title: "Top Procesos · CPU",
                    processes: snapshot.topCPUProcesses,
                    mode: .cpu
                )
                ProcessListCard(
                    title: "Top Procesos · Memoria",
                    processes: snapshot.topMemoryProcesses,
                    mode: .memory
                )
            }
        }
    }

    private func memoryOptimizerCard(_ snapshot: SystemSnapshot) -> some View {
        let mem = snapshot.memory
        let pressureColor: Color = switch mem.pressureLevel {
        case .normal: .green
        case .elevated: .orange
        case .high: .red
        }

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.indigo.opacity(0.14))
                        .frame(width: 44, height: 44)
                    Image(systemName: "bolt.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.indigo)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text("Liberador de Memoria RAM")
                            .font(.headline)
                        Text("Presión: \(mem.pressureLevel.rawValue)")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(pressureColor.opacity(0.15)))
                            .foregroundStyle(pressureColor)
                    }
                    Text("Memoria inactiva / purgable disponible: \(ByteFormatting.format(mem.reclaimableBytes)) · Libre: \(ByteFormatting.format(mem.freeBytes))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    Task { await appState.purgeInactiveMemory() }
                } label: {
                    if appState.isPurgingMemory {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text("Liberando...")
                        }
                    } else {
                        Label("Liberar RAM", systemImage: "memorychip")
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.indigo)
                .disabled(appState.isPurgingMemory)
            }

            if let purge = appState.lastMemoryPurgeResult {
                HStack(spacing: 8) {
                    Image(systemName: purge.succeeded ? "checkmark.circle.fill" : "info.circle.fill")
                        .foregroundStyle(purge.succeeded ? .green : (purge.wasCancelled ? .secondary : .orange))
                    Text(purge.message)
                        .font(.caption)
                    Spacer()
                    Button("Cerrar") { appState.lastMemoryPurgeResult = nil }
                        .buttonStyle(.borderless)
                        .font(.caption)
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill((purge.succeeded ? Color.green : Color.secondary).opacity(0.10))
                )
            }

            if !appState.runningUserApps.isEmpty {
                Divider()

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Apps abiertas por consumo real de RAM")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("Incluye procesos auxiliares")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }

                    ForEach(appState.runningUserApps.prefix(6)) { app in
                        HStack(spacing: 10) {
                            if let url = app.bundleURL {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                    .resizable()
                                    .frame(width: 22, height: 22)
                            } else {
                                Image(systemName: "app")
                                    .frame(width: 22, height: 22)
                            }

                            Text(app.name)
                                .font(.subheadline)
                                .lineLimit(1)

                            Spacer()

                            Text(ByteFormatting.format(app.memoryBytes))
                                .font(.caption.bold().monospacedDigit())
                                .foregroundStyle(.secondary)

                            Button("Cerrar") {
                                appState.quitUserApp(app)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                            .help("Cerrar \(app.name) de forma segura")
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.indigo.opacity(0.22), lineWidth: 1))
        )
        .task {
            await appState.refreshRunningApps()
        }
    }

    private func systemInfoStrip(_ snapshot: SystemSnapshot) -> some View {
        HStack(spacing: 24) {
            InfoPill(label: "Sistema", value: snapshot.macOSVersion)
            Divider().frame(height: 28)
            InfoPill(label: "Arquitectura", value: snapshot.architecture)
            Divider().frame(height: 28)
            InfoPill(label: "Tiempo encendido", value: snapshot.formattedUptime)
            if snapshot.battery.hasBattery {
                Divider().frame(height: 28)
                let healthText = snapshot.battery.realHealthPercent.map { String(format: " · Salud %.1f%%", $0) } ?? ""
                InfoPill(
                    label: "Batería",
                    value: "\(snapshot.battery.currentPercent)%\(healthText) · \(snapshot.battery.cycleCount) ciclos"
                )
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
}

private struct ProcessListCard: View {
    enum Mode { case cpu, memory }

    let title: String
    let processes: [ProcessSample]
    let mode: Mode

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)

            if processes.isEmpty {
                Text("Recopilando procesos...")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                ForEach(processes) { proc in
                    HStack {
                        Text(proc.name)
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                        Spacer()
                        Text(
                            mode == .cpu
                                ? String(format: "%.1f%%", proc.cpuPercent)
                                : ByteFormatting.format(proc.memoryBytes)
                        )
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
        )
    }
}

private struct MetricGaugeCard: View {
    let title: String
    let icon: String
    let percentage: Double
    let tint: Color
    let primaryValue: String
    let details: [(String, String)]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(title, systemImage: icon)
                    .font(.headline)
                Spacer()
                Text("\(Int(percentage.rounded()))%")
                    .font(.subheadline.bold().monospacedDigit())
                    .foregroundStyle(tint)
            }

            HStack(spacing: 16) {
                ZStack {
                    Circle()
                        .stroke(tint.opacity(0.16), lineWidth: 9)
                    Circle()
                        .trim(from: 0, to: min(1, max(0, percentage / 100)))
                        .stroke(tint, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.easeOut(duration: 0.4), value: percentage)
                    Text(primaryValue)
                        .font(.caption.bold().monospacedDigit())
                        .multilineTextAlignment(.center)
                }
                .frame(width: 78, height: 78)

                VStack(alignment: .leading, spacing: 6) {
                    ForEach(details, id: \.0) { row in
                        HStack {
                            Text(row.0)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(row.1)
                                .font(.caption.weight(.medium).monospacedDigit())
                        }
                    }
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
}

private struct SparklineCard: View {
    let title: String
    let subtitle: String
    let values: [Double]
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(.headline)
                Spacer()
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Canvas { context, size in
                guard values.count > 1 else { return }
                let stepX = size.width / CGFloat(max(values.count - 1, 1))

                var linePath = Path()
                var fillPath = Path()

                for (index, val) in values.enumerated() {
                    let x = CGFloat(index) * stepX
                    let normalized = min(1, max(0, val / 100))
                    let y = size.height - (CGFloat(normalized) * (size.height - 6)) - 3
                    let point = CGPoint(x: x, y: y)
                    if index == 0 {
                        linePath.move(to: point)
                        fillPath.move(to: CGPoint(x: x, y: size.height))
                        fillPath.addLine(to: point)
                    } else {
                        linePath.addLine(to: point)
                        fillPath.addLine(to: point)
                    }
                }

                fillPath.addLine(to: CGPoint(x: size.width, y: size.height))
                fillPath.closeSubpath()

                context.fill(
                    fillPath,
                    with: .linearGradient(
                        Gradient(colors: [tint.opacity(0.28), tint.opacity(0.02)]),
                        startPoint: .zero,
                        endPoint: CGPoint(x: 0, y: size.height)
                    )
                )
                context.stroke(linePath, with: .color(tint), lineWidth: 2)
            }
            .frame(height: 82)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
        )
    }
}

private struct InfoPill: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.weight(.semibold))
        }
    }
}
