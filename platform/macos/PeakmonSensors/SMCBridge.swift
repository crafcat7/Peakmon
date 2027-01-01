import Foundation
import IOKit

enum SMCError: Error {
    case openFailed(kern_return_t)
    case callFailed(kern_return_t, command: UInt8)
    case keyNotFound(SMCKey)
    case unsupportedType(SMCKey, type: String)
    case invalidDataSize(SMCKey, size: Int)
    case invalidResponseSize(command: UInt8, size: Int)
}

/// Four ASCII bytes packed in firmware order.
struct SMCKey: Hashable, Sendable {
    let raw: UInt32

    init(_ code: String) {
        precondition(code.utf8.count == 4)
        raw = code.utf8.reduce(0) { ($0 << 8) | UInt32($1) }
    }

    fileprivate init(raw: UInt32) {
        self.raw = raw
    }

    var fourCC: String {
        withUnsafeBytes(of: raw.bigEndian) { String(decoding: $0, as: UTF8.self) }
    }

    static let cpuProximity = SMCKey("TC0P")
    static let gpuProximity = SMCKey("TG0P")
    static let fan0Actual = SMCKey("F0Ac")
    static let fan1Actual = SMCKey("F1Ac")
}

/// The serial queue protects both the connection and its metadata cache.
final class SMCBridge: @unchecked Sendable {
    static let shared = try? SMCBridge()
    static let chip: String = {
        var size = 0
        guard sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0) == 0,
            size > 0, size <= 1024
        else { return "" }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctlbyname("machdep.cpu.brand_string", &bytes, &size, nil, 0) == 0 else { return "" }
        return String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
    }()

    private let connection: io_connect_t
    private let queue = DispatchQueue(label: "com.crafcat7.Peakmon.smc")
    private var metadata: [SMCKey: (size: UInt32, type: String)] = [:]

    private init() throws {
        assert(
            MemoryLayout<SMCParamStruct>.size == 80,
            "SMCParamStruct layout drift — kernel ABI assumes 80 bytes",
        )
        let service = IOServiceGetMatchingService(
            kIOMainPortDefault,
            IOServiceMatching("AppleSMC"),
        )
        guard service != 0 else {
            throw SMCError.openFailed(kIOReturnNotFound)
        }
        defer { IOObjectRelease(service) }

        var conn: io_connect_t = 0
        let kr = IOServiceOpen(service, mach_task_self_, 0, &conn)
        guard kr == kIOReturnSuccess else {
            throw SMCError.openFailed(kr)
        }
        self.connection = conn
    }

    deinit {
        IOServiceClose(connection)
    }

    func hasKey(_ key: SMCKey) -> Bool {
        queue.sync { (try? info(key)) != nil }
    }

    /// Look up the stable type and width once, on the connection queue.
    private func info(_ key: SMCKey) throws -> (size: UInt32, type: String) {
        if let cached = metadata[key] { return cached }
        var input = SMCParamStruct()
        input.key = key.raw
        input.data8 = Command.readKeyInfo
        let result = try call(input).keyInfo
        let info = (result.dataSize, SMCKey(raw: result.dataType).fourCC)
        // Retry malformed metadata on the next poll.
        if result.dataSize > 0, result.dataSize <= 32, result.dataType != 0 {
            metadata[key] = info
        }
        return info
    }

    func readDouble(_ key: SMCKey) throws -> Double {
        try queue.sync {
            let (size, type) = try info(key)
            guard size > 0, size <= 32 else {
                throw SMCError.invalidDataSize(key, size: Int(size))
            }
            var input = SMCParamStruct()
            input.key = key.raw
            input.data8 = Command.readBytes
            input.keyInfo.dataSize = size
            let result = try call(input)
            // Decode the returned bytes in place. Only floats use little-endian order.
            return try withUnsafeBytes(of: result.bytes) { bytes in
                switch (type, size) {
                case ("flt ", 4):
                    let bits = bytes.loadUnaligned(as: UInt32.self).littleEndian
                    return Double(Float(bitPattern: bits))
                case ("ui8 ", 1):
                    return Double(bytes[0])
                case ("ui16", 2):
                    return Double(bytes.loadUnaligned(as: UInt16.self).bigEndian)
                case ("ui32", 4):
                    return Double(bytes.loadUnaligned(as: UInt32.self).bigEndian)
                case ("si16", 2):
                    return Double(bytes.loadUnaligned(as: Int16.self).bigEndian)
                case ("flt ", _), ("ui8 ", _), ("ui16", _), ("ui32", _), ("si16", _):
                    break
                default:
                    guard let format = Self.fixedPointFormats[type] else {
                        throw SMCError.unsupportedType(key, type: type)
                    }
                    guard size == 2 else { break }
                    let raw = bytes.loadUnaligned(as: UInt16.self).bigEndian
                    let value = format.signed ? Double(Int16(bitPattern: raw)) : Double(raw)
                    return value / Double(1 << format.fracBits)
                }
                // Force a metadata refresh after a known type changes width.
                metadata[key] = nil
                throw SMCError.invalidDataSize(key, size: Int(size))
            }
        }
    }

    // Fixed-point values use 16 bits. The last hex digit counts fractional bits.
    private static let fixedPointFormats: [String: (fracBits: Int, signed: Bool)] = [
        "fp1f": (15, false), "fp2e": (14, false), "fp4c": (12, false),
        "fp5b": (11, false), "fp6a": (10, false), "fp79": (9, false),
        "fp88": (8, false), "fpa6": (6, false), "fpc4": (4, false),
        "fpe2": (2, false),
        "sp1e": (14, true), "sp78": (8, true), "sp87": (7, true),
        "sp96": (6, true), "spa5": (5, true), "spb4": (4, true),
        "spf0": (0, true),
    ]

    private enum Command {
        static let readBytes: UInt8 = 5
        static let readKeyInfo: UInt8 = 9
    }

    // AppleSMC user-client selector for a parameter structure exchange.
    private static let kSMCHandleYPCEvent: UInt32 = 2

    private func call(_ input: SMCParamStruct) throws -> SMCParamStruct {
        var inStruct = input
        var outStruct = SMCParamStruct()
        var outSize = MemoryLayout<SMCParamStruct>.size
        let kr = IOConnectCallStructMethod(
            connection,
            Self.kSMCHandleYPCEvent,
            &inStruct,
            MemoryLayout<SMCParamStruct>.size,
            &outStruct,
            &outSize,
        )
        guard kr == kIOReturnSuccess else {
            throw SMCError.callFailed(kr, command: input.data8)
        }
        guard outSize == MemoryLayout<SMCParamStruct>.size else {
            throw SMCError.invalidResponseSize(command: input.data8, size: outSize)
        }
        if outStruct.result == 0x84 {
            // kSMCKeyNotFound — caller-facing.
            throw SMCError.keyNotFound(SMCKey(raw: input.key))
        }
        if outStruct.result != 0 {
            throw SMCError.callFailed(
                kern_return_t(outStruct.result),
                command: input.data8,
            )
        }
        return outStruct
    }
}

