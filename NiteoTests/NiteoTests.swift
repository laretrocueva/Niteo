import Foundation
import XCTest
@testable import Niteo

final class NiteoTests: XCTestCase {
    private var tempRoot: URL!
    private var testLocations: ScanLocations!

    override func setUpWithError() throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("NiteoTests-\(UUID().uuidString)", isDirectory: true)
        tempRoot = base

        let caches = base.appendingPathComponent("Caches", isDirectory: true)
        let logs = base.appendingPathComponent("Logs", isDirectory: true)
        let xcode = base.appendingPathComponent("DerivedData", isDirectory: true)
        let homebrew = base.appendingPathComponent("Homebrew", isDirectory: true)
        let devCache = base.appendingPathComponent("npm_cache", isDirectory: true)
        let trash = base.appendingPathComponent("Trash", isDirectory: true)

        for dir in [caches, logs, xcode, homebrew, devCache, trash] {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        testLocations = ScanLocations(
            userCaches: caches,
            userLogs: logs,
            xcodeDerivedData: xcode,
            homebrewCache: homebrew,
            developerCacheDirs: [devCache],
            trash: trash
        )
    }

    override func tearDownWithError() throws {
        if let tempRoot, FileManager.default.fileExists(atPath: tempRoot.path) {
            try FileManager.default.removeItem(at: tempRoot)
        }
    }

    func testScannerFindsCachesAndSkipsProtectedFolders() async throws {
        let safeCacheDir = testLocations.userCaches.appendingPathComponent("com.example.demo", isDirectory: true)
        try FileManager.default.createDirectory(at: safeCacheDir, withIntermediateDirectories: true)
        let data = Data(repeating: 0x41, count: 16_384)
        try data.write(to: safeCacheDir.appendingPathComponent("blob.cache"))

        let protectedDir = testLocations.userCaches.appendingPathComponent("com.apple.bird", isDirectory: true)
        try FileManager.default.createDirectory(at: protectedDir, withIntermediateDirectories: true)
        try data.write(to: protectedDir.appendingPathComponent("sync.db"))

        let scanner = JunkScannerService(locations: testLocations)
        let result = await scanner.scanCategory(.userCaches)

        XCTAssertFalse(result.accessDenied)
        XCTAssertEqual(result.items.count, 1)
        XCTAssertEqual(result.items.first?.name, "com.example.demo")
        XCTAssertGreaterThan(result.items.first?.sizeBytes ?? 0, 0)
    }

    func testScannerFindsDeveloperCaches() async throws {
        let devDir = testLocations.developerCacheDirs[0]
        try Data(repeating: 0x55, count: 8192).write(to: devDir.appendingPathComponent("pkg.tgz"))

        let scanner = JunkScannerService(locations: testLocations)
        let result = await scanner.scanCategory(.developerCaches)

        XCTAssertEqual(result.items.count, 1)
        XCTAssertGreaterThan(result.totalBytes, 0)
    }

    func testSafeCleanerRejectsProtectedPathsOutsideAllowedRoot() {
        let cleaner = SafeCleanerService(locations: testLocations)
        let outsideFile = tempRoot.appendingPathComponent("important.txt")

        XCTAssertThrowsError(try cleaner.validateSafePath(outsideFile, for: .userCaches))
        XCTAssertThrowsError(try cleaner.validateSafePath(testLocations.userCaches, for: .userCaches))
    }

