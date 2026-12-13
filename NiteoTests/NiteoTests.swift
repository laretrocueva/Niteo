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
        let trash = base.appendingPathComponent("Trash", isDirectory: true)

        for dir in [caches, logs, xcode, homebrew, trash] {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        testLocations = ScanLocations(
            userCaches: caches,
            userLogs: logs,
            xcodeDerivedData: xcode,
            homebrewCache: homebrew,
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

        // Protected cache folder must be ignored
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

    func testSystemMonitorReturnsValidMetrics() async {
        let monitor = SystemMonitorService()
        let snapshot = await monitor.captureSnapshot()

        XCTAssertGreaterThan(snapshot.memory.totalBytes, 0)
        XCTAssertGreaterThan(snapshot.cpu.coreCount, 0)
        XCTAssertGreaterThan(snapshot.disk.totalBytes, 0)
        XCTAssertGreaterThanOrEqual(snapshot.cpu.usagePercent, 0)
        XCTAssertLessThanOrEqual(snapshot.cpu.usagePercent, 100)
    }

    func testByteFormattingHandlesZeroAndMegabytes() {
        XCTAssertFalse(ByteFormatting.format(Int64(0)).isEmpty)
        XCTAssertTrue(ByteFormatting.format(Int64(5 * 1_000_000)).contains("MB"))
    }
}
