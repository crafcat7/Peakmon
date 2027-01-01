//  Encodes the current power-source state of the host as a numeric
//  metric value so it can flow through the existing `MetricSample`
//  pipeline without introducing a parallel transport channel.
//
//  Mapping:
//    0 = on battery (discharging)
//    1 = AC plugged in and charging
//    2 = AC plugged in, battery full / not charging
//

public enum BatteryPowerSource: Int, Sendable, Hashable, Codable, CaseIterable {
    case onBattery = 0
    case charging = 1
    case acPlugged = 2

    public var metricValue: Double { Double(rawValue) }
}
