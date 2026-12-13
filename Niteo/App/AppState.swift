import AppKit
import Foundation
import Observation
import UniformTypeIdentifiers

@MainActor
@Observable
final class AppState {
    var selectedSection: NavigationSection = .smartScan
    var selectedCleanupCategory: CleanupCategoryKind = .userCaches

    // MARK: - Junk Scan & Clean
    var categoryResults: [CleanupCategoryResult] = CleanupCategoryKind.allCases.map {
        CleanupCategoryResult(kind: $0, items: [], accessDenied: false)
    }
    var isScanning: Bool = false
    var scanningCategory: CleanupCategoryKind?
    var hasCompletedScan: Bool = false
    var isCleaning: Bool = false
    var moveNonTrashToTrash: Bool = true
    var lastCleanReport: CleanReport?
    var showCleanConfirmation: Bool = false

    // MARK: - App Uninstaller
    var installedApps: [InstalledAppInfo] = []
    var selectedAppID: UUID?
    var isScanningApps: Bool = false
    var isUninstallingApp: Bool = false
    var lastUninstallReport: UninstallReport?

    // MARK: - Space Lens, Large Files & Duplicates
    var spaceLensRootURL: URL = FileManager.default.homeDirectoryForCurrentUser
    var spaceLensStack: [URL] = []
    var spaceLensEntries: [SpaceLensEntry] = []
    var isScanningSpaceLens: Bool = false

    var largeFiles: [LargeFileItem] = []
    var largeFileThreshold: LargeFileSizeThreshold = .mb50
    var largeFileTypeFilter: LargeFileTypeFilter = .all
    var largeFilesRootURL: URL?
    var isScanningLargeFiles: Bool = false

    var duplicateGroups: [DuplicateGroup] = []
    var duplicatesRootURL: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads", isDirectory: true)
    var isScanningDuplicates: Bool = false
    var spaceCleanBanner: String?

    // MARK: - Security Audit
    var securityAudit: SecurityAuditSnapshot?
    var isRunningSecurityAudit: Bool = false
    var appSignatures: [AppSignatureResult] = []
    var isScanningSignatures: Bool = false
    var securityFeedback: String?

    // MARK: - Maintenance
    var runningMaintenanceTask: MaintenanceTaskKind?
    var maintenanceResults: [MaintenanceTaskKind: MaintenanceTaskResult] = [:]

    // MARK: - Live System Monitor & Memory Optimizer
    var systemSnapshot: SystemSnapshot = .initial
    var cpuHistory: [Double] = []
    var memoryHistory: [Double] = []
    var runningUserApps: [RunningUserApp] = []
    var isPurgingMemory: Bool = false
    var lastMemoryPurgeResult: MemoryPurgeResult?

    // MARK: - Services
    private let scanner: JunkScannerService
    private let cleaner: SafeCleanerService
    private let uninstaller: AppUninstallerService
    private let spaceLens: SpaceLensService
    private let duplicateFinder: DuplicateFinderService
    private let securityService: SecurityAuditService
    private let maintenanceService: MaintenanceService
    private let memoryOptimizer: MemoryOptimizerService
    private let monitor: SystemMonitorService
    private var monitorTask: Task<Void, Never>?

    init(
        scanner: JunkScannerService = JunkScannerService(),
        cleaner: SafeCleanerService = SafeCleanerService(),
        uninstaller: AppUninstallerService = AppUninstallerService(),
        spaceLens: SpaceLensService = SpaceLensService(),
        duplicateFinder: DuplicateFinderService = DuplicateFinderService(),
        securityService: SecurityAuditService = SecurityAuditService(),
        maintenanceService: MaintenanceService = MaintenanceService(),
        memoryOptimizer: MemoryOptimizerService = MemoryOptimizerService(),
        monitor: SystemMonitorService = SystemMonitorService()
    ) {
        self.scanner = scanner
        self.cleaner = cleaner
        self.uninstaller = uninstaller
        self.spaceLens = spaceLens
        self.duplicateFinder = duplicateFinder
        self.securityService = securityService
        self.maintenanceService = maintenanceService
        self.memoryOptimizer = memoryOptimizer
        self.monitor = monitor
        startMonitoring()
    }

