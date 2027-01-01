import CPeakmon
import Foundation

public enum ThemeSchema {
    public static func contrast(_ a: UInt32, _ b: UInt32) -> Double { peakmon_contrast_v1(a, b) }
    public static let limit = 16_384
    public static func validate(_ data: Data) -> UInt32 {
        guard data.count <= limit else { return 1 }
        return data.withUnsafeBytes {
            peakmon_theme_validate_v1($0.bindMemory(to: UInt8.self).baseAddress, UInt32($0.count))
        }
    }
}
