import SwiftUI

private enum SpaceTabMode: String, CaseIterable, Identifiable {
    case lens = "Mapa de Espacio"
    case largeFiles = "Archivos Grandes"
    case duplicates = "Duplicados SHA-256"

    var id: String { rawValue }
}

struct SpaceLensView: View {
    @Environment(AppState.self) private var appState
    @State private var mode: SpaceTabMode = .lens
    @State private var confirmLargeTrash = false
    @State private var confirmDuplicatesTrash = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("Modo", selection: $mode) {
                    ForEach(SpaceTabMode.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 460)
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)

            if let banner = appState.spaceCleanBanner {
                HStack {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text(banner)
                        .font(.subheadline)
                    Spacer()
                    Button("Cerrar") { appState.spaceCleanBanner = nil }
                        .buttonStyle(.borderless)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .background(Color.green.opacity(0.10))
            }

            Divider()

            switch mode {
            case .lens:
                spaceLensPane
            case .largeFiles:
                largeFilesPane
            case .duplicates:
                duplicatesPane
            }
        }
        .alert("Mover archivos grandes a la Papelera", isPresented: $confirmLargeTrash) {
            Button("Cancelar", role: .cancel) {}
            Button("Mover a la Papelera", role: .destructive) {
                Task { await appState.trashSelectedLargeFiles() }
            }
        } message: {
            let count = appState.selectedLargeFiles.count
            let bytes = appState.selectedLargeFiles.reduce(Int64(0)) { $0 + $1.sizeBytes }
            Text("Se moverán \(count) archivos (\(ByteFormatting.format(bytes))) a la Papelera de macOS.")
        }
        .alert("Mover copias duplicadas a la Papelera", isPresented: $confirmDuplicatesTrash) {
            Button("Cancelar", role: .cancel) {}
            Button("Mover copias a la Papelera", role: .destructive) {
                Task { await appState.trashSelectedDuplicates() }
            }
        } message: {
            Text("Niteo conservará siempre al menos 1 copia original por cada grupo verificado por SHA-256 y moverá las copias seleccionadas (\(ByteFormatting.format(appState.totalDuplicateReclaimableBytes))) a la Papelera.")
        }
    }

    // MARK: - Space Lens

    private var spaceLensPane: some View {
        let total = max(1, appState.spaceLensEntries.reduce(Int64(0)) { $0 + $1.sizeBytes })

        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    Task { await appState.navigateSpaceLensUp() }
                } label: {
                    Label("Subir", systemImage: "chevron.left")
                }
                .buttonStyle(.bordered)
                .disabled(appState.isScanningSpaceLens || appState.spaceLensRootURL.path == "/")

                Text(appState.spaceLensRootURL.path)
                    .font(.caption.monospaced())
                    .lineLimit(1)
                    .truncationMode(.head)
                    .foregroundStyle(.secondary)

                Spacer()

                Button("Elegir carpeta…") {
                    if let chosen = appState.pickFolder(title: "Elegir carpeta para analizar espacio") {
                        Task { await appState.loadSpaceLens(at: chosen, pushHistory: true) }
                    }
                }
                .buttonStyle(.bordered)

                Button {
                    Task { await appState.loadSpaceLens(at: appState.spaceLensRootURL, pushHistory: false) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .disabled(appState.isScanningSpaceLens)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)

            Divider()

            if appState.isScanningSpaceLens {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Calculando tamaños de \(appState.spaceLensRootURL.lastPathComponent)...")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if appState.spaceLensEntries.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "folder")
                        .font(.system(size: 36))
                        .foregroundStyle(.secondary)
                    Text("Carpeta vacía o sin permisos de lectura")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(appState.spaceLensEntries) { entry in
                    let fraction = Double(entry.sizeBytes) / Double(total)
                    HStack(spacing: 12) {
                        Image(systemName: entry.isDirectory ? "folder.fill" : "doc.fill")
                            .foregroundStyle(entry.isDirectory ? Color.accentColor : Color.secondary)
                            .frame(width: 20)

                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(entry.name)
                                    .font(.body.weight(entry.isDirectory ? .medium : .regular))
                                    .lineLimit(1)
                                Spacer()
                                Text(ByteFormatting.format(entry.sizeBytes))
                                    .font(.subheadline.bold().monospacedDigit())
                                Text(String(format: "%.1f%%", fraction * 100))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 46, alignment: .trailing)
                            }

                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(Color.primary.opacity(0.07))
                                    Capsule()
                                        .fill(entry.isDirectory ? Color.accentColor : Color.indigo)
                                        .frame(width: max(4, geo.size.width * fraction))
                                }
                            }
                            .frame(height: 6)
                        }

                        Button {
                            appState.revealInFinder(entry.url)
                        } label: {
                            Image(systemName: "magnifyingglass.circle")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Mostrar en Finder")

                        if entry.isDirectory {
                            Button {
                                Task { await appState.loadSpaceLens(at: entry.url, pushHistory: true) }
                            } label: {
                                Image(systemName: "chevron.right")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Explorar esta carpeta")
                        }
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        if entry.isDirectory {
                            Task { await appState.loadSpaceLens(at: entry.url, pushHistory: true) }
                        } else {
                            appState.revealInFinder(entry.url)
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .task {
            if appState.spaceLensEntries.isEmpty && !appState.isScanningSpaceLens {
                await appState.loadSpaceLens(at: appState.spaceLensRootURL, pushHistory: false)
            }
        }
    }

    // MARK: - Large Files

    private var largeFilesPane: some View {
        @Bindable var state = appState

        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                Picker("Tamaño mínimo", selection: $state.largeFileThreshold) {
                    ForEach(LargeFileSizeThreshold.allCases) { threshold in
                        Text(threshold.label).tag(threshold)
                    }
                }
                .frame(width: 195)

                Picker("Tipo", selection: $state.largeFileTypeFilter) {
                    ForEach(LargeFileTypeFilter.allCases) { filter in
                        Text(filter.rawValue).tag(filter)
                    }
                }
                .frame(width: 185)

                Spacer()

                Button(appState.largeFilesRootURL?.lastPathComponent ?? "Carpetas de usuario") {
                    if let folder = appState.pickFolder(title: "Elegir carpeta para buscar archivos grandes") {
                        appState.largeFilesRootURL = folder
                        Task { await appState.scanLargeFiles() }
                    }
                }
                .buttonStyle(.bordered)

                Button {
                    Task { await appState.scanLargeFiles() }
                } label: {
                    Label("Buscar", systemImage: "magnifyingglass")
                }
                .buttonStyle(.borderedProminent)
                .disabled(appState.isScanningLargeFiles)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)

            Divider()

            if appState.isScanningLargeFiles {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Buscando archivos mayores de \(appState.largeFileThreshold.label)...")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if appState.filteredLargeFiles.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "doc.badge.ellipsis")
                        .font(.system(size: 36))
                        .foregroundStyle(.secondary)
                    Text("No se han encontrado archivos que superen \(appState.largeFileThreshold.label)")
                        .font(.headline)
                    Text("Prueba bajando el umbral de tamaño o eligiendo otra carpeta.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(appState.filteredLargeFiles) { file in
                    HStack(spacing: 10) {
                        Button {
                            appState.toggleLargeFile(file.id)
                        } label: {
                            Image(systemName: file.isSelected ? "checkmark.square.fill" : "square")
                                .foregroundStyle(file.isSelected ? Color.accentColor : Color.secondary)
                        }
                        .buttonStyle(.plain)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(file.name)
                                    .font(.body)
                                    .lineLimit(1)
                                Text(file.typeCategory.rawValue)
                                    .font(.caption2)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(Color.secondary.opacity(0.14)))
                                    .foregroundStyle(.secondary)
                            }
                            Text(file.url.path)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        Spacer()

                        if let date = file.modifiedDate {
                            Text(date, style: .date)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Text(ByteFormatting.format(file.sizeBytes))
                            .font(.subheadline.bold().monospacedDigit())
                            .frame(width: 82, alignment: .trailing)

                        Button {
                            appState.revealInFinder(file.url)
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

            Divider()

            HStack {
                Text("\(appState.filteredLargeFiles.count) archivos encontrados")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                let selectedBytes = appState.selectedLargeFiles.reduce(Int64(0)) { $0 + $1.sizeBytes }
                Text("Selección: \(ByteFormatting.format(selectedBytes))")
                    .font(.subheadline.bold().monospacedDigit())
                Button("Mover selección a la Papelera") {
                    confirmLargeTrash = true
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .disabled(appState.selectedLargeFiles.isEmpty)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(.bar)
        }
        .task {
            if appState.largeFiles.isEmpty && !appState.isScanningLargeFiles {
                await appState.scanLargeFiles()
            }
        }
    }

    // MARK: - SHA-256 Duplicates

    private var duplicatesPane: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Label(appState.duplicatesRootURL.path, systemImage: "folder")
                    .font(.caption.monospaced())
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(.secondary)

                Spacer()

                Button("Elegir carpeta…") {
                    if let folder = appState.pickFolder(title: "Elegir carpeta para buscar duplicados exactos") {
                        appState.duplicatesRootURL = folder
                        Task { await appState.scanDuplicates() }
                    }
                }
                .buttonStyle(.bordered)

                Button {
                    Task { await appState.scanDuplicates() }
                } label: {
                    Label("Buscar duplicados", systemImage: "doc.on.doc")
                }
                .buttonStyle(.borderedProminent)
                .disabled(appState.isScanningDuplicates)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)

            Divider()

            if appState.isScanningDuplicates {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Comparando tamaños y verificando firmas SHA-256...")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if appState.duplicateGroups.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 36))
                        .foregroundStyle(.green)
                    Text("Sin duplicados exactos (> 512 KB)")
                        .font(.headline)
                    Text("Pulsa «Buscar duplicados» o elige otra carpeta como Descargas, Documentos o Imágenes.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(appState.duplicateGroups) { group in
                        Section {
                            ForEach(group.files) { entry in
                                HStack(spacing: 10) {
                                    Button {
                                        appState.toggleDuplicateFile(entry.id, in: group.id)
                                    } label: {
                                        Image(systemName: entry.isSelectedForRemoval ? "checkmark.square.fill" : "square")
                                            .foregroundStyle(entry.isSelectedForRemoval ? .orange : .secondary)
                                    }
                                    .buttonStyle(.plain)

                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(entry.name)
                                                .lineLimit(1)
                                            if !entry.isSelectedForRemoval {
                                                Text("Se conserva")
                                                    .font(.caption2.weight(.semibold))
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 1)
                                                    .background(Capsule().fill(Color.green.opacity(0.16)))
                                                    .foregroundStyle(.green)
                                            }
                                        }
                                        Text(entry.url.path)
                                            .font(.caption2.monospaced())
                                            .foregroundStyle(.tertiary)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }

                                    Spacer()

                                    Button {
                                        appState.revealInFinder(entry.url)
                                    } label: {
                                        Image(systemName: "magnifyingglass.circle")
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        } header: {
                            HStack {
                                Text("\(group.files.count) copias idénticas · \(ByteFormatting.format(group.fileSizeBytes)) cada una")
                                    .font(.caption.bold())
                                Spacer()
                                Text("SHA-256: \(group.sha256.prefix(12))…")
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                }
                .listStyle(.inset)
            }

            Divider()

            HStack {
                Text("\(appState.duplicateGroups.count) grupos verificados · Al menos 1 copia siempre protegida")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("Recuperable: \(ByteFormatting.format(appState.totalDuplicateReclaimableBytes))")
                    .font(.subheadline.bold().monospacedDigit())
                Button("Mover copias a la Papelera") {
                    confirmDuplicatesTrash = true
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .disabled(appState.totalDuplicateReclaimableBytes == 0)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(.bar)
        }
    }
}
