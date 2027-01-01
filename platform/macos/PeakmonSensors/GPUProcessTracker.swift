import Dispatch
import Foundation
import IOKit
import PeakmonMetrics

/// Tracks GPU clients by PID without retaining any driver objects.
struct GPUProcessTracker {
    struct Client {
        let id: UInt64
        let pid: Int32
        let name: String
        let queues: Int
        let timeNS: UInt64

        init?(id: UInt64, creator: String, usage: NSArray) {
            guard usage.count > 0, creator.hasPrefix("pid "), let comma = creator.firstIndex(of: ","),
                let pid = Int32(creator[..<comma].dropFirst(4)), pid > 0
            else { return nil }
            var total: UInt64 = 0
            // Read the driver's collections in place. A malformed queue
            // invalidates the client, even if earlier queues were valid.
            for item in usage {
                guard let queue = item as? NSDictionary,
                    let number = queue["accumulatedGPUTime"] as? NSNumber,
                    CFGetTypeID(number) != CFBooleanGetTypeID(),
                    let ns = UInt64(exactly: number)
                else { return nil }
                if queue.count > 1 {
                    // Preserve the string-keyed schema without bridging all values.
                    for key in queue.keyEnumerator() where !(key is NSString) { return nil }
                }
                let (sum, overflow) = total.addingReportingOverflow(ns)
                guard !overflow else { return nil }
                total = sum
            }
            let owner = creator[creator.index(after: comma)...].trimmingCharacters(in: .whitespaces)
            self.id = id
            self.pid = pid
            name = owner.isEmpty ? "PID \(pid)" : owner
            queues = usage.count
            timeNS = total
        }
    }

    private var clients: [Client] = []
    private var previous: [Int32: [Client]] = [:]
    private var sampledAt: UInt64?

    mutating func collect(from accelerators: [io_registry_entry_t]) -> [Int32: ProcessGPUUsage] {
        clients.removeAll(keepingCapacity: true)
        for accelerator in accelerators {
            var children: io_iterator_t = 0
            guard IORegistryEntryGetChildIterator(accelerator, kIOServicePlane, &children) == KERN_SUCCESS
            else { continue }
            defer { IOObjectRelease(children) }
            while case let entry = IOIteratorNext(children), entry != 0 {
                defer { IOObjectRelease(entry) }
                var id: UInt64 = 0
                guard let usage = Self.property(entry, "AppUsage") as? NSArray, usage.count > 0,
                    let creator = Self.property(entry, "IOUserClientCreator") as? String,
                    IORegistryEntryGetRegistryEntryID(entry, &id) == KERN_SUCCESS,
                    let client = Client(id: id, creator: creator, usage: usage)
                else { continue }
                clients.append(client)
            }
        }
        return update(clients, at: DispatchTime.now().uptimeNanoseconds)
    }

    private static func property(_ entry: io_registry_entry_t, _ key: String) -> AnyObject? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }

    mutating func update(_ clients: [Client], at now: UInt64) -> [Int32: ProcessGPUUsage] {
        let current = Dictionary(grouping: clients) { $0.pid }
        defer {
            previous = current
            sampledAt = now
        }
        guard let start = sampledAt, now > start else { return [:] }
        let elapsed = Double(now - start)
        var result = [Int32: ProcessGPUUsage](minimumCapacity: current.count)
        for (pid, group) in current {
            guard let old = previous[pid], let first = group.first,
                let busy = Self.elapsedGPUTime(group, since: old)
            else { continue }
            result[pid] = ProcessGPUUsage(name: first.name, percent: 100 * busy / elapsed)
        }
        return result
    }

    /// A PID can own multiple clients, each with several queues. Rebase on a changed
    /// set of clients, PID reuse, a changed queue count or a counter rollback.
    private static func elapsedGPUTime(_ group: [Client], since old: [Client]) -> Double? {
        guard group.count == old.count else { return nil }
        var busy = 0.0
        for client in group {
            guard let base = old.first(where: { $0.id == client.id }),
                base.queues == client.queues, client.timeNS >= base.timeNS
            else { return nil }
            busy += Double(client.timeNS - base.timeNS)
        }
        return busy
    }
}
