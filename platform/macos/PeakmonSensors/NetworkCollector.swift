import Darwin

/// Read one record per link, independent of the default route or the number
/// of IPv4/IPv6 addresses. The shared engine divides by the actual interval.
package struct NetworkCollector: Sendable {
    package struct Sample: Sendable {
        package let atMs: UInt64
        package let rx: UInt64
        package let tx: UInt64
    }

    struct Link: Sendable {
        let index: UInt32
        let rx: UInt64
        let tx: UInt64
        let packetsIn: UInt64
        let packetsOut: UInt64
    }

    private var buffer: [UInt8] = []
    private var previous: (atMs: UInt64, links: [String: Link])?

    package init() {}

    package mutating func counters() throws -> (before: Sample, now: Sample)? {
        do {
            let links = try Self.routeCounters(into: &buffer)
            return observe(links, atMs: clock_gettime_nsec_np(CLOCK_MONOTONIC) / 1_000_000)
        } catch {
            previous = nil
            throw error
        }
    }

    // Rebase on scope changes and failed reads. Check each interface before
    // summing so a growing link cannot conceal a reset on another one.
    mutating func observe(
        _ links: [String: Link], atMs: UInt64
    ) -> (before: Sample, now: Sample)? {
        defer { previous = links.isEmpty ? nil : (atMs, links) }
        guard let previous, !links.isEmpty, previous.links.count == links.count else { return nil }
        var rx: UInt64 = 0
        var tx: UInt64 = 0
        var oldRx: UInt64 = 0
        var oldTx: UInt64 = 0
        for (name, current) in links {
            guard let old = previous.links[name], current.index == old.index,
                current.packetsIn >= old.packetsIn, current.packetsOut >= old.packetsOut
            else { return nil }
            guard let received = Self.adjusted(current.rx, old.rx, current.packetsIn > old.packetsIn),
                let sent = Self.adjusted(current.tx, old.tx, current.packetsOut > old.packetsOut),
                received <= UInt64.max - rx, sent <= UInt64.max - tx
            else { return nil }
            oldRx += old.rx
            oldTx += old.tx
            rx += received
            tx += sent
        }
        return (
            Sample(atMs: previous.atMs, rx: oldRx, tx: oldTx),
            Sample(atMs: atMs, rx: rx, tx: tx)
        )
    }

    static func includes(name: String, type: UInt8, flags: Int32) -> Bool {
        // Match the host's link counters, including peer-to-peer Wi-Fi
        // and bridges. Exclude internal ANPI links and tunnel/loopback copies.
        guard flags & (IFF_LOOPBACK | IFF_POINTOPOINT) == 0,
            !name.hasPrefix("anpi"), !name.hasPrefix("utun")
        else { return false }
        return type == IFT_ETHER || type == IFT_CELLULAR || type == IFT_BRIDGE
    }

    // macOS 27.3 can return only the lower 32 bits in 1 KiB steps even
    // in if_data64. A packet rollback is a reset, never a wrap. Do not use
    // ifi_lastchange as a generation: its reported time can shift every poll.
    private static func adjusted(_ value: UInt64, _ prior: UInt64, _ advanced: Bool) -> UInt64? {
        if value >= prior { return value }
        guard advanced, (1 << 31...UInt64(UInt32.max)).contains(prior),
            value < 1 << 31, prior.isMultiple(of: 1024), value.isMultiple(of: 1024)
        else { return nil }
        return value + (1 << 32)
    }

    static func routeCounters() throws -> [String: Link] {
        var buffer: [UInt8] = []
        return try routeCounters(into: &buffer)
    }

    private static func routeCounters(into buffer: inout [UInt8]) throws -> [String: Link] {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        // Reuse the result buffer. Query a new size only at startup or after
        // the kernel reports that the interface list has grown.
        for attempt in 0..<2 {
            var size = buffer.count
            if buffer.isEmpty || attempt > 0 {
                guard sysctl(&mib, u_int(mib.count), nil, &size, nil, 0) == 0 else {
                    throw CollectorError.sysctlFailed(errno)
                }
                guard size > 0 else { return [:] }
                buffer = [UInt8](repeating: 0, count: size)
            }
            let status = buffer.withUnsafeMutableBytes { bytes in
                sysctl(&mib, u_int(mib.count), bytes.baseAddress, &size, nil, 0)
            }
            if status != 0 {
                guard errno == ENOMEM else { throw CollectorError.sysctlFailed(errno) }
                continue
            }
            guard size <= buffer.count else { throw CollectorError.sysctlFailed(EINVAL) }
            return try buffer.withUnsafeBytes { bytes in
                try parse(UnsafeRawBufferPointer(rebasing: bytes[..<size]))
            }
        }
        throw CollectorError.sysctlFailed(ENOMEM)
    }

    static func parse(_ bytes: UnsafeRawBufferPointer) throws -> [String: Link] {
        var links = [String: Link](minimumCapacity: 8)
        var offset = 0
        while offset < bytes.count {
            guard bytes.count - offset >= 4 else { throw CollectorError.sysctlFailed(EINVAL) }
            let length = Int(bytes.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
            guard length >= 4, length <= bytes.count - offset else {
                throw CollectorError.sysctlFailed(EINVAL)
            }
            defer { offset += length }
            guard bytes[offset + 3] == RTM_IFINFO2 else { continue }
            guard length >= MemoryLayout<if_msghdr2>.size else { throw CollectorError.sysctlFailed(EINVAL) }
            let header = bytes.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
            let stats = header.ifm_data
            // NET_RT_IFLIST2 appends the interface's sockaddr_dl. Read only
            // its name, without a second network query or an address lookup.
            let start = offset + MemoryLayout<if_msghdr2>.size
            let end = offset + length
            guard header.ifm_addrs & RTA_IFP != 0, end - start >= MemoryLayout<sockaddr_dl>.size
            else { throw CollectorError.sysctlFailed(EINVAL) }
            let link = bytes.loadUnaligned(fromByteOffset: start, as: sockaddr_dl.self)
            let first = start + MemoryLayout<sockaddr_dl>.offset(of: \.sdl_data)!
            let last = first + Int(link.sdl_nlen)
            guard link.sdl_family == AF_LINK, first < last,
                last <= start + Int(link.sdl_len), start + Int(link.sdl_len) <= end
            else { throw CollectorError.sysctlFailed(EINVAL) }
            let name = String(decoding: bytes[first..<last], as: UTF8.self)
            guard includes(name: name, type: stats.ifi_type, flags: header.ifm_flags) else { continue }
            links[name] = Link(
                index: UInt32(header.ifm_index),
                rx: stats.ifi_ibytes, tx: stats.ifi_obytes,
                packetsIn: stats.ifi_ipackets, packetsOut: stats.ifi_opackets)
        }
        return links
    }
}