    // MARK: - Computed Summaries

    var totalScannedBytes: Int64 {
        categoryResults.reduce(0) { $0 + $1.totalBytes }
    }

    var totalSelectedBytes: Int64 {
        categoryResults.reduce(0) { $0 + $1.selectedBytes }
    }

    var totalSelectedCount: Int {
        categoryResults.reduce(0) { $0 + $1.selectedCount }
    }

    var totalItemCount: Int {
        categoryResults.reduce(0) { $0 + $1.items.count }
    }

    var selectedItems: [CleanupItem] {
        categoryResults.flatMap { $0.items.filter(\.isSelected) }
    }

    var selectedApp: InstalledAppInfo? {
        guard let selectedAppID else { return installedApps.first }
        return installedApps.first(where: { $0.id == selectedAppID }) ?? installedApps.first
    }

    var filteredLargeFiles: [LargeFileItem] {
        if largeFileTypeFilter == .all { return largeFiles }
        return largeFiles.filter { $0.typeCategory == largeFileTypeFilter }
    }

    var selectedLargeFiles: [LargeFileItem] {
        largeFiles.filter(\.isSelected)
    }

    var totalDuplicateReclaimableBytes: Int64 {
        duplicateGroups.reduce(0) { $0 + $1.reclaimableBytes }
    }

    func result(for kind: CleanupCategoryKind) -> CleanupCategoryResult {
        categoryResults.first(where: { $0.kind == kind })
            ?? CleanupCategoryResult(kind: kind, items: [], accessDenied: false)
    }

    // MARK: - Live Monitoring

