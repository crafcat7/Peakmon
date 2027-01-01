import Foundation
import PeakmonBridge
import PeakmonSensors

/// Exercise the actual Swift → C → Rust → Swift ABI, independently of the SwiftPM unit tests.
@main
struct CPUBridgeCheck {
    static func require(_ condition: Bool, line: UInt = #line) {
        guard condition else {
            FileHandle.standardError.write(Data("CPU bridge check failed at line \(line).\n".utf8))
            exit(1)
        }
    }

    static func main() async throws {
        let stream = CPUStream(maxAgeMs: 1000)
        let base = CPUTicks(user: 4_294_967_295, system: 30, idle: 25, nice: 11)
        let busy = CPUTicks(user: base.user + 600, system: 70, idle: 378, nice: 18)
        let first = stream.push(base, atMs: 0)
        require(first.revision == 1 && first.state == .warmingUp)
        require(first.percent == nil && first.sampledAtMs == nil && first.menuBar == "—")
        require(first.trend.isEmpty && first.summary == nil)

        let next = stream.push(busy, atMs: 500)
        require(next.revision == 2 && next.state == .ready && next.sampledAtMs == 500)
        require(next.percent == 64.7 && next.menuBar == "65%")
        require(next.popCover == "64.7%" && next.dashboard == "64.7%")
        require(next.trend.count == 1 && next.trend[0].ageMs == 0 && next.trend[0].percent == 64.7)
        let point = next.trend[0]
        require(point.user == 60.7 && point.system == 4.0 && point.idle == 35.3)
        let cached = stream.push(busy, atMs: 1500)
        require(cached.state == .ready && cached.sampledAtMs == 500)
        require(cached.trend.count == 1 && cached.trend[0].ageMs == 1000)
        let stale = stream.push(busy, atMs: 1501)
        require(stale.state == .stale && stale.percent == nil && stale.dashboard == "—")
        let missing = stream.push(nil, atMs: 1600)
        require(missing.state == .unavailable && missing.percent == nil && missing.popCover == "—")

        require(stream.push(base, atMs: 1700).state == .warmingUp)
        let idle = CPUTicks(user: base.user, system: base.system, idle: base.idle + 10, nice: base.nice)
        let zero = stream.push(idle, atMs: 1800)
        require(zero.state == .ready && zero.percent == 0 && zero.menuBar == "0%")
        require(zero.dashboard == "0.0%" && zero.popCover == "0.0%")
        require(zero.trend.count == 2 && zero.trend[0].ageMs == 1300)
        require(zero.trend[1].startsSegment && zero.trend[1].percent == 0)
        require(zero.summary?.minimum == 0 && zero.summary?.maximum == 64.7 && zero.summary?.average == 32.35)
        stream.reset()
        require(stream.push(busy, atMs: 1900).state == .warmingUp)
        for i in UInt64(1)...63 {
            let ticks = CPUTicks(user: busy.user + i, system: 70, idle: busy.idle + i, nice: 18)
            let frame = stream.push(ticks, atMs: 1900 + i * 1000)
            require(frame.trend.count == min(Int(i), 61))
            require(frame.trend.first?.ageMs == min((i - 1) * 1000, CPUFrame.trendWindowMs))
            require(frame.trend.last?.percent == 50 && frame.trend.last?.ageMs == 0)
            require(
                frame.trend.last?.user == 50 && frame.trend.last?.system == 0 && frame.trend.last?.idle == 50)
        }
        print("CPU bridge: fixed intervals passed")

        let host = MachCPUCollector()
        let live = CPUStream(maxAgeMs: 2000)
        let previous = try host.read()
        let start = DispatchTime.now().uptimeNanoseconds
        let baseline = live.push(previous, atMs: 0)
        require(baseline.state == .warmingUp && baseline.menuBar == "—")
        for _ in 0..<6 {
            try await Task.sleep(for: .milliseconds(500))
            let current = try host.read()
            let elapsed = (DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
            require(elapsed >= 500)
            let frame = live.push(current, atMs: elapsed)
            if current == previous {
                require(frame.state == .warmingUp)
                continue
            }
            // Independent check using the change in the idle fraction.
            let total = { (t: CPUTicks) in Double(t.user + t.system + t.nice + t.idle) }
            let delta = total(current) - total(previous)
            let idleDelta = Double(current.idle) - Double(previous.idle)
            require(delta > 0 && idleDelta >= 0)
            let expected = 100 * (1 - idleDelta / delta)
            require(frame.state == .ready && frame.sampledAtMs == elapsed)
            require(abs((frame.percent ?? -1) - expected) < 1e-10)
            require(frame.menuBar != "—" && frame.popCover == frame.dashboard)
            require(
                frame.trend.count == 1 && frame.trend[0].ageMs == 0 && frame.trend[0].percent == frame.percent
            )
            print("CPU bridge: live Mach interval passed (\(frame.dashboard))")
            return
        }
        require(false)
    }
}
