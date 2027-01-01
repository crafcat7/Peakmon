import Foundation
import PeakmonMetrics

/// Use the hottest mapped die sensor, then the proximity sensor if all fail.
package actor ThermalCollector: MetricCollector {
    private let sensors = SMCThermalSensors.sensors(for: SMCThermalPlatform(cpuBrand: SMCBridge.chip))
    private var retryAfter: [SMCKey: Date] = [:]

    package init() {}

    package func collect() -> [MetricSample] {
        let timestamp = Date.now
        let cpu = maxReading(sensors.cpu, at: timestamp)
            ?? reading(.cpuProximity, at: timestamp)
        let gpu = maxReading(sensors.gpu, at: timestamp)
            ?? reading(.gpuProximity, at: timestamp)
        return [
            sample(kind: .thermalCPU, value: cpu, at: timestamp),
            sample(kind: .thermalGPU, value: gpu, at: timestamp),
        ]
    }

    private func sample(kind: MetricKind, value: Double?, at timestamp: Date) -> MetricSample {
        guard let value else {
            return .unavailable(kind: kind, unit: .celsius, timestamp: timestamp)
        }
        return MetricSample(kind: kind, unit: .celsius, value: value, timestamp: timestamp)
    }

    private func maxReading(_ keys: [SMCKey], at timestamp: Date) -> Double? {
        var hottest: Double?
        for key in keys {
            if let value = reading(key, at: timestamp) {
                hottest = max(hottest ?? value, value)
            }
        }
        return hottest
    }

    private func reading(_ key: SMCKey, at timestamp: Date) -> Double? {
        guard let bridge = SMCBridge.shared,
              retryAfter[key].map({ timestamp >= $0 }) ?? true else { return nil }
        do {
            let value = try bridge.readDouble(key)
            retryAfter.removeValue(forKey: key)
            return value.isFinite && value > 0 && value < 150 ? value : nil
        } catch let error as SMCError {
            switch error {
            case .keyNotFound, .unsupportedType:
                // Smaller dies omit some mapped keys. Bound repeated failed
                // probes, but allow an initially unavailable key to recover.
                retryAfter[key] = timestamp.addingTimeInterval(30)
            default:
                break // Retry transient connection/read failures next tick.
            }
            return nil
        } catch {
            return nil
        }
    }
}
