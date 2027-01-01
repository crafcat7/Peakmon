import Foundation

/// Stable keys shared by sensor readings and persisted history buckets.
public enum MetricKind: String, Hashable, Codable, Sendable, CaseIterable {
    case cpuTotal = "cpu.total"
    case cpuUser = "cpu.user"
    case cpuSystem = "cpu.system"
    case memoryUsed = "memory.used"
    /// Historical raw key. The value has always been used / physical memory,
    /// while actual pressure state is stored in `memoryPressureLevel`.
    case memoryPressure = "memory.pressure"
    case memoryPressureLevel = "memory.pressure_level"
    case memoryWired = "memory.wired"
    case memoryCompressed = "memory.compressed"
    case memorySwapUsed = "memory.swap_used"
    case batteryLevel = "battery.level"
    case batteryPowerSource = "battery.power_source"
    case batteryCycleCount = "battery.cycle_count"
    case batteryHealth = "battery.health"
    case batteryTimeRemaining = "battery.time_remaining"
    case batteryTemperature = "battery.temperature"
    case diskUsed = "disk.used"
    case diskTotal = "disk.total"
    case diskReadRate = "disk.read_rate"
    case diskWriteRate = "disk.write_rate"
    case netInRate = "net.in_rate"
    case netOutRate = "net.out_rate"
    case gpuUtilization = "gpu.utilization"
    case gpuMemoryInUse = "gpu.memory_in_use"
    case powerCPU = "power.cpu"
    case powerCPUSupply = "power.cpu.supply"
    case powerGPU = "power.gpu"
    case powerGPUCore = "power.gpu.core"
    case powerGPUCommandStreamer = "power.gpu.cs"
    case powerGPUSRAM = "power.gpu.sram"
    case powerDRAM = "power.dram"
    case powerDisplay = "power.display"
    // SMC supply measurements have different scopes from Energy Model rails.
    case powerDRAMSupply = "power.dram.supply"
    case powerDisplayBacklight = "power.display.backlight"
    case powerGPUClusters = "power.gpu.clusters"
    case powerGPUShared = "power.gpu.shared"
    // Kept for decoding prior databases. No collector produces this estimate.
    case powerPackage = "power.package"
    case powerSystem = "power.system"
    case thermalCPU = "thermal.cpu"
    case thermalGPU = "thermal.gpu"
    case fanLeftRPM = "fan.left.rpm"
    case fanRightRPM = "fan.right.rpm"

    /// Semantic spelling for the legacy persisted `memory.pressure` key.
    /// Keeping one raw value preserves existing history and saved settings.
    public static var memoryUsedPercent: MetricKind { .memoryPressure }
}

/// kern.memorystatus_vm_pressure_level exports dispatch flags, not a continuous score.
public enum MemoryPressureLevel: Double, CaseIterable, Sendable {
    case normal = 1
    case warning = 2
    case critical = 4
}

public enum MetricUnit: String, Hashable, Codable, Sendable {
    case percent
    case bytes
    case bytesPerSecond = "bytes_per_second"
    case count
    case ratio
    case watts
    case celsius
    case rpm
}

/// Transient sensor reading. History persists buckets, not individual samples.
package struct MetricSample: Sendable, Equatable {
    package let kind: MetricKind
    package let unit: MetricUnit
    package let value: Double
    package let timestamp: Date
    package let isAvailable: Bool

    package init(
        kind: MetricKind,
        unit: MetricUnit,
        value: Double,
        timestamp: Date = .now,
        isAvailable: Bool = true,
    ) {
        self.kind = kind
        self.unit = unit
        self.value = value
        self.timestamp = timestamp
        self.isAvailable = isAvailable
    }

    /// Invalidates a metric's current reading without recording a fake zero.
    package static func unavailable(
        kind: MetricKind,
        unit: MetricUnit,
        timestamp: Date = .now,
    ) -> MetricSample {
        MetricSample(kind: kind, unit: unit, value: 0, timestamp: timestamp, isAvailable: false)
    }
}

/// Use one unit contract for ingestion, charts and anomaly displays.
extension MetricKind {
    public var unit: MetricUnit {
        switch self {
        case .memoryUsed, .memoryCompressed, .memoryWired, .memorySwapUsed, .diskUsed, .diskTotal,
            .gpuMemoryInUse:
            .bytes
        case .netInRate, .netOutRate, .diskReadRate, .diskWriteRate: .bytesPerSecond
        case .cpuTotal, .cpuUser, .cpuSystem, .memoryPressure, .gpuUtilization, .batteryLevel, .batteryHealth:
            .percent
        case .thermalCPU, .thermalGPU, .batteryTemperature: .celsius
        case .fanLeftRPM, .fanRightRPM: .rpm
        case .batteryPowerSource, .memoryPressureLevel, .batteryCycleCount, .batteryTimeRemaining: .count
        case .powerCPU, .powerCPUSupply, .powerGPU, .powerGPUCore, .powerGPUCommandStreamer, .powerGPUSRAM,
            .powerDRAM, .powerDisplay, .powerDRAMSupply, .powerDisplayBacklight, .powerGPUClusters,
            .powerGPUShared,
            .powerPackage, .powerSystem:
            .watts
        }
    }
}
