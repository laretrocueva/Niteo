import Foundation

struct CPUMetrics: Sendable, Equatable {
    let usagePercent: Double
    let userPercent: Double
    let systemPercent: Double
    let idlePercent: Double
    let coreCount: Int

    static let zero = CPUMetrics(
        usagePercent: 0,
        userPercent: 0,
        systemPercent: 0,
        idlePercent: 100,
        coreCount: ProcessInfo.processInfo.processorCount
    )
}

enum MemoryPressureLevel: String, Sendable, Equatable {
    case normal = "Normal"
    case elevated = "Moderada"
    case high = "Alta"
}

struct MemoryMetrics: Sendable, Equatable {
    let usedBytes: UInt64
    let totalBytes: UInt64
    let activeBytes: UInt64
    let wiredBytes: UInt64
    let compressedBytes: UInt64
    let inactiveBytes: UInt64
    let purgeableBytes: UInt64

    var freeBytes: UInt64 {
        totalBytes > usedBytes ? totalBytes - usedBytes : 0
    }

    var reclaimableBytes: UInt64 {
        inactiveBytes &+ purgeableBytes
    }

    var usagePercent: Double {
        guard totalBytes > 0 else { return 0 }
        return min(100, (Double(usedBytes) / Double(totalBytes)) * 100)
    }

    var pressureLevel: MemoryPressureLevel {
        if usagePercent >= 85 { return .high }
        if usagePercent >= 70 { return .elevated }
        return .normal
    }

    static let zero = MemoryMetrics(
        usedBytes: 0,
        totalBytes: ProcessInfo.processInfo.physicalMemory,
        activeBytes: 0,
        wiredBytes: 0,
        compressedBytes: 0,
        inactiveBytes: 0,
        purgeableBytes: 0
    )
}

struct RunningUserApp: Identifiable, Sendable, Equatable {
    let id: Int32
    let name: String
    let bundleIdentifier: String?
    let bundleURL: URL?
    let memoryBytes: Int64
}

struct MemoryPurgeResult: Sendable, Equatable {
    let succeeded: Bool
    let wasCancelled: Bool
    let freedBytes: Int64
    let beforeReclaimableBytes: UInt64
    let afterReclaimableBytes: UInt64
    let message: String
    let timestamp: Date

    init(
        succeeded: Bool,
        wasCancelled: Bool = false,
        freedBytes: Int64,
        beforeReclaimableBytes: UInt64,
        afterReclaimableBytes: UInt64,
        message: String,
        timestamp: Date = Date()
    ) {
        self.succeeded = succeeded
        self.wasCancelled = wasCancelled
        self.freedBytes = freedBytes
        self.beforeReclaimableBytes = beforeReclaimableBytes
        self.afterReclaimableBytes = afterReclaimableBytes
        self.message = message
        self.timestamp = timestamp
    }
}

struct DiskMetrics: Sendable, Equatable {
    let volumeName: String
    let totalBytes: Int64
    let availableBytes: Int64

    var usedBytes: Int64 {
        max(0, totalBytes - availableBytes)
    }

    var usagePercent: Double {
        guard totalBytes > 0 else { return 0 }
        return min(100, (Double(usedBytes) / Double(totalBytes)) * 100)
    }

    static let zero = DiskMetrics(volumeName: "Macintosh HD", totalBytes: 0, availableBytes: 0)
}

struct NetworkMetrics: Sendable, Equatable {
    let bytesInPerSec: Double
    let bytesOutPerSec: Double

    static let zero = NetworkMetrics(bytesInPerSec: 0, bytesOutPerSec: 0)
}

enum BatteryCondition: String, Sendable, Equatable {
    case optimal = "Óptima"
    case good = "Buena"
    case degraded = "Desgastada"
    case serviceRecommended = "Mantenimiento recomendado"
}

struct BatteryMetrics: Sendable, Equatable {
    let hasBattery: Bool
    let currentPercent: Int
    let isCharging: Bool
    let isPluggedIn: Bool
    let cycleCount: Int
    let designCycleCount: Int
    let designCapacityMAh: Int?
    let rawMaxCapacityMAh: Int?
    let nominalCapacityMAh: Int?
    let currentCapacityMAh: Int?
    let voltageVolts: Double?
    let powerWatts: Double?
    let timeRemainingMinutes: Int?
    let temperatureCelsius: Double?
    let permanentFailure: Bool