    func startMonitoring() {
        guard monitorTask == nil else { return }
        monitorTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                let includeProcesses = self.selectedSection == .monitor
                let snapshot = await self.monitor.captureSnapshot(includeProcesses: includeProcesses)
                self.systemSnapshot = snapshot
                self.cpuHistory.append(snapshot.cpu.usagePercent)
                if self.cpuHistory.count > 36 {
                    self.cpuHistory.removeFirst()
                }
                self.memoryHistory.append(snapshot.memory.usagePercent)
                if self.memoryHistory.count > 36 {
                    self.memoryHistory.removeFirst()
                }
                if includeProcesses {
                    self.runningUserApps = await self.memoryOptimizer.listRunningAppsByMemory()
                }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    func purgeInactiveMemory() async {
        guard !isPurgingMemory else { return }
        isPurgingMemory = true
        let result = await memoryOptimizer.purgeInactiveMemory(using: monitor)
        lastMemoryPurgeResult = result
        systemSnapshot = await monitor.captureSnapshot(includeProcesses: selectedSection == .monitor)
        if selectedSection == .monitor {
            runningUserApps = await memoryOptimizer.listRunningAppsByMemory()
        }
        isPurgingMemory = false
    }

    func refreshRunningApps() async {
        runningUserApps = await memoryOptimizer.listRunningAppsByMemory()
    }

    func quitUserApp(_ app: RunningUserApp) {
        NSRunningApplication(processIdentifier: app.id)?.terminate()
        Task {
            try? await Task.sleep(for: .milliseconds(750))
            self.runningUserApps = await self.memoryOptimizer.listRunningAppsByMemory()
            self.systemSnapshot = await self.monitor.captureSnapshot(includeProcesses: true)
        }
    }

    // MARK: - Smart Scan & Junk Cleanup

    func runSmartScan() async {
        guard !isScanning && !isCleaning else { return }
        isScanning = true
        lastCleanReport = nil
        scanningCategory = CleanupCategoryKind.allCases.first

        async let junkTask = scanner.scanAll { [weak self] kind in
            Task { @MainActor [weak self] in
                self?.scanningCategory = kind
            }
        }
        async let securityTask = securityService.runFullAudit()

        let (results, audit) = await (junkTask, securityTask)

        categoryResults = results
        securityAudit = audit
        hasCompletedScan = true
        isScanning = false
        scanningCategory = nil

        if let firstWithItems = results.first(where: { !$0.items.isEmpty }) {
            selectedCleanupCategory = firstWithItems.kind
        }
    }

    func cleanSelected() async {
        let itemsToClean = selectedItems
        guard !itemsToClean.isEmpty, !isCleaning else { return }

        isCleaning = true
        let report = await cleaner.clean(
            items: itemsToClean,
            moveNonTrashItemsToTrash: moveNonTrashToTrash
        )
        lastCleanReport = report
        isCleaning = false

        isScanning = true
        let refreshed = await scanner.scanAll()
        categoryResults = refreshed
        hasCompletedScan = true
        isScanning = false
        scanningCategory = nil
    }

    func toggleItem(_ itemID: UUID, in kind: CleanupCategoryKind) {
        guard let catIndex = categoryResults.firstIndex(where: { $0.kind == kind }),
              let itemIndex = categoryResults[catIndex].items.firstIndex(where: { $0.id == itemID }) else {
            return
        }
        categoryResults[catIndex].items[itemIndex].isSelected.toggle()
    }

    func toggleCategory(_ kind: CleanupCategoryKind) {
        guard let catIndex = categoryResults.firstIndex(where: { $0.kind == kind }) else { return }
        let shouldSelect = !categoryResults[catIndex].allSelected
        for idx in categoryResults[catIndex].items.indices {
            categoryResults[catIndex].items[idx].isSelected = shouldSelect
        }
    }

    // MARK: - App Uninstaller

    func scanInstalledApps() async {
        guard !isScanningApps else { return }
        isScanningApps = true
        let apps = await uninstaller.scanInstalledApps()
        installedApps = apps
        if selectedAppID == nil || !apps.contains(where: { $0.id == selectedAppID }) {
            selectedAppID = apps.first?.id
        }
        isScanningApps = false
    }

    func toggleResidual(_ residualID: UUID, for appID: UUID) {
        guard let appIdx = installedApps.firstIndex(where: { $0.id == appID }),
              let resIdx = installedApps[appIdx].residuals.firstIndex(where: { $0.id == residualID }) else {
            return
        }
        installedApps[appIdx].residuals[resIdx].isSelected.toggle()
    }

    func quitRunningApp(bundleIdentifier: String) {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
        for app in running {
            app.terminate()
        }
        Task {
            try? await Task.sleep(for: .milliseconds(800))
            await scanInstalledApps()
        }
    }

    func uninstallSelectedApp(includeAppBundle: Bool = true) async {
        guard let app = selectedApp, !isUninstallingApp else { return }
        isUninstallingApp = true
        let report = await uninstaller.uninstall(app: app, includeAppBundle: includeAppBundle)
        lastUninstallReport = report
        isUninstallingApp = false
        await scanInstalledApps()
    }

    // MARK: - Space Lens, Large Files & Duplicates

    func loadSpaceLens(at url: URL, pushHistory: Bool = false) async {
        isScanningSpaceLens = true
        if pushHistory {
            spaceLensStack.append(spaceLensRootURL)
        }
        spaceLensRootURL = url
        spaceLensEntries = await spaceLens.scanDirectoryBreakdown(at: url)
        isScanningSpaceLens = false
    }

    func navigateSpaceLensUp() async {
        if let previous = spaceLensStack.popLast() {
            await loadSpaceLens(at: previous, pushHistory: false)
        } else {
            let parent = spaceLensRootURL.deletingLastPathComponent()
            if parent.path != spaceLensRootURL.path {
                await loadSpaceLens(at: parent, pushHistory: false)
            }
        }
    }

    func scanLargeFiles() async {
        guard !isScanningLargeFiles else { return }
        isScanningLargeFiles = true
        let roots = largeFilesRootURL.map { [$0] } ?? SpaceLensService.defaultUserFolders
        largeFiles = await spaceLens.scanLargeFiles(in: roots, minimumSizeBytes: largeFileThreshold.rawValue)
        isScanningLargeFiles = false
    }

    func toggleLargeFile(_ id: UUID) {
        guard let idx = largeFiles.firstIndex(where: { $0.id == id }) else { return }
        largeFiles[idx].isSelected.toggle()
    }

    func trashSelectedLargeFiles() async {
        let urls = selectedLargeFiles.map(\.url)
        guard !urls.isEmpty else { return }
        let report = await spaceLens.moveFilesToTrash(urls)
        spaceCleanBanner = "Se movieron \(report.cleanedCount) archivos a la Papelera (\(ByteFormatting.format(report.freedBytes)))."
        await scanLargeFiles()
    }

    func scanDuplicates() async {
        guard !isScanningDuplicates else { return }
        isScanningDuplicates = true
        duplicateGroups = await duplicateFinder.findDuplicates(in: [duplicatesRootURL], minimumSizeBytes: 512_000)
        isScanningDuplicates = false
    }

    func toggleDuplicateFile(_ fileID: UUID, in groupID: UUID) {
        guard let gIdx = duplicateGroups.firstIndex(where: { $0.id == groupID }),
              let fIdx = duplicateGroups[gIdx].files.firstIndex(where: { $0.id == fileID }) else {
            return
        }
        let currentlySelected = duplicateGroups[gIdx].files[fIdx].isSelectedForRemoval
        if !currentlySelected {
            // Never allow selecting every single copy — always protect at least 1 original!
            let selectedCount = duplicateGroups[gIdx].files.filter(\.isSelectedForRemoval).count
            guard selectedCount < duplicateGroups[gIdx].maxSafeRemovableCount else { return }
        }
        duplicateGroups[gIdx].files[fIdx].isSelectedForRemoval.toggle()
    }

    func trashSelectedDuplicates() async {
        let urls = duplicateGroups.flatMap { group in
            let safeSelected = group.files.filter(\.isSelectedForRemoval)
            // Extra safety guard: never delete all copies in any group
            let capped = safeSelected.prefix(group.maxSafeRemovableCount)
            return capped.map(\.url)
        }
        guard !urls.isEmpty else { return }
        let report = await spaceLens.moveFilesToTrash(urls)
        spaceCleanBanner = "Duplicados movidos a la Papelera: \(report.cleanedCount) copias (\(ByteFormatting.format(report.freedBytes)))."
        await scanDuplicates()
    }

    func pickFolder(title: String) -> URL? {
        let panel = NSOpenPanel()
        panel.title = title
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        return panel.runModal() == .OK ? panel.url : nil
    }

    // MARK: - Security Audit

    func runSecurityAudit() async {
        guard !isRunningSecurityAudit else { return }
        isRunningSecurityAudit = true
        securityAudit = await securityService.runFullAudit()
        isRunningSecurityAudit = false
    }

    func scanAppSignatures() async {
        guard !isScanningSignatures else { return }
        isScanningSignatures = true
        appSignatures = await securityService.scanAppSignatures()
        isScanningSignatures = false
    }

    func removeUserLaunchAgent(_ item: LaunchItemInfo) async {
        let result = await securityService.removeUserLaunchAgent(item)
        switch result {
        case .success:
            securityFeedback = "Agente «\(item.label)» desactivado y movido a la Papelera."
            await runSecurityAudit()
        case .failure(let error):
            securityFeedback = "No se pudo eliminar «\(item.label)»: \(error.localizedDescription)"
        }
    }

    // MARK: - Maintenance & Export

    func runMaintenanceTask(_ kind: MaintenanceTaskKind) async {
        guard runningMaintenanceTask == nil else { return }
        runningMaintenanceTask = kind
        let result = await maintenanceService.runTask(kind)
        maintenanceResults[kind] = result
        runningMaintenanceTask = nil
    }

    func exportHealthReport() {
        let markdown = MaintenanceService.generateHealthReportMarkdown(
            snapshot: systemSnapshot,
            security: securityAudit,
            totalReclaimableBytes: totalScannedBytes
        )
        let panel = NSSavePanel()
        panel.title = "Exportar informe de salud de Niteo"
        panel.nameFieldStringValue = "Niteo-Informe-Salud.md"
        panel.allowedContentTypes = [.plainText]
        if panel.runModal() == .OK, let destination = panel.url {
            try? markdown.write(to: destination, atomically: true, encoding: .utf8)
        }
    }

    // MARK: - System Utilities

    func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func openItem(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    func openSecuritySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security") {
            NSWorkspace.shared.open(url)
        }
    }

    func openActivityMonitor() {
        let url = URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app")
        NSWorkspace.shared.open(url)
    }
}
