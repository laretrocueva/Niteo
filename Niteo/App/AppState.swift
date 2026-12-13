import AppKit
import Foundation
import Observation

@MainActor
@Observable
final class AppState {
    var selectedSection: NavigationSection = .smartScan
    var selectedCleanupCategory: CleanupCategoryKind = .userCaches

    // Scan & Clean state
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

    // Live System Monitor state
    var systemSnapshot: SystemSnapshot = .initial
    var cpuHistory: [Double] = []
    var memoryHistory: [Double] = []

    private let scanner: JunkScannerService
    private let cleaner: SafeCleanerService
    private let monitor: SystemMonitorService
    private var monitorTask: Task<Void, Never>?

    init(
        scanner: JunkScannerService = JunkScannerService(),
        cleaner: SafeCleanerService = SafeCleanerService(),
        monitor: SystemMonitorService = SystemMonitorService()
    ) {
        self.scanner = scanner
        self.cleaner = cleaner
        self.monitor = monitor
        startMonitoring()
    }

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

    var hasAnyAccessDenied: Bool {
        categoryResults.contains(where: \.accessDenied)
    }

    func result(for kind: CleanupCategoryKind) -> CleanupCategoryResult {
        categoryResults.first(where: { $0.kind == kind })
            ?? CleanupCategoryResult(kind: kind, items: [], accessDenied: false)
    }

    func startMonitoring() {
        guard monitorTask == nil else { return }
        monitorTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                let snapshot = await self.monitor.captureSnapshot()
                self.systemSnapshot = snapshot
                self.cpuHistory.append(snapshot.cpu.usagePercent)
                if self.cpuHistory.count > 36 {
                    self.cpuHistory.removeFirst()
                }
                self.memoryHistory.append(snapshot.memory.usagePercent)
                if self.memoryHistory.count > 36 {
                    self.memoryHistory.removeFirst()
                }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    func runSmartScan() async {
        guard !isScanning && !isCleaning else { return }
        isScanning = true
        lastCleanReport = nil
        scanningCategory = CleanupCategoryKind.allCases.first

        let results = await scanner.scanAll { [weak self] kind in
            Task { @MainActor [weak self] in
                self?.scanningCategory = kind
            }
        }

        categoryResults = results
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

        // Refresh scan results so freed items disappear immediately
        await refreshAfterClean()
    }

    private func refreshAfterClean() async {
        isScanning = true
        let results = await scanner.scanAll()
        categoryResults = results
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

    func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }
}
