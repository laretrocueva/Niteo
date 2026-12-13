import SwiftUI

struct JunkCleanupView: View {
    @Environment(AppState.self) private var appState
    @State private var searchText = ""

    var body: some View {
        @Bindable var state = appState

        VStack(spacing: 0) {
            HSplitView {
                categoryList
                    .frame(minWidth: 230, idealWidth: 260, maxWidth: 310)
                itemsDetailPane
                    .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
            }

            Divider()
            bottomActionBar(state: state)
        }
        .task {
            if !appState.hasCompletedScan && !appState.isScanning {
                await appState.runSmartScan()
            }
        }
    }

    private var categoryList: some View {
        List(appState.categoryResults) { result in
            let isActive = appState.selectedCleanupCategory == result.kind
            HStack(spacing: 10) {
                Button {
                    appState.toggleCategory(result.kind)
                } label: {
                    Image(systemName: result.allSelected ? "checkmark.circle.fill" : (result.selectedCount > 0 ? "minus.circle.fill" : "circle"))
                        .foregroundStyle(result.selectedCount > 0 ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)
                .disabled(result.items.isEmpty)

                Image(systemName: result.kind.systemImage)
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 18)

                VStack(alignment: .leading, spacing: 2) {
                    Text(result.kind.title)
                        .font(.subheadline.weight(.medium))
                    Text("\(result.items.count) elementos")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(result.accessDenied ? "Permiso" : ByteFormatting.format(result.totalBytes))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(result.accessDenied ? .orange : .secondary)
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isActive ? Color.accentColor.opacity(0.14) : Color.clear)
            )
            .contentShape(Rectangle())
            .onTapGesture {
                appState.selectedCleanupCategory = result.kind
                searchText = ""
            }
            .listRowSeparator(.hidden)
        }
        .listStyle(.inset)
    }

    private var itemsDetailPane: some View {
        let current = appState.result(for: appState.selectedCleanupCategory)
        let visibleItems = searchText.isEmpty
            ? current.items
            : current.items.filter { $0.name.localizedCaseInsensitiveContains(searchText) }

        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: current.kind.systemImage)
                        .font(.title2)
                        .foregroundStyle(Color.accentColor)
                    Text(current.kind.title)
                        .font(.title2.bold())
                    Spacer()
                    Text(ByteFormatting.format(current.selectedBytes))
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(Color.accentColor)
                }
                Text(current.kind.description)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack {
                    Text(current.kind.displayPath)
                        .font(.caption.monospaced())
                        .foregroundStyle(.tertiary)
                    Spacer()
                    if !current.items.isEmpty {
                        TextField("Filtrar por nombre...", text: $searchText)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 210)
                    }
                }
            }
            .padding(16)

            Divider()

            if appState.isScanning {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Escaneando archivos...")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if current.accessDenied {
                VStack(spacing: 14) {
                    Image(systemName: "lock.shield")
                        .font(.system(size: 38))
                        .foregroundStyle(.orange)
                    Text("macOS protege el acceso a \(current.kind.displayPath)")
                        .font(.headline)
                    Text("Para que Niteo pueda inspeccionar y vaciar la Papelera, concede \"Acceso total al disco\" a Niteo en Ajustes del Sistema.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 380)
                    Button("Abrir Ajustes de Privacidad") {
                        appState.openFullDiskAccessSettings()
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
            } else if visibleItems.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "checkmark.seal")
                        .font(.system(size: 36))
                        .foregroundStyle(.green)
                    Text(searchText.isEmpty ? "Nada pendiente en \(current.kind.title)" : "Sin resultados para «\(searchText)»")
                        .font(.headline)
                    Text(searchText.isEmpty ? "Esta categoría está completamente limpia." : "Prueba con otro término de búsqueda.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(visibleItems) { item in
                    HStack(spacing: 10) {
                        Button {
                            appState.toggleItem(item.id, in: current.kind)
                        } label: {
                            Image(systemName: item.isSelected ? "checkmark.square.fill" : "square")
                                .foregroundStyle(item.isSelected ? Color.accentColor : Color.secondary)
                        }
                        .buttonStyle(.plain)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                                .font(.body)
                                .lineLimit(1)
                            Text(item.url.path)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        Spacer()

                        Text(ByteFormatting.format(item.sizeBytes))
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)

                        Button {
                            appState.revealInFinder(item.url)
                        } label: {
                            Image(systemName: "magnifyingglass.circle")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Mostrar en Finder")
                    }
                    .padding(.vertical, 3)
                }
                .listStyle(.inset)
            }
        }
    }

    private func bottomActionBar(state: AppState) -> some View {
        @Bindable var bindable = state
        return HStack(spacing: 14) {
            Toggle("Mover cachés a la Papelera (seguro)", isOn: $bindable.moveNonTrashToTrash)
                .toggleStyle(.checkbox)
                .font(.subheadline)

            Spacer()

            VStack(alignment: .trailing, spacing: 1) {
                Text("\(appState.totalSelectedCount) seleccionados")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(ByteFormatting.format(appState.totalSelectedBytes))
                    .font(.headline.monospacedDigit())
            }

            Button {
                Task { await appState.runSmartScan() }
            } label: {
                Label("Re-escanear", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .disabled(appState.isScanning || appState.isCleaning)

            Button {
                appState.showCleanConfirmation = true
            } label: {
                Label("Limpiar selección", systemImage: "sparkles")
            }
            .buttonStyle(.borderedProminent)
            .disabled(appState.totalSelectedCount == 0 || appState.isScanning || appState.isCleaning)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(.bar)
    }
}
