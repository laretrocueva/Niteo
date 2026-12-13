import AppKit
import SwiftUI

struct MenuBarMonitorView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let snapshot = appState.systemSnapshot

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Niteo", systemImage: "sparkles")
                    .font(.headline)
                    .foregroundStyle(Color.accentColor)
                Spacer()
                Text("Encendido \(snapshot.formattedUptime)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 9) {
                MenuMetricBar(
                    icon: "cpu",
                    title: "CPU",
                    detail: "\(Int(snapshot.cpu.usagePercent.rounded()))%",
                    percent: snapshot.cpu.usagePercent,
                    tint: .cyan
                )
                MenuMetricBar(
                    icon: "memorychip",
                    title: "Memoria",
                    detail: "\(ByteFormatting.format(snapshot.memory.usedBytes)) / \(ByteFormatting.format(snapshot.memory.totalBytes))",
                    percent: snapshot.memory.usagePercent,
                    tint: .indigo
                )
                MenuMetricBar(
                    icon: "internaldrive",
                    title: "Disco libre",
                    detail: ByteFormatting.format(snapshot.disk.availableBytes),
                    percent: snapshot.disk.usagePercent,
                    tint: snapshot.disk.usagePercent > 85 ? .orange : .teal
                )
            }

            HStack(spacing: 12) {
                Label(ByteFormatting.formatSpeed(snapshot.network.bytesInPerSec), systemImage: "arrow.down")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                Label(ByteFormatting.formatSpeed(snapshot.network.bytesOutPerSec), systemImage: "arrow.up")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer()
                if snapshot.battery.hasBattery {
                    let healthSuffix = snapshot.battery.realHealthPercent.map { String(format: " (%.0f%% vida)", $0) } ?? ""
                    Label("\(snapshot.battery.currentPercent)%\(healthSuffix)", systemImage: snapshot.battery.isCharging ? "battery.100percent.bolt" : "battery.100percent")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.green)
                }
            }

            Divider()

            Button {
                Task { await appState.purgeInactiveMemory() }
            } label: {
                if appState.isPurgingMemory {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini)
                        Text("Liberando RAM...")
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    Label(
                        "Liberar RAM (\(ByteFormatting.format(snapshot.memory.reclaimableBytes)) purgable)",
                        systemImage: "bolt.circle"
                    )
                    .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(.indigo)
            .controlSize(.small)
            .disabled(appState.isPurgingMemory)

            if let purge = appState.lastMemoryPurgeResult {
                Text(purge.message)
                    .font(.caption2)
                    .foregroundStyle(purge.succeeded ? .green : .secondary)
                    .lineLimit(2)
            }

            HStack(spacing: 8) {
                Button {
                    openMainWindow()
                } label: {
                    Label("Abrir Niteo", systemImage: "macwindow")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button {
                    openMainWindow()
                    appState.selectedSection = .smartScan
                    Task { await appState.runSmartScan() }
                } label: {
                    Label("Escanear", systemImage: "magnifyingglass")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            HStack {
                Spacer()
                Button("Salir de Niteo") {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(width: 310)
    }

    private func openMainWindow() {
        NSApplication.shared.activate(ignoringOtherApps: true)
        if let existing = NSApplication.shared.windows.first(where: { $0.canBecomeMain && !$0.title.isEmpty }) {
            existing.makeKeyAndOrderFront(nil)
        } else {
            openWindow(id: "main")
        }
    }
}

private struct MenuMetricBar: View {
    let icon: String
    let title: String
    let detail: String
    let percent: Double
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(title, systemImage: icon)
                    .font(.caption.weight(.medium))
                Spacer()
                Text(detail)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: min(100, max(0, percent)), total: 100)
                .tint(tint)
        }
    }
}
