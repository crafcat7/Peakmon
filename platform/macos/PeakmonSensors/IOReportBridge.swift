import Foundation

/// Dynamically bind display counters so missing IOReport symbols disable
/// frame-rate collection without preventing application launch.
final class IOReportBridge {
    enum BridgeError: Error {
        case dylibMissing(path: String)
        case symbolMissing(name: String)
        case groupEmpty(group: String)
        case subscribeFailed(group: String)
        case sampleFailed
    }

    // C function pointers resolved once at init.
    private typealias FnCopyGroup = @convention(c) (
        CFString, CFString?, UInt64, UInt64, UInt64
    ) -> Unmanaged<CFMutableDictionary>?
    private typealias FnCreateSub = @convention(c) (
        UnsafeRawPointer?,
        CFMutableDictionary?,
        UnsafeMutablePointer<Unmanaged<CFMutableDictionary>?>,
        UInt64,
        CFTypeRef?
    ) -> Unmanaged<AnyObject>?
    private typealias FnCreateSamples = @convention(c) (
        AnyObject?, CFMutableDictionary?, CFTypeRef?
    ) -> Unmanaged<CFDictionary>?
    private typealias FnDelta = @convention(c) (
        CFDictionary, CFDictionary, CFTypeRef?
    ) -> Unmanaged<CFDictionary>?
    private typealias FnChannelString = @convention(c) (CFDictionary) -> Unmanaged<CFString>?
    private typealias FnSimpleVal = @convention(c) (CFDictionary, Int32) -> Int64

    private let createSamples: FnCreateSamples
    private let createDelta: FnDelta
    private let getGroup: FnChannelString
    private let getName: FnChannelString
    private let getUnit: FnChannelString
    private let simpleVal: FnSimpleVal
    private let library: IOReportLibraryHandle

    // Subscription state — retained for the lifetime of the bridge.
    private var subscription: AnyObject?
    private var subscribedChannels: CFMutableDictionary?
    private let groupName: String

    /// Resolve symbols, copy the channel list for `group`, and create a
    /// long-lived subscription. Throws `BridgeError` on any failure.
    init(group: String, subGroup: String? = nil) throws {
        let path = "/usr/lib/libIOReport.dylib"
        let library = try IOReportLibraryHandle(path: path)
        self.library = library

        func resolve<T>(_ name: String, _ type: T.Type) throws -> T {
            guard let raw = dlsym(library.raw, name) else {
                throw BridgeError.symbolMissing(name: name)
            }
            return unsafeBitCast(raw, to: type)
        }

        let copyGroup: FnCopyGroup = try resolve(
            "IOReportCopyChannelsInGroup", FnCopyGroup.self,
        )
        let createSub: FnCreateSub = try resolve(
            "IOReportCreateSubscription", FnCreateSub.self,
        )
        self.createSamples = try resolve(
            "IOReportCreateSamples", FnCreateSamples.self,
        )
        self.createDelta = try resolve(
            "IOReportCreateSamplesDelta", FnDelta.self,
        )
        self.getGroup = try resolve(
            "IOReportChannelGetGroup", FnChannelString.self,
        )
        self.getName = try resolve(
            "IOReportChannelGetChannelName", FnChannelString.self,
        )
        self.getUnit = try resolve(
            "IOReportChannelGetUnitLabel", FnChannelString.self,
        )
        self.simpleVal = try resolve(
            "IOReportSimpleGetIntegerValue", FnSimpleVal.self,
        )

        self.groupName = group
        guard let rawChannels = copyGroup(group as CFString, subGroup.map { $0 as CFString }, 0, 0, 0) else {
            throw BridgeError.groupEmpty(group: group)
        }
        let channels = rawChannels.takeRetainedValue()

        var out: Unmanaged<CFMutableDictionary>?
        guard let sub = createSub(nil, channels, &out, 0, nil) else {
            out?.release()
            throw BridgeError.subscribeFailed(group: group)
        }
        self.subscription = sub.takeRetainedValue()
        // `out` is populated with the (possibly filtered) channel set
        // the kernel actually subscribed us to. We must reuse exactly
        // this dictionary in every subsequent `createSamples` call.
        guard let subscribed = out?.takeRetainedValue() else {
            throw BridgeError.subscribeFailed(group: group)
        }
        self.subscribedChannels = subscribed
    }

