import Foundation
import PeakmonMetrics

/// Only PSTR measures whole-system power. The component supplies have
/// different scopes and cannot replace or supplement the system reading.
package struct PowerCollector: MetricCollector {
    private typealias Rail = (kind: MetricKind, keys: [SMCKey])
    private static let system: [Rail] = [(.powerSystem, [SMCKey("PSTR")])]

    // Validated on Mac15,9 with separate CPU and GPU loads.
    // https://github.com/vladkens/macmon/pull/77
    // https://github.com/asto18089/apple_smc_thoughts
    // https://github.com/ianm199/smcprobe
    static let m3MaxCPUKeys = ["PC02", "PC03", "PC42", "PC43", "PP5b"]
    private static let m3Max: [Rail] = system + [
        (.powerCPUSupply, m3MaxCPUKeys.map(SMCKey.init)),
        (.powerGPUClusters, ["PC10", "PC12", "PC20", "PC22"].map(SMCKey.init)),
        (.powerGPUShared, [SMCKey("PC40")]),
        (.powerDRAMSupply, [SMCKey("PMVC")]),
        (.powerDisplayBacklight, [SMCKey("PDBR")]),
    ]

    package init() {}

    package func collect() -> [MetricSample] {
        let smc = SMCBridge.shared
        return Self.samples(chip: SMCBridge.chip, timestamp: .now) { try? smc?.readDouble($0) }
    }

    static func samples(chip: String, readings: [String: Double], timestamp: Date) -> [MetricSample] {
        samples(chip: chip, timestamp: timestamp) { readings[$0.fourCC] }
    }

    private static func samples(
        chip: String, timestamp: Date, read: (SMCKey) -> Double?
    ) -> [MetricSample] {
        let rails = chip == "Apple M3 Max" ? m3Max : system
        return rails.map { rail in
            var watts = 0.0
            for key in rail.keys {
                guard let value = read(key), value.isFinite, value >= 0 else {
                    return .unavailable(kind: rail.kind, unit: .watts, timestamp: timestamp)
                }
                watts += value
            }
            guard watts.isFinite else {
                return .unavailable(kind: rail.kind, unit: .watts, timestamp: timestamp)
            }
            return MetricSample(kind: rail.kind, unit: .watts, value: watts, timestamp: timestamp)
        }
    }
}
