import Foundation

private struct Rule {
    let kind: AnomalyKind
    let metricKind: MetricKind
    let unit: MetricUnit
    let minimumDuration: TimeInterval
    let minimumSamples: Int
    let lowThreshold: Double
    let mediumThreshold: Double
    let highThreshold: Double
    let recoveryThreshold: Double
    let reason: String

    func severity(for value: Double) -> AnomalySeverity? {
        if value >= highThreshold { return .high }
        if value >= mediumThreshold { return .medium }
        if value >= lowThreshold { return .low }
        return nil
    }
}

private struct Incident {
    let id: UUID
    let startedAt: Date
    var endedAt: Date
    var severity: AnomalySeverity
    var peakValue: Double
    var lastSampleAt: Date
    var hits: Int
    var processes: [AnomalyProcess]
}

struct HistoryAnomalyEngine {
    private static let rules: [Rule] = [
        Rule(
            kind: .cpuSustainedHigh,
            metricKind: .cpuTotal,
            unit: .percent,
            minimumDuration: 5,
            minimumSamples: 2,
            lowThreshold: 80,
            mediumThreshold: 85,
            highThreshold: 95,
            recoveryThreshold: 70,
            reason: "CPU has been continuously high.",
        ),
        Rule(
            kind: .gpuSustainedHigh,
            metricKind: .gpuUtilization,
            unit: .percent,
            minimumDuration: 10,
            minimumSamples: 2,
            lowThreshold: 85,
            mediumThreshold: 92,
            highThreshold: 98,
            recoveryThreshold: 70,
            reason: "GPU utilization has stayed high.",
        ),
        Rule(
            kind: .memoryPressure,
            metricKind: .memoryPressureLevel,
            unit: .count,
            minimumDuration: 5,
            minimumSamples: 2,
            // Only two elevated states are exported. Warning is medium and critical is high.
            lowThreshold: MemoryPressureLevel.warning.rawValue,
            mediumThreshold: MemoryPressureLevel.warning.rawValue,
            highThreshold: MemoryPressureLevel.critical.rawValue,
            recoveryThreshold: 1.5,
            reason: "VM memory pressure is elevated.",
        ),
        Rule(
            kind: .memorySwapHigh,
            metricKind: .memorySwapUsed,
            unit: .bytes,
            minimumDuration: 10,
            minimumSamples: 2,
            lowThreshold: 512.0 * 1_024 * 1_024,
            mediumThreshold: 2.0 * 1_024 * 1_024 * 1_024,
            highThreshold: 4.0 * 1_024 * 1_024 * 1_024,
            recoveryThreshold: 256.0 * 1_024 * 1_024,
            reason: "Swap usage is elevated and can explain memory stalls.",
        ),
        Rule(
            kind: .powerSustainedHigh,
            metricKind: .powerSystem,
            unit: .watts,
            minimumDuration: 10,
            minimumSamples: 2,
            lowThreshold: 25,
            mediumThreshold: 40,
            highThreshold: 55,
            recoveryThreshold: 18,
            reason: "System power draw has stayed high.",
        ),
        Rule(
            kind: .diskReadSustainedHigh,
            metricKind: .diskReadRate,
            unit: .bytesPerSecond,
            minimumDuration: 10,
            minimumSamples: 2,
            lowThreshold: 25.0 * 1_024 * 1_024,
            mediumThreshold: 100.0 * 1_024 * 1_024,
            highThreshold: 300.0 * 1_024 * 1_024,
            recoveryThreshold: 10.0 * 1_024 * 1_024,
            reason: "Disk reads have stayed high.",
        ),
        Rule(
            kind: .diskWriteSustainedHigh,
            metricKind: .diskWriteRate,
            unit: .bytesPerSecond,
            minimumDuration: 10,
            minimumSamples: 2,
            lowThreshold: 25.0 * 1_024 * 1_024,
            mediumThreshold: 100.0 * 1_024 * 1_024,
            highThreshold: 300.0 * 1_024 * 1_024,
            recoveryThreshold: 10.0 * 1_024 * 1_024,
            reason: "Disk writes have stayed high.",
        ),
        Rule(
            kind: .networkInSustainedHigh,
            metricKind: .netInRate,
            unit: .bytesPerSecond,
            minimumDuration: 10,
            minimumSamples: 2,
            lowThreshold: 5.0 * 1_024 * 1_024,
            mediumThreshold: 25.0 * 1_024 * 1_024,
            highThreshold: 100.0 * 1_024 * 1_024,
            recoveryThreshold: 2.0 * 1_024 * 1_024,
            reason: "Network receive throughput has stayed high.",
        ),
        Rule(
            kind: .networkOutSustainedHigh,
            metricKind: .netOutRate,
            unit: .bytesPerSecond,
            minimumDuration: 10,
            minimumSamples: 2,
            lowThreshold: 5.0 * 1_024 * 1_024,
            mediumThreshold: 25.0 * 1_024 * 1_024,
            highThreshold: 100.0 * 1_024 * 1_024,
            recoveryThreshold: 2.0 * 1_024 * 1_024,
            reason: "Network send throughput has stayed high.",
        ),
        Rule(
            kind: .thermalCPUHigh,
            metricKind: .thermalCPU,
            unit: .celsius,
            minimumDuration: 5,
            minimumSamples: 2,
            lowThreshold: 85,
            mediumThreshold: 90,
            highThreshold: 100,
            recoveryThreshold: 80,
            reason: "CPU thermal temperature has been high.",
        ),
        Rule(
            kind: .thermalGPUHigh,
            metricKind: .thermalGPU,
            unit: .celsius,
            minimumDuration: 5,
            minimumSamples: 2,
            lowThreshold: 85,
            mediumThreshold: 90,
            highThreshold: 100,
            recoveryThreshold: 80,
            reason: "GPU thermal temperature has been high.",
        ),
    ]
    // Each monitored metric has one rule. Keep the array for stable event order.
    private static let byMetric = Dictionary(uniqueKeysWithValues: rules.map { ($0.metricKind, $0) })

