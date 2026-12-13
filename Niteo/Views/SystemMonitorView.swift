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
                        Text("Lectura nativa en tiempo real cada 2 segundos")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Label("Activo", systemImage: "circle.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.green)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 16)], spacing: 16) {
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

                systemInfoStrip(snapshot)
            }
            .padding(24)
        }
    }

    private func systemInfoStrip(_ snapshot: SystemSnapshot) -> some View {
        HStack(spacing: 24) {
            InfoPill(label: "Sistema", value: snapshot.macOSVersion)
            Divider().frame(height: 28)
            InfoPill(label: "Arquitectura", value: snapshot.architecture)
            Divider().frame(height: 28)
            InfoPill(label: "Tiempo encendido", value: snapshot.formattedUptime)
            Spacer()
        }
        .padding(16)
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
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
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
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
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
