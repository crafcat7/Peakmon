import Darwin
import Testing

@testable import PeakmonSensors

struct NetworkCollectorTests {
    private func link(_ index: UInt32, _ rx: UInt64, _ tx: UInt64, packets: UInt64 = 10)
        -> NetworkCollector.Link
    {
        .init(index: index, rx: rx, tx: tx, packetsIn: packets, packetsOut: packets)
    }

    @Test func coversMultipleLinksButNotTunnelsOrLoopback() {
        for name in ["en0", "en19", "awdl0", "llw0", "anri0"] {
            #expect(NetworkCollector.includes(name: name, type: UInt8(IFT_ETHER), flags: IFF_UP))
        }
        #expect(NetworkCollector.includes(name: "bridge0", type: UInt8(IFT_BRIDGE), flags: IFF_UP))
        #expect(NetworkCollector.includes(name: "pdp_ip0", type: UInt8(IFT_CELLULAR), flags: IFF_UP))
        #expect(!NetworkCollector.includes(name: "lo0", type: UInt8(IFT_ETHER), flags: IFF_LOOPBACK))
        #expect(!NetworkCollector.includes(name: "ppp0", type: UInt8(IFT_ETHER), flags: IFF_POINTOPOINT))
        #expect(!NetworkCollector.includes(name: "anpi0", type: UInt8(IFT_ETHER), flags: IFF_UP))
        #expect(!NetworkCollector.includes(name: "utun4", type: UInt8(IFT_ETHER), flags: IFF_UP))
        #expect(!NetworkCollector.includes(name: "other", type: UInt8(IFT_OTHER), flags: IFF_UP))
    }

    @Test func sumsBothDirectionsAndKeepsTheNetworkClock() throws {
        var collector = NetworkCollector()
        let initial = ["en0": link(1, 9_000_000_000, 200), "awdl0": link(2, 10, 400)]
        #expect(collector.observe(initial, atMs: 17) == nil)
        let next = ["awdl0": link(2, 11, 499), "en0": link(1, 9_000_000_200, 205)]
        let pairResult = collector.observe(next, atMs: 1_267)
        let pair = try #require(pairResult)
        #expect(pair.now.atMs - pair.before.atMs == 1_250)
        #expect(pair.now.rx - pair.before.rx == 201)
        #expect(pair.now.tx - pair.before.tx == 104)
        let idleResult = collector.observe(next, atMs: 2_310)
        let idle = try #require(idleResult)
        #expect(idle.now.rx == idle.before.rx && idle.now.tx == idle.before.tx)
    }

    @Test func scopeChangesEmptyReadsAndResetsInvalidateTheInterval() {
        var collector = NetworkCollector()
        let initial = ["en0": link(1, 1024, 41), "en1": link(2, 100, 40)]
        _ = collector.observe(initial, atMs: 0)
        // Aggregate bytes increased, but one of the two interfaces reset.
        let reset = ["en0": link(1, 40, 12), "en1": link(2, 1900, 100)]
        #expect(collector.observe(reset, atMs: 1_000) == nil)
        #expect(collector.observe(reset, atMs: 2_000) != nil)
        #expect(collector.observe(["en0": link(1, 1040, 112)], atMs: 3_000) == nil)
        #expect(collector.observe(["en0": link(3, 2000, 200)], atMs: 4_000) == nil)
        #expect(collector.observe(["en1": link(3, 4000, 300)], atMs: 5_000) == nil)
        #expect(collector.observe([:], atMs: 6_000) == nil)
        #expect(collector.observe(initial, atMs: 7_000) == nil)
    }

    @Test func unwrapsOnlyASupportedCrossingAndNeverCarriesItIntoTheNextInterval() throws {
        let boundary: UInt64 = 1 << 32
        let initial = ["en0": link(1, boundary - 1024, 12)]
        var collector = NetworkCollector()
        _ = collector.observe(initial, atMs: 1_000)
        let pairResult = collector.observe(["en0": link(1, 2048, 21, packets: 14)], atMs: 2_000)
        let pair = try #require(pairResult)
        #expect(pair.now.rx - pair.before.rx == 3072)
        #expect(pair.now.tx - pair.before.tx == 9)
        let nextResult = collector.observe(["en0": link(1, 3072, 33, packets: 16)], atMs: 3_000)
        let next = try #require(nextResult)
        #expect(next.now.rx - next.before.rx == 1024)
        for packets: UInt64 in [0, 10] {
            var reset = NetworkCollector()
            _ = reset.observe(initial, atMs: 0)
            #expect(reset.observe(["en0": link(1, 2048, 21, packets: packets)], atMs: 1_000) == nil)
        }
    }

    @Test func rejectsMalformedRouteMessages() {
        let cases: [[UInt8]] = [[0], [0, 0, 0, 0], [6, 0, 0, 0], [4, 0, 0, UInt8(RTM_IFINFO2)]]
        for bytes in cases {
            #expect(throws: CollectorError.self) {
                _ = try bytes.withUnsafeBytes { try NetworkCollector.parse($0) }
            }
        }
    }

    @Test func nativeLinksHaveStableNamesAndCounters() throws {
        let links = try NetworkCollector.routeCounters()
        #expect(!links.isEmpty)
        #expect(links.allSatisfy { !$0.key.isEmpty && $0.value.index > 0 })
        #expect(links.keys.allSatisfy { !$0.hasPrefix("lo") && !$0.hasPrefix("utun") })
    }
}