    private var openEvents: [AnomalyKind: Incident] = [:]
    private var events: [HistoryAnomalyEvent] = []
    private let mergeTolerance: TimeInterval = 30
    private let eventRetention: TimeInterval = HistoryRange.twentyFourHours.duration + 30

    mutating func ingest(_ orderedSamples: [MetricSample]) {
        guard let now = orderedSamples.last?.timestamp else { return }

        for sample in orderedSamples {
            guard let rule = Self.byMetric[sample.kind], sample.unit == rule.unit else { continue }
            // A sample after sleep must not extend an incident across the unobserved interval.
            if let active = openEvents[rule.kind],
                sample.timestamp.timeIntervalSince(active.lastSampleAt) > max(30, rule.minimumDuration)
            {
                finalize(rule: rule, active: active)
                openEvents[rule.kind] = nil
            }
            if let severity = rule.severity(for: sample.value) {
                if var active = openEvents[rule.kind] {
                    active.endedAt = sample.timestamp
                    active.peakValue = max(active.peakValue, sample.value)
                    active.severity = max(active.severity, severity)
                    active.lastSampleAt = sample.timestamp
                    active.hits += 1
                    openEvents[rule.kind] = active
                } else {
                    openEvents[rule.kind] = Incident(
                        id: UUID(),
                        startedAt: sample.timestamp,
                        endedAt: sample.timestamp,
                        severity: severity,
                        peakValue: sample.value,
                        lastSampleAt: sample.timestamp,
                        hits: 1,
                        processes: [],
                    )
                }
            } else if let active = openEvents[rule.kind], active.lastSampleAt <= sample.timestamp {
                if sample.value <= rule.recoveryThreshold {
                    finalize(rule: rule, active: active)
                    openEvents[rule.kind] = nil
                } else {
                    var coolingActive = active
                    coolingActive.lastSampleAt = sample.timestamp
                    openEvents[rule.kind] = coolingActive
                }
            }
        }

        for rule in Self.rules {
            guard let active = openEvents[rule.kind] else { continue }
            if now.timeIntervalSince(active.lastSampleAt) >= max(30, rule.minimumDuration) {
                finalize(rule: rule, active: active)
                openEvents[rule.kind] = nil
            }
        }
        pruneEvents(at: now)
    }

