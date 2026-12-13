import Darwin
import Foundation

actor SystemMonitorService {
    private var previousCPUTicks: (user: UInt64, system: UInt64, idle: UInt64, nice: UInt64)?

    func captureSnapshot() -> SystemSnapshot {
        let cpu = readCPUMetrics()
        let memory = readMemoryMetrics()
        let disk = readDiskMetrics()
        return SystemSnapshot(
            timestamp: Date(),
            cpu: cpu,
            memory: memory,
            disk: disk,
            uptimeSeconds: ProcessInfo.processInfo.systemUptime,
            macOSVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            architecture: SystemSnapshot.currentArchitecture()
        )
    }

    private func readCPUMetrics() -> CPUMetrics {
        var cpuCount: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0

        let result = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &cpuCount,
            &cpuInfo,
            &numCPUInfo
        )

        guard result == KERN_SUCCESS, let cpuInfo else {
            return .zero
        }

        defer {
            let size = vm_size_t(numCPUInfo) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: cpuInfo), size)
        }

        var totalUser: UInt64 = 0
        var totalSystem: UInt64 = 0
        var totalIdle: UInt64 = 0
        var totalNice: UInt64 = 0

        let coreCount = Int(cpuCount)
        let stride = Int(CPU_STATE_MAX)
        for core in 0..<coreCount {
            let base = core * stride
            totalUser &+= UInt64(UInt32(bitPattern: cpuInfo[base + Int(CPU_STATE_USER)]))
            totalSystem &+= UInt64(UInt32(bitPattern: cpuInfo[base + Int(CPU_STATE_SYSTEM)]))
            totalIdle &+= UInt64(UInt32(bitPattern: cpuInfo[base + Int(CPU_STATE_IDLE)]))
            totalNice &+= UInt64(UInt32(bitPattern: cpuInfo[base + Int(CPU_STATE_NICE)]))
        }

        let current = (user: totalUser, system: totalSystem, idle: totalIdle, nice: totalNice)
        defer { previousCPUTicks = current }

        guard let prev = previousCPUTicks else {
            let sum = Double(totalUser + totalSystem + totalIdle + totalNice)
            guard sum > 0 else { return .zero }
            let userPct = (Double(totalUser + totalNice) / sum) * 100
            let sysPct = (Double(totalSystem) / sum) * 100
            let idlePct = (Double(totalIdle) / sum) * 100
            return CPUMetrics(
                usagePercent: min(100, userPct + sysPct),
                userPercent: userPct,
                systemPercent: sysPct,
                idlePercent: idlePct,
                coreCount: coreCount
            )
        }

        let dUser = current.user >= prev.user ? current.user - prev.user : 0
        let dSystem = current.system >= prev.system ? current.system - prev.system : 0
        let dIdle = current.idle >= prev.idle ? current.idle - prev.idle : 0
        let dNice = current.nice >= prev.nice ? current.nice - prev.nice : 0
        let totalDelta = Double(dUser + dSystem + dIdle + dNice)

        guard totalDelta > 0 else {
            return CPUMetrics(
                usagePercent: 0,
                userPercent: 0,
                systemPercent: 0,
                idlePercent: 100,
                coreCount: coreCount
            )
        }

        let userPct = (Double(dUser + dNice) / totalDelta) * 100
        let sysPct = (Double(dSystem) / totalDelta) * 100
        let idlePct = (Double(dIdle) / totalDelta) * 100

        return CPUMetrics(
            usagePercent: min(100, max(0, userPct + sysPct)),
            userPercent: userPct,
            systemPercent: sysPct,
            idlePercent: idlePct,
            coreCount: coreCount
        )
    }

    private func readMemoryMetrics() -> MemoryMetrics {
        let totalBytes = ProcessInfo.processInfo.physicalMemory
        var vmStats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride
        )

        let result = withUnsafeMutablePointer(to: &vmStats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, intPtr, &count)
            }
        }

        guard result == KERN_SUCCESS else {
            return .zero
        }

        let rawPageSize = sysconf(_SC_PAGESIZE)
        let pageSize = UInt64(rawPageSize > 0 ? rawPageSize : 16_384)
        let active = UInt64(vmStats.active_count) * pageSize
        let wired = UInt64(vmStats.wire_count) * pageSize
        let compressed = UInt64(vmStats.compressor_page_count) * pageSize
        let used = min(totalBytes, active + wired + compressed)

        return MemoryMetrics(
            usedBytes: used,
            totalBytes: totalBytes,
            activeBytes: active,
            wiredBytes: wired,
            compressedBytes: compressed
        )
    }

    private func readDiskMetrics() -> DiskMetrics {
        let rootURL = URL(fileURLWithPath: "/")
        let keys: Set<URLResourceKey> = [
            .volumeNameKey,
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey
        ]

        guard let values = try? rootURL.resourceValues(forKeys: keys) else {
            return .zero
        }

        let name = values.volumeName ?? "Macintosh HD"
        let total = Int64(values.volumeTotalCapacity ?? 0)
        let available = values.volumeAvailableCapacityForImportantUsage
            ?? Int64(values.volumeAvailableCapacity ?? 0)

        return DiskMetrics(
            volumeName: name,
            totalBytes: total,
            availableBytes: available
        )
    }
}