    deinit {
        // Subscription cleanup must run while its library is still loaded.
        subscribedChannels = nil
        subscription = nil
    }

    /// Capture an instantaneous counter snapshot. Cheap (~1 ms) — call
    /// at the scheduler's normal cadence.
    func snapshot() throws -> Snapshot {
        guard let raw = createSamples(subscription, subscribedChannels, nil) else {
            throw BridgeError.sampleFailed
        }
        return Snapshot(
            dictionary: raw.takeRetainedValue(),
            library: library,
            createDelta: createDelta,
            getGroup: getGroup,
            getName: getName,
            getUnit: getUnit,
            simpleVal: simpleVal,
        )
    }

    /// Reports the group name passed at init, for diagnostics.
    var group: String { groupName }
}

extension IOReportBridge {
    /// Wraps the raw `IOReportChannels` dictionary returned by either a
    /// raw `IOReportCreateSamples` or a delta call. Use
    /// `delta(against:)` to convert two adjacent snapshots into a flat
    /// list of per-channel integer values.
    struct Snapshot {
        fileprivate let dictionary: CFDictionary
        // Snapshots can outlive their originating bridge. Their bound
        // function pointers remain valid until the last snapshot is released.
        fileprivate let library: IOReportLibraryHandle
        fileprivate let createDelta: (CFDictionary, CFDictionary, CFTypeRef?)
            -> Unmanaged<CFDictionary>?
        fileprivate let getGroup: (CFDictionary) -> Unmanaged<CFString>?
        fileprivate let getName: (CFDictionary) -> Unmanaged<CFString>?
        fileprivate let getUnit: (CFDictionary) -> Unmanaged<CFString>?
        fileprivate let simpleVal: (CFDictionary, Int32) -> Int64

        /// Compute per-channel deltas between `previous` and `self`.
        /// The order is `(previous, self)` so values are non-negative
        /// for monotonic counters. Returns an empty array on any
        /// internal failure (callers degrade gracefully).
        func delta(against previous: Snapshot) -> [Reading] {
            guard let raw = createDelta(previous.dictionary, dictionary, nil) else {
                return []
            }
            let delta = raw.takeRetainedValue()
            return readings(in: delta)
        }

        private func readings(in dict: CFDictionary) -> [Reading] {
            let key = "IOReportChannels" as CFString
            let ptr = CFDictionaryGetValue(
                dict, Unmanaged.passUnretained(key).toOpaque(),
            )
            guard let ptr else { return [] }
            let array = unsafeBitCast(ptr, to: CFArray.self)
            let count = CFArrayGetCount(array)
            var out: [Reading] = []
            out.reserveCapacity(count)
            for index in 0..<count {
                let itemPtr = CFArrayGetValueAtIndex(array, index)
                let item = unsafeBitCast(itemPtr, to: CFDictionary.self)
                let group = getGroup(item)?.takeUnretainedValue() as String? ?? ""
                let name = getName(item)?.takeUnretainedValue() as String? ?? ""
                let unit = getUnit(item)?.takeUnretainedValue() as String? ?? ""
                let value = simpleVal(item, 0)
                out.append(Reading(group: group, channel: name, unit: unit, value: value))
            }
            return out
        }
    }

    struct Reading {
        let group: String
        let channel: String
        let unit: String
        let value: Int64
    }
}

private final class IOReportLibraryHandle {
    let raw: UnsafeMutableRawPointer

    init(path: String) throws {
        guard let handle = dlopen(path, RTLD_LAZY) else {
            throw IOReportBridge.BridgeError.dylibMissing(path: path)
        }
        raw = handle
    }

    deinit {
        dlclose(raw)
    }
}
