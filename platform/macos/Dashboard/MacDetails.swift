import Foundation
import IOKit

/// Read public model metadata once. Never display the user's computer name.
struct MacDetails {
    static let current = MacDetails()
    let model: String
    let details: String

    private init() {
        let entry = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/product")
        defer { if entry != 0 { IOObjectRelease(entry) } }
        func property(_ key: String) -> String? {
            guard entry != 0,
                let raw = IORegistryEntryCreateCFProperty(entry, key as CFString, nil, 0)?
                    .takeRetainedValue() as? Data
            else { return nil }
            return String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
        let name = property("product-name") ?? "Mac"
        model = name.components(separatedBy: " (").first ?? name
        let chip = property("product-soc-name")
        let process = ProcessInfo.processInfo
        let memory = "\(process.physicalMemory / (1 << 30)) GB"
        let version = process.operatingSystemVersion
        let system = "macOS \(version.majorVersion).\(version.minorVersion)"
        details = [chip, memory, system].compactMap { $0 }.joined(separator: "      ")
    }
}
