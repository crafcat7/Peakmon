import CPeakmon
import Foundation

public enum AppRelease {
    // The bundle keeps a numeric marketing version. Cargo supplies the shared channel.
    public static let version: String = {
        let workspace = String(cString: peakmon_version_v1())
        guard let number = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        else { return workspace }
        return number + workspace.drop(while: { $0 != "-" })
    }()

    public static func check() async throws -> URL? {
        let api = URL(string: "https://api.github.com/repos/crafcat7/Peakmon/releases?per_page=30")!
        var request = URLRequest(url: api, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Peakmon", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try newerRelease(in: data, current: version)
    }

    public static func newerRelease(in data: Data, current: String) throws -> URL? {
        guard data.count <= 8 * 1024 * 1024 else { throw URLError(.dataLengthExceedsMaximum) }
        var tag = [UInt8](repeating: 0, count: 128)
        let length = data.withUnsafeBytes { bytes in
            peakmon_update_tag_v1(
                current, bytes.bindMemory(to: UInt8.self).baseAddress, UInt32(bytes.count), &tag, 128)
        }
        guard length >= 0 else { throw URLError(.cannotParseResponse) }
        guard length > 0 else { return nil }
        let name = String(decoding: tag.prefix(Int(length)), as: UTF8.self)
        return URL(string: "https://github.com/crafcat7/Peakmon/releases/tag/")!.appendingPathComponent(name)
    }
}