    mutating func events(in range: HistoryRange, at now: Date) -> [HistoryAnomalyEvent] {
        pruneEvents(at: now)
        let cutoff = now.addingTimeInterval(-range.duration)
        var result = events.filter { $0.endDate >= cutoff && $0.startDate <= now }
        for rule in Self.rules {
            guard let active = openEvents[rule.kind], active.startedAt <= now else { continue }
            let expired = now.timeIntervalSince(active.lastSampleAt) > max(30, rule.minimumDuration)
            let endDate = expired || active.lastSampleAt > active.endedAt ? active.endedAt : now
            guard max(active.endedAt, endDate) >= cutoff,
                isReportable(rule: rule, active: active, endDate: endDate)
            else { continue }
            result.append(event(rule: rule, active: active, endDate: endDate))
        }
        result.sort { $0.startDate < $1.startDate }
        return result
    }

    mutating func reset() {
        events.removeAll(keepingCapacity: true)
        openEvents.removeAll(keepingCapacity: true)
    }

    @discardableResult
    mutating func attachProcesses(
        _ processes: [AnomalyProcess],
        to eventID: UUID,
    ) -> Bool {
        guard !processes.isEmpty else { return false }

        if let kind = openEvents.first(where: { $0.value.id == eventID })?.key {
            guard openEvents[kind]?.processes.isEmpty == true else { return false }
            openEvents[kind]?.processes = processes
            return true
        }

        guard let index = events.firstIndex(where: { $0.id == eventID }), events[index].processes.isEmpty
        else { return false }
        events[index].processes = processes
        return true
    }

    private mutating func finalize(rule: Rule, active: Incident) {
        guard isReportable(rule: rule, active: active, endDate: active.endedAt) else { return }
        let next = event(rule: rule, active: active, endDate: active.endedAt)
        // Keep the original ID and the earliest captured process context.
        guard
            let i = events.lastIndex(where: {
                $0.kind == next.kind && $0.metricKind == next.metricKind && $0.unit == next.unit
                    && next.startDate.timeIntervalSince($0.endDate) <= mergeTolerance
                    && $0.startDate.timeIntervalSince(next.endDate) <= mergeTolerance
            })
        else {
            events.append(next)
            return
        }
        events[i].startDate = min(events[i].startDate, next.startDate)
        events[i].endDate = max(events[i].endDate, next.endDate)
        events[i].severity = max(events[i].severity, next.severity)
        events[i].peakValue = max(events[i].peakValue, next.peakValue)
        if events[i].processes.isEmpty { events[i].processes = next.processes }
    }

    private func isReportable(
        rule: Rule,
        active: Incident,
        endDate: Date,
    ) -> Bool {
        endDate.timeIntervalSince(active.startedAt) >= rule.minimumDuration
            && active.hits >= rule.minimumSamples
    }

    private func event(
        rule: Rule,
        active: Incident,
        endDate: Date,
    ) -> HistoryAnomalyEvent {
        HistoryAnomalyEvent(
            id: active.id,
            kind: rule.kind,
            metricKind: rule.metricKind,
            unit: rule.unit,
            startDate: active.startedAt,
            endDate: max(active.endedAt, endDate),
            severity: active.severity,
            reason: rule.reason,
            peakValue: active.peakValue,
            processes: active.processes,
        )
    }

    private mutating func pruneEvents(at now: Date) {
        let cutoff = now.addingTimeInterval(-eventRetention)
        events.removeAll { $0.endDate < cutoff }
    }
}
