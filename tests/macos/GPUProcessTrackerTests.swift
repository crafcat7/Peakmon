import Foundation
import Testing

@testable import PeakmonSensors

struct GPUProcessTrackerTests {
    private typealias Client = GPUProcessTracker.Client

    private func client(_ id: UInt64, _ times: [UInt64], owner: Int = 12) -> Client {
        Client(
            id: id, creator: "pid \(owner), Demo, Helper",
            usage: times.map { ["accumulatedGPUTime": $0] } as NSArray
        )!
    }

    @Test func combinesAllQueuesAndClientsByPIDUsingActualTime() {
        var tracker = GPUProcessTracker()
        let first = [client(1, [50, 75]), client(2, [100]), client(3, [100], owner: 13)]
        #expect(tracker.update(first, at: 50).isEmpty)
        let next = [client(2, [125]), client(1, [100, 100]), client(3, [100], owner: 13)]
        let rates = tracker.update(next, at: 450)
        #expect(rates[12]?.name == "Demo, Helper")
        #expect(rates[12]?.percent == 25)
        #expect(rates[13]?.percent == 0)
        #expect(rates.count == 2)
    }

    @Test func rebasesWhenTheOwnerOrQueuesChangeOrTheCounterRollsBack() {
        var tracker = GPUProcessTracker()
        #expect(tracker.update([client(5, [10])], at: 100).isEmpty)
        #expect(tracker.update([client(6, [2000])], at: 200).isEmpty)
        #expect(tracker.update([client(6, [2000, 80])], at: 300).isEmpty)
        #expect(tracker.update([client(6, [10, 10])], at: 400).isEmpty)
        #expect(tracker.update([client(6, [20, 10])], at: 500)[12]?.percent == 10)
        #expect(tracker.update([client(6, [20, 20], owner: 89)], at: 600).isEmpty)
        #expect(tracker.update([], at: 700).isEmpty)
        #expect(tracker.update([client(6, [50, 50], owner: 89)], at: 800).isEmpty)
    }

    @Test func invalidIntervalAndMissingClientsAreNotZero() {
        var tracker = GPUProcessTracker()
        let sample = [client(1, [0]), client(2, [50])]
        _ = tracker.update(sample, at: 100)
        #expect(tracker.update(sample, at: 100).isEmpty)
        #expect(tracker.update(sample, at: 80).isEmpty)
        #expect(tracker.update([client(1, [100])], at: 200).isEmpty)
        #expect(tracker.update([client(1, [100])], at: 300)[12]?.percent == 0)
    }

    @Test func aChangedClientRebasesOnlyItsOwner() {
        var tracker = GPUProcessTracker()
        let initial = [client(1, [10]), client(2, [20]), client(3, [30], owner: 9)]
        _ = tracker.update(initial, at: 100)
        let changed = [client(1, [20]), client(4, [30]), client(3, [40], owner: 9)]
        let interim = tracker.update(changed, at: 200)
        #expect(interim[12] == nil)
        #expect(interim[9]?.percent == 10)
        let reordered = [client(4, [110]), client(1, [100])]
        #expect(tracker.update(reordered, at: 300)[12]?.percent == 160)
    }

    @Test func driverCollectionsRequireEveryQueueToBeAStringKeyedDictionary() throws {
        let creator = "pid 17, Demo"
        let queue: NSDictionary = ["accumulatedGPUTime": UInt64.max, "extra": "metadata"]
        let usage: NSArray = [queue, ["accumulatedGPUTime": 0]]
        let sample = try #require(Client(id: 2, creator: creator, usage: usage))
        #expect(sample.queues == 2)
        #expect(sample.timeNS == UInt64.max)
        let malformed: NSDictionary = ["accumulatedGPUTime": 0, 1: "unexpected key"]
        for bad: Any in [NSNull(), "invalid", malformed] {
            #expect(Client(id: 2, creator: creator, usage: [queue, bad]) == nil)
        }
    }

    @Test func rejectsIncompleteOrInvalidDriverData() {
        let creator = "pid 17, Demo"
        for invalid: Any in [false, -1, "100", 0.1, Double.infinity, Double.nan] {
            #expect(Client(id: 1, creator: creator, usage: [["accumulatedGPUTime": invalid]]) == nil)
        }
        #expect(Client(id: 1, creator: creator, usage: []) == nil)
        #expect(Client(id: 1, creator: creator, usage: [NSDictionary()]) == nil)
        let valid = ["accumulatedGPUTime": 123]
        #expect(Client(id: 1, creator: creator, usage: [valid, NSDictionary()]) == nil)
        #expect(Client(id: 1, creator: creator, usage: [valid, ["accumulatedGPUTime": UInt64.max]]) == nil)
        for bad in ["", "pid -2, Demo", "pid 0, Demo", "Demo", "pid 77", "pid 4294967296, Demo"] {
            #expect(Client(id: 1, creator: bad, usage: [valid]) == nil)
        }
    }

    @Test func resettingOnlyProcessDemandRequiresTwoFreshReadings() async {
        let gpu = GPUCollector()
        #expect(await gpu.collectProcesses().isEmpty)
        _ = await gpu.collectProcesses()
        await gpu.resetProcesses()
        #expect(await gpu.collectProcesses().isEmpty)
        await gpu.reset()
        #expect(await gpu.collectProcesses().isEmpty)
    }
}
