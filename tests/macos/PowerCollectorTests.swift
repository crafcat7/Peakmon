import Foundation
import PeakmonMetrics
import Testing

@testable import PeakmonSensors

struct PowerCollectorTests {
    private let stamp = Date(timeIntervalSince1970: 1_798_517_138)

    @Test func onlyPSTRCanProduceSystemPower() throws {
        // Same second as the historical 4,241 W outlier. Neither the model nor
        // the separately measured supply rails may alter the whole-machine value.
        var readings = ["CPU Energy": 3735.89, "GPU Energy": 505.32, "PMVC": 7.0, "PDBR": 1.5]
        for key in PowerCollector.m3MaxCPUKeys { readings[key] = 2 }
        for value: Double? in [75.66, nil, -1, .infinity, .nan, 0, 8.1] {
            readings["PSTR"] = value
            let samples = PowerCollector.samples(chip: "Apple M3 Max", readings: readings, timestamp: stamp)
            let system = try #require(samples.first { $0.kind == .powerSystem })
            let valid = value.map { $0.isFinite && $0 >= 0 } ?? false
            #expect(system.isAvailable == valid)
            if valid { #expect(system.value == value) }
            #expect(HistoryRecorder.shouldRecord(system) == valid)
            #expect(samples.filter { $0.kind == .powerSystem }.count == 1)
            #expect(samples.allSatisfy { $0.timestamp == stamp && $0.unit == .watts })
            #expect(samples.first { $0.kind == .powerCPUSupply }?.value == 10)
            #expect(!samples.contains { [.powerCPU, .powerGPU, .powerPackage].contains($0.kind) })
        }
    }

    @Test func pressureLevelsMatchDispatchFlags() {
        #expect(
            MemoryPressureLevel.normal.rawValue == Double(DispatchSource.MemoryPressureEvent.normal.rawValue))
        #expect(
            MemoryPressureLevel.warning.rawValue
                == Double(DispatchSource.MemoryPressureEvent.warning.rawValue))
        #expect(
            MemoryPressureLevel.critical.rawValue
                == Double(DispatchSource.MemoryPressureEvent.critical.rawValue))
        #expect(MemoryPressureLevel(rawValue: 8) == nil)
    }

    @Test func missingUtilizationIsDifferentFromAnIdleGPU() {
        #expect(GPUCollector.percent(nil) == nil)
        #expect(GPUCollector.percent(false) == nil)
        #expect(GPUCollector.percent(0) == 0)
        #expect(GPUCollector.percent(40.5) == 40.5)
        #expect(GPUCollector.percent(190) == nil)
        #expect(GPUCollector.percent(Double.nan) == nil)
    }

    @Test func supplyBreakdownRequiresAllKeysAndValidatedChip() {
        let partial = ["PSTR": 18.5, "PC10": 4.5, "PC02": 1.0, "PMVC": 3.0]
        let samples = PowerCollector.samples(chip: "Apple M3 Max", readings: partial, timestamp: stamp)
        #expect(samples.filter(\.isAvailable).map(\.kind) == [.powerSystem, .powerDRAMSupply])
        let other = PowerCollector.samples(chip: "Apple M3", readings: partial, timestamp: stamp)
        #expect(other.map(\.kind) == [.powerSystem])
        #expect(other.first?.value == 18.5)
    }
}
