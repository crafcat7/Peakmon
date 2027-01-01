import CPeakmon
import Foundation
import PeakmonMetrics

/// Keep live samples in one contiguous buffer until the scene takes its own
/// snapshot. History uses a different shape with per-bucket extrema.
public struct MiruiActivity {
    public enum Window: Sendable {
        case quick, dashboard

        private static let dashboardSeconds = TimeInterval(peakmon_dashboard_seconds_v1())
        var duration: TimeInterval { self == .quick ? 60 : Self.dashboardSeconds }
    }

    let points: [PeakmonActivityPoint]

    public init(cpu: CPUFrame?, sample: DesktopSample?, window: Window) {
        var points = [PeakmonActivityPoint]()
        let span = window.duration
        let lines = sample?.lines ?? [:]
        let count = window == .quick ? cpu?.trend.count : lines[.cpuTotal]?.count
        points.reserveCapacity(
            (count ?? 0) + (lines[.gpuUtilization]?.count ?? 0) + (lines[.powerSystem]?.count ?? 0))
        for (series, kind) in DesktopSample.activity.enumerated() {
            if kind == .cpuTotal && window == .quick {
                guard let cpu else { continue }
                for point in cpu.trend {
                    points.append(
                        PeakmonActivityPoint(
                            age_seconds: Double(point.ageMs) / 1000, value: point.percent,
                            series: UInt32(series), starts_segment: point.startsSegment ? 1 : 0))
                }
            } else if let sample, let buckets = lines[kind] {
                var previous: Double?
                for bucket in buckets {
                    let age = sample.timestamp.timeIntervalSince(bucket.lastSampleDate)
                    guard age >= 0, age <= span else { continue }
                    let gap = previous.map { $0 - age > sample.activityGap } ?? true
                    points.append(
                        PeakmonActivityPoint(
                            age_seconds: age, value: bucket.last, series: UInt32(series),
                            starts_segment: gap ? 1 : 0))
                    previous = age
                }
            }
        }
        self.points = points
    }
}

/// Only the columns that cross the bridge participate in change detection.
/// Keep typed values until a row actually needs to be sent.
public struct MiruiProcesses: Equatable {
    fileprivate struct Row: Equatable {
        let name: String
        let cpu: Double?
        let bytes: UInt64?
        let threads: Int?
        let energy: Double?
        let gpu: Double?
        let disk: ProcessDiskUsage?

        func fields(pid: Int32) -> [String: Any] {
            var values: [String: Any] = ["pid": pid, "name": name]
            values["cpu"] = cpu
            values["bytes"] = bytes
            values["threads"] = threads
            values["energy"] = energy
            values["gpu"] = gpu
            if let disk {
                values["read"] = disk.readBytes
                values["written"] = disk.writtenBytes
                values["readRate"] = disk.readRate
                values["writeRate"] = disk.writeRate
            }
            return values
        }
    }

    private let tasks: [ProcessSnapshot]
    private let gpu: [Int32: ProcessGPUUsage]
    private let disk: Bool

    public init(_ tasks: [ProcessSnapshot], gpu: [Int32: ProcessGPUUsage], disk: Bool) {
        self.tasks = tasks
        self.gpu = gpu
        self.disk = disk
    }

    fileprivate var rows: [Int32: Row] {
        var rows = [Int32: Row](minimumCapacity: tasks.count)
        for task in tasks {
            rows[task.pid] = Row(
                name: task.name, cpu: task.cpuPercent, bytes: task.memoryBytes,
                threads: task.threadCount, energy: task.energyImpact, gpu: gpu[task.pid]?.percent,
                disk: disk ? task.disk : nil)
        }
        // GPU owners without a readable CPU sample still belong in the overview.
        if !disk {
            for (pid, usage) in gpu where rows[pid] == nil {
                rows[pid] = Row(
                    name: usage.name, cpu: nil, bytes: nil, threads: nil, energy: nil,
                    gpu: usage.percent, disk: nil)
            }
        }
        return rows
    }

    public var fields: [[String: Any]] { rows.map { $1.fields(pid: $0) } }
}

/// A cache belongs to exactly one Rust scene. A nil input is a redraw of the
/// retained snapshot. Other pages and plain JSON inputs end the delta stream.
struct SceneSnapshots {
    private typealias Table = (source: MiruiProcesses, rows: [Int32: MiruiProcesses.Row])
    private var previous: Table?
    private(set) var changes: [PeakmonProcessRow] = []
    private(set) var names: [UInt8] = []

    private mutating func append(_ row: MiruiProcesses.Row, pid: Int32) {
        let start = names.count
        names.append(contentsOf: row.name.utf8)
        changes.append(
            PeakmonProcessRow(
                pid: pid, name_length: UInt32(clamping: names.count - start),
                bytes: row.bytes ?? 0, read: row.disk?.readBytes ?? 0, written: row.disk?.writtenBytes ?? 0,
                threads: Int64(row.threads ?? 0), cpu: row.cpu ?? 0, energy: row.energy ?? 0,
                gpu: row.gpu ?? 0,
                read_rate: row.disk?.readRate ?? 0, write_rate: row.disk?.writeRate ?? 0,
                has_cpu: row.cpu == nil ? 0 : 1, has_threads: row.threads == nil ? 0 : 1,
                has_energy: row.energy == nil ? 0 : 1, has_gpu: row.gpu == nil ? 0 : 1,
                has_disk: row.disk == nil ? 0 : 1, has_read_rate: row.disk?.readRate == nil ? 0 : 1,
                has_write_rate: row.disk?.writeRate == nil ? 0 : 1, has_bytes: row.bytes == nil ? 0 : 1))
    }

    mutating func encode(_ input: [String: Any]?) -> (Data, MiruiActivity?)? {
        changes.removeAll(keepingCapacity: true)
        names.removeAll(keepingCapacity: true)
        guard var input else { return (Data(), nil) }
        let activity = input["lines"] as? MiruiActivity
        if activity != nil { input.removeValue(forKey: "lines") }
        var next: Table?
        if let current = input["processes"] as? MiruiProcesses, input["page"] as? String == "overview" {
            input.removeValue(forKey: "processes")
            // The process collector can publish the same immutable arrays on
            // successive ticks. Reuse the index without skipping the charts.
            if let previous, previous.source == current {
                input["processDelta"] = ["remove": [], "set": []] as [String: [Int32]]
                next = previous
            } else {
                let rows = current.rows
                if let previous {
                    let removed = previous.rows.keys.filter { rows[$0] == nil }
                    input["processDelta"] = ["remove": removed, "set": []]
                } else {
                    input["processes"] = []
                }
                for (pid, row) in rows where row != previous?.rows[pid] {
                    append(row, pid: pid)
                }
                next = (current, rows)
            }
        } else if let current = input["processes"] as? MiruiProcesses {
            input["processes"] = current.fields
        }
        guard let data = try? JSONSerialization.data(withJSONObject: input),
            data.count + names.count + changes.count * MemoryLayout<PeakmonProcessRow>.stride <= 16_777_216
        else { return nil }
        previous = next
        return (data, activity)
    }
}
