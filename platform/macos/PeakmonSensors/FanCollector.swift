import Foundation
import PeakmonMetrics

/// A fanless Mac has no RPM sample. A stopped fan has a measured zero.
package actor FanCollector: MetricCollector {
    private lazy var fans: [(key: SMCKey, kind: MetricKind)] = [
        (SMCKey.fan0Actual, MetricKind.fanLeftRPM),
        (SMCKey.fan1Actual, MetricKind.fanRightRPM),
    ].filter { SMCBridge.shared?.hasKey($0.0) == true }

    package init() {}

    package func collect() -> [MetricSample] {
        guard let bridge = SMCBridge.shared else { return [] }
        let now = Date.now
        return fans.compactMap { fan in
            guard let rpm = try? bridge.readDouble(fan.key), rpm.isFinite, rpm >= 0 else { return nil }
            return MetricSample(kind: fan.kind, unit: .rpm, value: rpm, timestamp: now)
        }
    }
}