    func testSafeCleanerRemovesAllowedItem() async throws {
        let logFile = testLocations.userLogs.appendingPathComponent("demo.log")
        try Data(repeating: 0x42, count: 4096).write(to: logFile)

        let scanner = JunkScannerService(locations: testLocations)
        let scanResult = await scanner.scanCategory(.userLogs)
        XCTAssertEqual(scanResult.items.count, 1)

        let cleaner = SafeCleanerService(locations: testLocations)
        let report = await cleaner.clean(items: scanResult.items, moveNonTrashItemsToTrash: false)

        XCTAssertEqual(report.cleanedCount, 1)
        XCTAssertEqual(report.failures.count, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: logFile.path))
    }

    func testAppUninstallerDetectsMockAppAndResiduals() async throws {
        let appsDir = tempRoot.appendingPathComponent("Applications", isDirectory: true)
        let libDir = tempRoot.appendingPathComponent("MockLibrary", isDirectory: true)
        let mockApp = appsDir.appendingPathComponent("SampleEditor.app", isDirectory: true)
        let contentsDir = mockApp.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contentsDir, withIntermediateDirectories: true)

        let plist: [String: Any] = [
            "CFBundleDisplayName": "SampleEditor",
            "CFBundleIdentifier": "com.example.sampleeditor",
            "CFBundleShortVersionString": "2.4.1"
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try plistData.write(to: contentsDir.appendingPathComponent("Info.plist"))

        let residualCache = libDir.appendingPathComponent("Caches/com.example.sampleeditor", isDirectory: true)
        let residualPrefsDir = libDir.appendingPathComponent("Preferences", isDirectory: true)
        try FileManager.default.createDirectory(at: residualCache, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: residualPrefsDir, withIntermediateDirectories: true)
        try Data(repeating: 0x11, count: 8192).write(to: residualCache.appendingPathComponent("cache.bin"))
        try Data(repeating: 0x22, count: 2048).write(to: residualPrefsDir.appendingPathComponent("com.example.sampleeditor.plist"))

        let service = AppUninstallerService(applicationDirectories: [appsDir], userLibraryURL: libDir)
        let apps = await service.scanInstalledApps()

        XCTAssertEqual(apps.count, 1)
        XCTAssertEqual(apps.first?.name, "SampleEditor")
        XCTAssertEqual(apps.first?.bundleIdentifier, "com.example.sampleeditor")
        XCTAssertEqual(apps.first?.residuals.count, 2)
    }

    func testSpaceLensAndLargeFilesDetection() async throws {
        let workspace = tempRoot.appendingPathComponent("UserDocs", isDirectory: true)
        let bigDir = workspace.appendingPathComponent("Videos", isDirectory: true)
        try FileManager.default.createDirectory(at: bigDir, withIntermediateDirectories: true)

        let bigFile = bigDir.appendingPathComponent("clip.mp4")
        let smallFile = workspace.appendingPathComponent("notes.txt")
        try Data(repeating: 0x7A, count: 120_000).write(to: bigFile)
        try Data(repeating: 0x7B, count: 500).write(to: smallFile)

        let service = SpaceLensService()
        let breakdown = await service.scanDirectoryBreakdown(at: workspace)
        XCTAssertEqual(breakdown.first?.name, "Videos")

        let large = await service.scanLargeFiles(in: [workspace], minimumSizeBytes: 50_000)
        XCTAssertEqual(large.count, 1)
        XCTAssertEqual(large.first?.name, "clip.mp4")
        XCTAssertEqual(large.first?.typeCategory, .video)
    }

    func testDuplicateFinderMatchesExactSHA256AndPreservesOriginal() async throws {
        let dupDir = tempRoot.appendingPathComponent("Duplicates", isDirectory: true)
        try FileManager.default.createDirectory(at: dupDir, withIntermediateDirectories: true)

        let payloadA = Data((0..<12_000).map { UInt8($0 % 251) })
        var payloadB = payloadA
        payloadB[6000] ^= 0xFF // Same size, different middle byte!

        try payloadA.write(to: dupDir.appendingPathComponent("photo_original.jpg"))
        try payloadA.write(to: dupDir.appendingPathComponent("photo_copy.jpg"))
        try payloadB.write(to: dupDir.appendingPathComponent("photo_different.jpg"))

        let finder = DuplicateFinderService()
        let groups = await finder.findDuplicates(in: [dupDir], minimumSizeBytes: 1000)

        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups.first?.files.count, 2)
        // Exactly 1 copy unselected (preserved original) and 1 copy selected for removal
        let selectedCount = groups.first?.files.filter(\.isSelectedForRemoval).count ?? 0
        XCTAssertEqual(selectedCount, 1)
    }

    func testSecurityAuditAndHealthReport() async {
        let security = SecurityAuditService()
        let audit = await security.runFullAudit()
        XCTAssertEqual(audit.checks.count, 5)

        let monitor = SystemMonitorService()
        let snapshot = await monitor.captureSnapshot(includeProcesses: false)
        XCTAssertGreaterThan(snapshot.memory.totalBytes, 0)
        XCTAssertGreaterThan(snapshot.cpu.coreCount, 0)
        XCTAssertGreaterThan(snapshot.disk.totalBytes, 0)

        let markdown = MaintenanceService.generateHealthReportMarkdown(
            snapshot: snapshot,
            security: audit,
            totalReclaimableBytes: 50_000_000
        )
        XCTAssertTrue(markdown.contains("Informe de Salud de macOS"))
        XCTAssertTrue(markdown.contains("Auditoría de Seguridad"))
    }

    func testByteFormattingHandlesZeroMegabytesAndSpeed() {
        XCTAssertFalse(ByteFormatting.format(Int64(0)).isEmpty)
        XCTAssertTrue(ByteFormatting.format(Int64(5 * 1_000_000)).contains("MB"))
        XCTAssertTrue(ByteFormatting.formatSpeed(2_500_000).hasSuffix("/s"))
    }

    func testBatteryPlistParsingComputesRealHealthPercent() throws {
        let samplePlist: [[String: Any]] = [[
            "BatteryInstalled": true,
            "CurrentCapacity": 42,
            "CycleCount": 14,
            "DesignCycleCount9C": 1000,
            "ExternalConnected": false,
            "IsCharging": false,
            "Voltage": 11425,
            "InstantAmperage": -543,
            "TimeRemaining": 269,
            "BatteryData": [
                "DesignCapacity": 4629,
                "AppleRawMaxCapacity": 4546,
                "NominalChargeCapacity": 4673,
                "AppleRawCurrentCapacity": 1844
            ]
        ]]
        let data = try PropertyListSerialization.data(fromPropertyList: samplePlist, format: .xml, options: 0)
        let metrics = SystemMonitorService.parseBatteryPlistData(data)

        XCTAssertTrue(metrics.hasBattery)
        XCTAssertEqual(metrics.currentPercent, 42)
        XCTAssertEqual(metrics.cycleCount, 14)
        XCTAssertEqual(metrics.designCycleCount, 1000)
        XCTAssertEqual(metrics.rawMaxCapacityMAh, 4546)
        XCTAssertEqual(metrics.designCapacityMAh, 4629)
        XCTAssertEqual(metrics.macOSHealthPercent, 100)
        XCTAssertEqual(metrics.realHealthPercent ?? 0, 98.2069, accuracy: 0.05)
        XCTAssertEqual(metrics.condition, .optimal)
        XCTAssertEqual(metrics.formattedTimeRemaining, "4h 29m")
    }

    func testMemoryMetricsPressureAndReclaimableEstimate() {
        let lowPressure = MemoryMetrics(
            usedBytes: 8_000_000_000,
            totalBytes: 16_000_000_000,
            activeBytes: 4_000_000_000,
            wiredBytes: 2_000_000_000,
            compressedBytes: 2_000_000_000,
            inactiveBytes: 3_000_000_000,
            purgeableBytes: 500_000_000
        )
        XCTAssertEqual(lowPressure.pressureLevel, .normal)
        XCTAssertEqual(lowPressure.reclaimableBytes, 3_500_000_000)

        let highPressure = MemoryMetrics(
            usedBytes: 14_500_000_000,
            totalBytes: 16_000_000_000,
            activeBytes: 7_000_000_000,
            wiredBytes: 3_500_000_000,
            compressedBytes: 4_000_000_000,
            inactiveBytes: 800_000_000,
            purgeableBytes: 200_000_000
        )
        XCTAssertEqual(highPressure.pressureLevel, .high)
    }

    func testMemoryOptimizerAggregatesHelperProcessMemory() {
        let psSample = """
         101 200000 /Applications/Browser.app/Contents/MacOS/Browser
         102 500000 /Applications/Browser.app/Contents/Frameworks/Helper.app/Contents/MacOS/Helper
         205 150000 /Applications/NotesApp.app/Contents/MacOS/NotesApp
        """
        let parsed = MemoryOptimizerService.parseProcessMemoryLines(psSample)
        XCTAssertEqual(parsed.count, 3)

        let apps = MemoryOptimizerService.aggregateAppMemory(
            guiApps: [
                (pid: 101, name: "Browser", bundleID: "com.example.browser", bundleURL: URL(fileURLWithPath: "/Applications/Browser.app")),
                (pid: 205, name: "NotesApp", bundleID: "com.example.notes", bundleURL: URL(fileURLWithPath: "/Applications/NotesApp.app"))
            ],
            processes: parsed
        )

        XCTAssertEqual(apps.count, 2)
        XCTAssertEqual(apps.first?.name, "Browser")
        XCTAssertEqual(apps.first?.memoryBytes, (200_000 + 500_000) * 1024)
        XCTAssertEqual(apps.last?.memoryBytes, 150_000 * 1024)
    }
}
