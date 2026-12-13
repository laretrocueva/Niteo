import Darwin
import Foundation

actor SystemMonitorService {
    private var previousCPUTicks: (user: UInt64, system: UInt64, idle: UInt64, nice: UInt64)?
    private var previousNetworkSample: (timestamp: Date, bytesIn: UInt64, bytesOut: UInt64)?
    private var cachedBattery: BatteryMetrics = .desktop
    private var lastBatteryPoll: Date = .distantPast
    private var cachedTopCPU: [ProcessSample] = []
    private var cachedTopMemory: [ProcessSample] = []
    private var lastProcessPoll: Date = .distantPast

    func captureSnapshot(includeProcesses: Bool = true) -> SystemSnapshot {
        let now = Date()
        let cpu = readCPUMetrics()
        let memory = readMemoryMetrics()
        let disk = readDiskMetrics()
        let network = readNetworkMetrics(at: now)

        if now.timeIntervalSince(lastBatteryPoll) >= 20 {
            cachedBattery = readBatteryMetrics()
            lastBatteryPoll = now
        }

        if includeProcesses && now.timeIntervalSince(lastProcessPoll) >= 4 {
            let (topCPU, topMem) = readTopProcesses()
            cachedTopCPU = topCPU
            cachedTopMemory = topMem
            lastProcessPoll = now
        }

        return SystemSnapshot(
            timestamp: now,
            cpu: cpu,
            memory: memory,
            disk: disk,
            network: network,
            battery: cachedBattery,
            topCPUProcesses: cachedTopCPU,
            topMemoryProcesses: cachedTopMemory,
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
        let inactive = UInt64(vmStats.inactive_count) * pageSize
        let purgeable = UInt64(vmStats.purgeable_count) * pageSize
        let used = min(totalBytes, active + wired + compressed)

        return MemoryMetrics(
            usedBytes: used,
            totalBytes: totalBytes,
            activeBytes: active,
            wiredBytes: wired,
            compressedBytes: compressed,
            inactiveBytes: inactive,
            purgeableBytes: purgeable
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

    private func readNetworkMetrics(at now: Date) -> NetworkMetrics {
        var ifaddrPtr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddrPtr) == 0, let firstAddr = ifaddrPtr else {
            return .zero
        }
        defer { freeifaddrs(ifaddrPtr) }

        var totalIn: UInt64 = 0
        var totalOut: UInt64 = 0

        var cursor: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let current = cursor {
            defer { cursor = current.pointee.ifa_next }
            guard let addr = current.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK) else {
                continue
            }
            let name = String(cString: current.pointee.ifa_name)
            if name.hasPrefix("lo") { continue }
            guard let dataPtr = current.pointee.ifa_data else { continue }
            let ifData = dataPtr.assumingMemoryBound(to: if_data.self).pointee
            totalIn &+= UInt64(ifData.ifi_ibytes)
            totalOut &+= UInt64(ifData.ifi_obytes)
        }

        defer { previousNetworkSample = (now, totalIn, totalOut) }

        guard let prev = previousNetworkSample else {
            return .zero
        }
        let dt = now.timeIntervalSince(prev.timestamp)
        guard dt > 0.1 else { return .zero }

        let dIn = totalIn >= prev.bytesIn ? totalIn - prev.bytesIn : 0
        let dOut = totalOut >= prev.bytesOut ? totalOut - prev.bytesOut : 0

        return NetworkMetrics(
            bytesInPerSec: Double(dIn) / dt,
            bytesOutPerSec: Double(dOut) / dt
        )
    }

    private func readBatteryMetrics() -> BatteryMetrics {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/ioreg")
        process.arguments = ["-rw0", "-c", "AppleSmartBattery", "-a"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()

        do {
            try process.run()
        } catch {
            return .desktop
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard process.terminationStatus == 0, !data.isEmpty else {
            return .desktop
        }
        return Self.parseBatteryPlistData(data)
    }

    nonisolated static func parseBatteryPlistData(_ data: Data) -> BatteryMetrics {
        guard let root = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [[String: Any]],
              let dict = root.first else {
            return .desktop
        }

        let installed = (dict["BatteryInstalled"] as? Bool) ?? true
        guard installed else { return .desktop }

        let batteryData = dict["BatteryData"] as? [String: Any]

        func intValue(_ key: String) -> Int? {
            if let v = dict[key] as? Int { return v }
            if let v = dict[key] as? NSNumber { return v.intValue }
            if let v = batteryData?[key] as? Int { return v }
            if let v = batteryData?[key] as? NSNumber { return v.intValue }
            return nil
        }

        func nestedFirstInt(_ key: String) -> Int? {
            if let v = batteryData?[key] as? Int, v > 0 { return v }
            if let v = batteryData?[key] as? NSNumber, v.intValue > 0 { return v.intValue }
            if let v = dict[key] as? Int, v > 0 { return v }
            if let v = dict[key] as? NSNumber, v.intValue > 0 { return v.intValue }
            return nil
        }

        let currentPercent = min(100, max(0, intValue("CurrentCapacity") ?? 100))
        let isCharging = (dict["IsCharging"] as? Bool) ?? false
        let isPluggedIn = (dict["ExternalConnected"] as? Bool) ?? false
        let cycleCount = intValue("CycleCount") ?? 0
        let designCycleCount = intValue("DesignCycleCount9C") ?? 1000

        let designCapacity = nestedFirstInt("DesignCapacity")
        let rawMaxCapacity = nestedFirstInt("AppleRawMaxCapacity") ?? nestedFirstInt("FullChargeCapacity")
        let nominalCapacity = nestedFirstInt("NominalChargeCapacity")
        let rawCurrentCapacity = nestedFirstInt("AppleRawCurrentCapacity") ?? nestedFirstInt("RemainingCapacity")

        let voltageMV = intValue("Voltage") ?? intValue("AppleRawBatteryVoltage")
        let voltageVolts = voltageMV.map { Double($0) / 1000.0 }

        var powerWatts: Double?
        if let vMV = voltageMV, let ampMA = intValue("InstantAmperage") ?? intValue("Amperage") {
            let watts = abs(Double(vMV) * Double(ampMA)) / 1_000_000.0
            if watts > 0.05 && watts < 300 {
                powerWatts = watts
            }
        }

        let timeRemaining = intValue("TimeRemaining") ?? nestedFirstInt("AvgTimeToEmpty")
        let permanentFailure = (intValue("PermanentFailureStatus") ?? 0) != 0

        var tempCelsius: Double?
        if let rawTemp = intValue("Temperature"), rawTemp > 0 {
            if rawTemp > 10_000 {
                tempCelsius = (Double(rawTemp) - 27_315.0) / 100.0
            } else if rawTemp > 100 {
                tempCelsius = Double(rawTemp) / 100.0
            } else {
                tempCelsius = Double(rawTemp)
            }
        }

        return BatteryMetrics(
            hasBattery: true,
            currentPercent: currentPercent,
            isCharging: isCharging,
            isPluggedIn: isPluggedIn,
            cycleCount: cycleCount,
            designCycleCount: designCycleCount,
            designCapacityMAh: designCapacity,
            rawMaxCapacityMAh: rawMaxCapacity,
            nominalCapacityMAh: nominalCapacity,
            currentCapacityMAh: rawCurrentCapacity,
            voltageVolts: voltageVolts,
            powerWatts: powerWatts,
            timeRemainingMinutes: timeRemaining,
            temperatureCelsius: tempCelsius,
            permanentFailure: permanentFailure
        )
    }

    private func readTopProcesses() -> ([ProcessSample], [ProcessSample]) {
        let out = CommandRunner.run("/bin/ps", arguments: ["-axo", "pid=,pcpu=,rss=,comm="])
        guard out.exitCode == 0 else { return ([], []) }

        var samples: [ProcessSample] = []
        for line in out.stdout.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            let parts = trimmed.split(maxSplits: 3, omittingEmptySubsequences: true, whereSeparator: \.isWhitespace)
            guard parts.count == 4,
                  let pid = Int32(parts[0]),
                  let cpu = Double(parts[1].replacingOccurrences(of: ",", with: ".")),
                  let rssKB = Int64(parts[2]) else {
                continue
            }
            let rawPath = String(parts[3])
            let name = URL(fileURLWithPath: rawPath).lastPathComponent
            samples.append(
                ProcessSample(
                    id: pid,
                    name: name,
                    cpuPercent: cpu,
                    memoryBytes: rssKB * 1024
                )
            )
        }

        let topCPU = Array(samples.sorted { $0.cpuPercent > $1.cpuPercent }.prefix(6))
        let topMem = Array(samples.sorted { $0.memoryBytes > $1.memoryBytes }.prefix(6))
        return (topCPU, topMem)
    }
}
