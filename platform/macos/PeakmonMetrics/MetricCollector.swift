/// Produces fresh samples on demand. DesktopFeed owns the sampling schedule.
package protocol MetricCollector: Sendable {
    func collect() async throws -> [MetricSample]
}

/// Clears counters before the next interval after sleep or suspended polling.
package protocol ResettableMetricCollector: MetricCollector {
    func reset() async
}
