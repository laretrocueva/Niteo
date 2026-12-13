import SwiftUI

@main
struct NiteoApp: App {
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup(id: "main") {
            ContentView()
                .environment(appState)
                .frame(minWidth: 900, minHeight: 600)
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
        .defaultSize(width: 1020, height: 680)

        MenuBarExtra {
            MenuBarMonitorView()
                .environment(appState)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                Text("\(Int(appState.systemSnapshot.cpu.usagePercent.rounded()))%")
                    .monospacedDigit()
            }
        }
        .menuBarExtraStyle(.window)
    }
}