/// Keep all ABI fields in order, including unused data and padding.
private struct SMCParamStruct {
    var key: UInt32 = 0
    var vers: SMCVersion = SMCVersion()
    var pLimitData: SMCPLimitData = SMCPLimitData()
    var keyInfo: SMCKeyInfoData = SMCKeyInfoData()
    var padding: UInt16 = 0
    var result: UInt8 = 0
    var status: UInt8 = 0
    var data8: UInt8 = 0
    var data32: UInt32 = 0
    var bytes: SMCByteBuffer = SMCByteBuffer()
}

private struct SMCVersion {
    var major: UInt8 = 0
    var minor: UInt8 = 0
    var build: UInt8 = 0
    var reserved: UInt8 = 0
    var release: UInt16 = 0
}

private struct SMCPLimitData {
    var version: UInt16 = 0
    var length: UInt16 = 0
    var cpuPLimit: UInt32 = 0
    var gpuPLimit: UInt32 = 0
    var memPLimit: UInt32 = 0
}

private struct SMCKeyInfoData {
    var dataSize: UInt32 = 0
    var dataType: UInt32 = 0
    var dataAttributes: UInt8 = 0
}

/// 32-byte inline buffer for SMC key bytes. Modelled as a tuple to
/// preserve the C struct's contiguous layout.
private struct SMCByteBuffer {
    var storage: (
        UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
        UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
        UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
        UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8
    ) = (
        0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0
    )
}
