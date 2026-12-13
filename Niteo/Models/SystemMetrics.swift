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

struct MemoryMetrics: Sendable, Equatable {
    let usedBytes: UInt64
    let totalBytes: UInt64
    let activeBytes: UInt64
    let wiredBytes: UInt64
    let compressedBytes: UInt64

    var freeBytes: UInt64 {
        totalBytes > usedBytes ? totalBytes - usedBytes : 0
    }

    var usagePercent: Double {
        guard totalBytes > 0 else { return 0 }
        return min(100, (Double(usedBytes) / Double(totalBytes)) * 100)
    }

    static let zero = MemoryMetrics(
        usedBytes: 0,
        totalBytes: ProcessInfo.processInfo.physicalMemory,
        activeBytes: 0,
        wiredBytes: 0,
        compressedBytes: 0
    )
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

struct BatteryMetrics: Sendable, Equatable {
    let hasBattery: Bool
    let currentPercent: Int
    let isCharging: Bool
    let isPluggedIn: Bool
    let cycleCount: Int
    let healthPercent: Int?
    let temperatureCelsius: Double?

    static let desktop = BatteryMetrics(
        hasBattery: false,
        currentPercent: 100,
        isCharging: false,
        isPluggedIn: true,
        cycleCount: 0,
        healthPercent: nil,
        temperatureCelsius: nil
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
