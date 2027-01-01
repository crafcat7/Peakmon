import CPeakmon
import Foundation
import PeakmonMetrics
import PeakmonSensors

public struct DesktopDemand: Sendable {
    public var detailed = false
    public var quickView = false
    public var recentIssues = false
    public var diskCapacity = false
    public var processes = false
    public var processDisk = false
    public var history: HistoryRange?
    public var metric: MetricKind = .cpuTotal
    public var fpsSession: UUID?
    public init() {}
}

public struct DesktopSample: Sendable {
    public let cpu: CPUFrame
    public let timestamp: Date
    public let values: [MetricKind: Double]
    /// Keep optional hardware rows stable across a failed read without caching a stale value.
    public let observed: Set<MetricKind>
    public let pollInterval: TimeInterval
    public let recentIssueCount: Int?
    public var activityGap: TimeInterval { pollInterval * 1.6 }
    public let processes: [ProcessSnapshot]
    public let processGPU: [Int32: ProcessGPUUsage]
    public let measuringProcesses: Bool
    public let lines: [MetricKind: [MetricHistoryBucket]]
    public let history: [MetricHistoryBucket]
    public let range: HistoryRange?
    public let metric: MetricKind
    public let events: [HistoryAnomalyEvent]
    public let fpsSession: UUID?
    public let fps: FPSSession
    public let fpsUnavailable: Bool
    // Slots describe metrics, never the success of the last sensor read.
    public static let activity: [MetricKind] = [.cpuTotal, .gpuUtilization, .powerSystem]
    public static let resources: [MetricKind] = [.cpuTotal, .memoryUsedPercent, .netInRate]
}