    /// Real measured battery health based on AppleRawMaxCapacity / DesignCapacity.
    var realHealthPercent: Double? {
        guard let maxCap = rawMaxCapacityMAh, let design = designCapacityMAh, design > 0 else {
            return nil
        }
        return min(105.0, max(0.0, (Double(maxCap) / Double(design)) * 100.0))
    }

    /// macOS System Settings style health based on NominalChargeCapacity / DesignCapacity (clamped at 100%).
    var macOSHealthPercent: Int? {
        let cap = nominalCapacityMAh ?? rawMaxCapacityMAh
        guard let cap, let design = designCapacityMAh, design > 0 else { return nil }
        return min(100, max(0, Int((Double(cap) / Double(design) * 100.0).rounded())))
    }

    var cycleUsagePercent: Double {
        guard designCycleCount > 0 else { return 0 }
        return min(100, (Double(cycleCount) / Double(designCycleCount)) * 100.0)
    }

    var condition: BatteryCondition {
        if permanentFailure { return .serviceRecommended }
        let health = realHealthPercent ?? Double(macOSHealthPercent ?? 100)
        if health < 75 || cycleCount > designCycleCount { return .serviceRecommended }
        if health < 80 { return .degraded }
        if health < 90 { return .good }
        return .optimal
    }

    var formattedTimeRemaining: String? {
        guard let mins = timeRemainingMinutes, mins > 0, mins < 60 * 48 else { return nil }
        let hours = mins / 60
        let rem = mins % 60
        return hours > 0 ? "\(hours)h \(rem)m" : "\(rem)m"
    }

    static let desktop = BatteryMetrics(
        hasBattery: false,
        currentPercent: 100,
        isCharging: false,
        isPluggedIn: true,
        cycleCount: 0,
        designCycleCount: 1000,
        designCapacityMAh: nil,
        rawMaxCapacityMAh: nil,
        nominalCapacityMAh: nil,
        currentCapacityMAh: nil,
        voltageVolts: nil,
        powerWatts: nil,
        timeRemainingMinutes: nil,
        temperatureCelsius: nil,
        permanentFailure: false
    )
}

struct ProcessSample: Identifiable, Sendable, Equatable {
    let id: Int32
    let name: String
    let cpuPercent: Double
    let memoryBytes: Int64
}

struct SystemSnapshot: Sendable, Equatable {
    let timestamp: Date
    let cpu: CPUMetrics
    let memory: MemoryMetrics
    let disk: DiskMetrics
    let network: NetworkMetrics
    let battery: BatteryMetrics
    let topCPUProcesses: [ProcessSample]
    let topMemoryProcesses: [ProcessSample]
    let uptimeSeconds: TimeInterval
    let macOSVersion: String
    let architecture: String

    var formattedUptime: String {
        let totalMinutes = Int(uptimeSeconds) / 60
        let days = totalMinutes / (60 * 24)
        let hours = (totalMinutes % (60 * 24)) / 60
        let minutes = totalMinutes % 60
        if days > 0 {
            return "\(days)d \(hours)h \(minutes)m"
        } else if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else {
            return "\(minutes)m"
        }
    }

    static let initial = SystemSnapshot(
        timestamp: Date(),
        cpu: .zero,
        memory: .zero,
        disk: .zero,
        network: .zero,
        battery: .desktop,
        topCPUProcesses: [],
        topMemoryProcesses: [],
        uptimeSeconds: ProcessInfo.processInfo.systemUptime,
        macOSVersion: ProcessInfo.processInfo.operatingSystemVersionString,
        architecture: currentArchitecture()
    )

    static func currentArchitecture() -> String {
        #if arch(arm64)
        return "Apple Silicon (arm64)"
        #elseif arch(x86_64)
        return "Intel (x86_64)"
        #else
        return "macOS"
        #endif
    }
}
