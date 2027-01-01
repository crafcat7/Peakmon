import Foundation

/// Feeds the same ordered samples to local history and anomaly detection.
package actor HistoryRecorder {
    package static let defaultRecordedKinds: Set<MetricKind> = [
        .cpuTotal,
        .memoryUsed,
        .memoryWired,
        .memoryCompressed,
        .memorySwapUsed,
        .memoryPressure,
        .memoryPressureLevel,
        .batteryTemperature,
        .gpuUtilization,
        // PSTR and measured SMC supplies only. Legacy Energy Model keys remain readable.
        .powerSystem,
        .powerCPUSupply,
        .powerDRAMSupply,
        .powerDisplayBacklight,
        .powerGPUClusters,
        .powerGPUShared,
        .diskReadRate,
        .diskWriteRate,
        .netInRate,
        .netOutRate,
        .thermalCPU,
        .thermalGPU,
        .fanLeftRPM,
        .fanRightRPM,
    ]

    private let store: HistoryStore
    private let recordedKinds: Set<MetricKind>
    private var anomalyEngine = HistoryAnomalyEngine()

    package init(
        store: HistoryStore = HistoryStore(),
        recordedKinds: Set<MetricKind> = HistoryRecorder.defaultRecordedKinds,
    ) {
        self.store = store
        self.recordedKinds = recordedKinds
    }

    package static func prepareSamples(
        _ samples: [MetricSample],
        recordedKinds: Set<MetricKind> = HistoryRecorder.defaultRecordedKinds,
    ) -> [MetricSample] {
        samples
            .filter { shouldRecord($0, recordedKinds: recordedKinds) }
            .sorted { $0.timestamp < $1.timestamp }
    }

    package static func shouldRecord(
        _ sample: MetricSample,
        recordedKinds: Set<MetricKind> = HistoryRecorder.defaultRecordedKinds,
    ) -> Bool {
        sample.isAvailable && recordedKinds.contains(sample.kind) && sample.value.isFinite
    }

    /// Restore persisted buckets ahead of the first foreground query.
    package func prepare() async {
        await store.prepare()
    }

    /// Ingest samples, update short/long range aggregates, and emit
    /// lightweight anomalies when needed.
    package func ingest(_ samples: [MetricSample]) async {
        await ingestPrepared(Self.prepareSamples(samples, recordedKinds: recordedKinds))
    }

    /// Ingest samples that have already been filtered to recorded metric
    /// kinds, finite numeric values, and ascending timestamp order.
    /// Unavailable markers are ignored even when passed directly here.
    ///
    /// This keeps the scheduler -> history hot path from allocating and
    /// sorting the same batch in multiple layers.
    package func ingestPrepared(_ ordered: [MetricSample]) async {
        let available = ordered.contains { !$0.isAvailable } ? ordered.filter(\.isAvailable) : ordered
        guard !available.isEmpty else { return }
        await store.ingestPrepared(available)
        anomalyEngine.ingest(available)
    }

    /// Return buckets for history charts.
    package func buckets(
        for kind: MetricKind? = nil,
        unit: MetricUnit? = nil,
        range: HistoryRange,
        now: Date = .now,
        since: Date? = nil,
    ) async -> [MetricHistoryBucket] {
        await store.buckets(
            for: kind,
            unit: unit,
            range: range,
            now: now,
            since: since,
        )
    }

    /// Return detected anomalies within the requested window.
    package func anomalies(in range: HistoryRange, at now: Date = .now) -> [HistoryAnomalyEvent] {
        anomalyEngine.events(in: range, at: now)
    }

    /// Attach a one-time, privacy-limited process snapshot to a reportable
    /// anomaly. Process context stays in memory and is not persisted by
    /// `HistoryStore`.
    @discardableResult
    package func attachProcesses(
        _ processes: [AnomalyProcess],
        to eventID: UUID,
    ) -> Bool {
        anomalyEngine.attachProcesses(processes, to: eventID)
    }

    /// Wipe both history and anomaly state.
    package func reset() async {
        anomalyEngine.reset()
        await store.reset()
    }

    /// Persist any pending history data immediately.
    package func flush() async {
        await store.flush()
    }
}