/// A single off-main actor owns the collectors, their demand and the only history writer.
public actor DesktopFeed {
    private let host = MachCPUCollector()
    private let cpu = CPUStream(maxAgeMs: 3000)
    private var deadline: ContinuousClock.Instant?
    private var network = NetworkCollector()
    private let gpu = GPUCollector()
    private let fast: [any MetricCollector]
    private let slow: [any MetricCollector] = [
        BatteryCollector(), ThermalCollector(), FanCollector(),
    ]
    private var capacity = DiskCollector()
    private var capacityAt: UInt64?
    private var diskSpace: (used: Double, total: Double)?
    private let processes = ProcessCollector()
    private let fps = FrameRateCollector()
    private let recorder: HistoryRecorder
    private var batch: [MetricSample] = []
    private var observed = Set<MetricKind>()
    private var slowAt: UInt64?
    private var slowValues: [MetricKind: Double] = [:]
    private var processAt: UInt64?
    private var lastDetail: ProcessCollector.Detail = .basic
    private var measuring = true
    private var rows: [ProcessSnapshot] = []
    private var processGPU: [Int32: ProcessGPUUsage]?
    private var sampledAt: UInt64?
    private var fpsID: UUID?
    private var observation = FPSSession()
    private var fpsUnavailable = false
    private var fpsRequestedAt: Date?

    public init(database: URL?) {
        fast = [MemoryCollector(), gpu, PowerCollector(), DiskThroughputCollector()]
        let store = HistoryStore(persistenceURL: database, persistenceSaveInterval: 10)
        recorder = HistoryRecorder(store: store)
    }

    public func reset() async {
        await recorder.prepare()
        cpu.reset()
        deadline = nil
        sampledAt = nil
        slowAt = nil
        slowValues.removeAll()
        capacityAt = nil
        capacity = DiskCollector()
        diskSpace = nil
        processAt = nil
        lastDetail = .basic
        measuring = true
        rows = []
        processGPU = nil
        network = NetworkCollector()
        fpsID = nil
        fpsUnavailable = false
        fpsRequestedAt = nil
        observation.finish(at: Date())
        await processes.reset()
        await fps.reset()
        for case let collector as any ResettableMetricCollector in fast + slow {
            await collector.reset()
        }
    }

    public func flush() async { await recorder.flush() }

    /// The menu owns its timer. Without a scheduled tick, pace calls on the same cadence.
    public func next(_ demand: DesktopDemand, scheduled: DispatchTime? = nil) async throws -> DesktopSample {
        if scheduled == nil {
            while let deadline, deadline > .now {
                try await Task.sleep(until: deadline, clock: .continuous)
            }
        }
        try Task.checkCancellation()
        let cadence = peakmon_intervals_v1(
            demand.detailed ? 1 : 0, demand.processes ? 1 : 0,
            demand.fpsSession == nil ? 0 : 1, ProcessInfo.processInfo.isLowPowerModeEnabled ? 1 : 0)
        let ticks = try? host.read()
        let instant = DispatchTime.now()
        deadline = scheduled == nil ? .now + .milliseconds(cadence.poll) : nil
        // Use the actual sample time for counter deltas, even when a timer fires late.
        let frame = cpu.push(
            ticks, atMs: instant.uptimeNanoseconds / 1_000_000,
            includeTrend: demand.detailed || demand.quickView)
        let now = Date()
        let ms = (scheduled ?? instant).uptimeNanoseconds / 1_000_000
        var values = [MetricKind: Double](minimumCapacity: HistoryRecorder.defaultRecordedKinds.count + 4)
        let memory = ProcessInfo.processInfo.physicalMemory
        for collector in fast { await collect(collector, into: &values) }
        let net = try? network.counters()
        func counter(_ sample: NetworkCollector.Sample?) -> PeakmonNetwork {
            guard let sample else { return PeakmonNetwork() }
            return PeakmonNetwork(at_ms: sample.atMs, rx: sample.rx, tx: sample.tx)
        }
        let resources = peakmon_resources_v1(
            UInt64(values[.memoryUsed] ?? 0), memory, counter(net?.before), counter(net?.now))
        if values[.memoryUsed] != nil && resources.used_percent.isFinite {
            values[.memoryUsedPercent] = resources.used_percent
        }
        if resources.down.isFinite { values[.netInRate] = resources.down }
        if resources.up.isFinite { values[.netOutRate] = resources.up }
        // Cached CPU ticks must not be recorded under a new timestamp.
        if let at = frame.sampledAtMs, at != sampledAt, let value = frame.percent {
            values[.cpuTotal] = value
            sampledAt = at
        }
        let refresh = slowAt.map { ms >= $0 + cadence.sensors } ?? true
        if refresh {
            slowAt = ms
            var readings = [MetricKind: Double](minimumCapacity: 8)
            for collector in slow { await collect(collector, into: &readings) }
            slowValues = readings
            values.merge(readings) { _, new in new }
        }
        try Task.checkCancellation()
        // All samples share the poll timestamp. Only fresh readings go to history.
        batch.removeAll(keepingCapacity: true)
        batch.reserveCapacity(values.count)
        for (kind, value) in values where HistoryRecorder.defaultRecordedKinds.contains(kind) {
            batch.append(MetricSample(kind: kind, unit: kind.unit, value: value, timestamp: now))
        }
        await recorder.ingestPrepared(batch)
        if !refresh { values.merge(slowValues) { current, _ in current } }

        // Reclaimable space is expensive to query and has no history series.
        // Keep its cache separate from thermal sensors and disk throughput.
        if demand.detailed || demand.diskCapacity {
            if capacityAt.map({ ms < $0 || ms - $0 >= cadence.sensors }) ?? true {
                diskSpace = capacity.poll(atMs: ms)
                capacityAt = ms
            }
            values[.diskUsed] = diskSpace?.used
            values[.diskTotal] = diskSpace?.total
        } else if capacityAt != nil {
            capacityAt = nil
            capacity = DiskCollector()
            diskSpace = nil
        }
        values[.cpuTotal] = frame.percent

        var issueCount: Int?
        // Only request the additional counters for the visible process table.
        let detail: ProcessCollector.Detail =
            demand.detailed && cadence.processes != 0
            ? (demand.processDisk ? .disk : .overview) : .basic
        if processGPU != nil && detail != .overview {
            await gpu.resetProcesses()
            processGPU = nil
        }
        if cadence.processes == 0 {
            lastDetail = .basic
            if processAt != nil {
                await processes.reset()
                rows = []
                measuring = true
                processAt = nil
            }
        } else if detail != lastDetail
            || (processAt.map({ ms >= $0 + cadence.processes }) ?? true)
        {
            lastDetail = detail
            rows = await processes.collect(detail: detail)
            if detail == .overview { processGPU = await gpu.collectProcesses() }
            // The first process poll only establishes CPU counter baselines.
            measuring = processAt == nil && rows.isEmpty
            processAt = ms
            let events = await recorder.anomalies(in: .oneHour, at: now)
            if demand.recentIssues { issueCount = events.count }
            for event in events where event.processes.isEmpty && abs(event.endDate.timeIntervalSince(now)) < 2
            {
                await recorder.attachProcesses(
                    rows.prefix(5).map {
                        AnomalyProcess(
                            pid: $0.pid, name: $0.name, cpuPercent: $0.cpuPercent, memoryBytes: $0.memoryBytes
                        )
                    }, to: event.id)
            }
        }
        await observe(demand.fpsSession, now: now)
        var lines: [MetricKind: [MetricHistoryBucket]] = [:]
        if demand.detailed || demand.quickView {
            lines.reserveCapacity(DesktopSample.activity.count)
            let window: MiruiActivity.Window = demand.detailed ? .dashboard : .quick
            let start = now.addingTimeInterval(-window.duration)
            for kind in DesktopSample.activity where demand.detailed || kind != .cpuTotal {
                lines[kind] = await recorder.buckets(
                    for: kind, unit: kind.unit, range: .oneHour, now: now,
                    since: start
                )
            }
        }
        var history: [MetricHistoryBucket] = []
        var anomalies: [HistoryAnomalyEvent] = []
        if let range = demand.history {
            history = await recorder.buckets(
                for: demand.metric, unit: demand.metric.unit, range: range, now: now)
            anomalies = await recorder.anomalies(in: range, at: now)
        }
        if demand.recentIssues && issueCount == nil {
            if demand.history != nil {
                let cutoff = now.addingTimeInterval(-HistoryRange.oneHour.duration)
                issueCount = anomalies.lazy.filter { $0.endDate >= cutoff }.count
            } else {
                issueCount = await recorder.anomalies(in: .oneHour, at: now).count
            }
        }
        for kind in values.keys where !observed.contains(kind) { observed.insert(kind) }
        return DesktopSample(
            cpu: frame, timestamp: now, values: values, observed: observed,
            pollInterval: Double(cadence.poll) / 1000,
            recentIssueCount: issueCount, processes: rows, processGPU: processGPU ?? [:],
            measuringProcesses: measuring, lines: lines, history: history, range: demand.history,
            metric: demand.metric,
            events: anomalies, fpsSession: fpsID, fps: observation, fpsUnavailable: fpsUnavailable)
    }

    private func collect(_ collector: any MetricCollector, into values: inout [MetricKind: Double]) async {
        for sample in (try? await collector.collect()) ?? [] where sample.isAvailable && sample.value.isFinite
        {
            values[sample.kind] = sample.value
        }
    }

    private func observe(_ id: UUID?, now: Date) async {
        if id != fpsID {
            await fps.reset()
            fpsID = id
            if id != nil {
                fpsUnavailable = false
                fpsRequestedAt = now
                observation = FPSSession()
            } else {
                observation.finish(at: now)
                fpsRequestedAt = nil
            }
        }
        guard id != nil, !fpsUnavailable, observation.endedAt == nil else { return }
        do {
            if let reading = try await fps.collectReading() {
                if observation.startedAt == nil {
                    observation.begin(source: reading.source, at: reading.intervalStart)
                }
                observation.ingest([reading])
            }
            if let last = observation.readings.last?.intervalEnd ?? fpsRequestedAt,
                now.timeIntervalSince(last) > 5
            {
                fpsUnavailable = true
                observation.finish(at: now)
            }
            if let started = observation.startedAt,
                now.timeIntervalSince(started) >= FPSSession.observationDuration
            {
                observation.finish(at: now)
            }
        } catch {
            fpsUnavailable = true
            observation.finish(at: now)
        }
    }

}
