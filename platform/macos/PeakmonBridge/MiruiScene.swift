import CPeakmon
import CoreGraphics
import Foundation
import IOSurface
import QuartzCore

public struct MiruiHit: Decodable, Equatable {
    public let action, label: String
    private let bounds: [Int]
    public var rect: CGRect {
        guard bounds.count == 4 else { return .zero }
        return CGRect(x: bounds[0], y: bounds[1], width: bounds[2], height: bounds[3])
    }
}

/// One main-thread owner per window. The renderer only borrows presentation
/// storage while its IOSurface is locked. Core Animation owns displayed frames.
public final class MiruiScene {
    private let handle: OpaquePointer
    private var snapshots = SceneSnapshots()
    private struct Target {
        let surface: IOSurface
        var generation: UInt64 = 0
    }
    private var targets: [Target] = []
    private var current: IOSurface?
    private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    public private(set) var statusWidth = 0
    public private(set) var material = CGRect.zero
    public private(set) var animating = false
    public private(set) var searching = false
    public private(set) var selection = NSRange()
    public init() { handle = peakmon_scene_new_v1() }
    deinit { peakmon_scene_free_v1(handle) }

    private var now: UInt64 { DispatchTime.now().uptimeNanoseconds / 1_000_000 }

    public var hits: [MiruiHit] { regions(peakmon_scene_hits_v1(handle)) }
    public var readouts: [MiruiHit] { regions(peakmon_scene_readouts_v1(handle)) }

    private func regions(_ raw: UnsafePointer<CChar>?) -> [MiruiHit] {
        guard let raw else { return [] }
        return (try? JSONDecoder().decode([MiruiHit].self, from: Data(bytes: raw, count: strlen(raw)))) ?? []
    }

    public var query: String { String(cString: peakmon_scene_query_v1(handle)) }

    @discardableResult public func event(_ kind: String, x: Int = 0, y: Int = 0, text: String = "") -> String
    {
        String(
            cString: peakmon_scene_event_v1(handle, kind, Int32(clamping: x), Int32(clamping: y), text, now))
    }

    private func update(_ input: [String: Any]?, _ size: CGSize, _ scale: Int)
        -> (bytes: UnsafePointer<UInt8>, width: Int, height: Int)?
    {
        guard (1...2).contains(scale), let w = Int32(exactly: size.width.rounded()),
            let h = Int32(exactly: size.height.rounded()), w > 0, h > 0
        else { return nil }
        guard let (snapshot, activity) = snapshots.encode(input) else { return nil }
        let frame = snapshot.withUnsafeBytes { ptr in
            let base = ptr.bindMemory(to: UInt8.self).baseAddress
            let points = activity?.points ?? []
            return peakmon_scene_render_live_v1(
                handle, base, UInt32(ptr.count), w, h, Int32(scale), now,
                points, UInt32(points.count), snapshots.changes, UInt32(snapshots.changes.count),
                snapshots.names, UInt32(snapshots.names.count))
        }
        guard let bytes = frame.rgba else {
            snapshots = SceneSnapshots()
            return nil
        }
        statusWidth = Int(frame.status_width)
        material = CGRect(
            x: Int(frame.x), y: Int(frame.y), width: Int(frame.width), height: Int(frame.height))
        searching = frame.searching != 0
        selection = NSRange(location: Int(frame.caret), length: Int(frame.selection))
        animating = frame.animating != 0
        return (bytes, Int(w) * scale, Int(h) * scale)
    }

    /// Snapshots outlive subsequent renders.
    public func render(input: [String: Any]? = nil, size: CGSize, scale: Int) -> CGImage? {
        guard let (bytes, width, height) = update(input, size, scale) else { return nil }
        return image(bytes, width, height)
    }

    /// Only copy the final template. A resize invalidates the borrowed pixels
    /// from the measuring pass, but can replay the same retained Rust snapshot.
    public func renderStatus(_ fields: [[String: String]], scale: Int) -> CGImage? {
        guard !fields.isEmpty else { return nil }
        let size = CGSize(width: statusWidth > 0 ? statusWidth : 64 * fields.count, height: 20)
        guard var frame = update(["page": "status", "status": fields], size, scale), statusWidth > 0
        else { return nil }
        if frame.width != statusWidth * scale {
            guard let resized = update(nil, CGSize(width: statusWidth, height: 20), scale),
                resized.width == statusWidth * scale
            else { return nil }
            frame = resized
        }
        // Only this page draws black on transparent black. Every pixel is
        // [0, 0, 0, A], already valid premultiplied BGRA even at glyph edges.
        let bgra = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        return image(frame.bytes, frame.width, frame.height, bitmapInfo: CGBitmapInfo(rawValue: bgra))
    }

    private func image(
        _ bytes: UnsafePointer<UInt8>, _ width: Int, _ height: Int,
        bitmapInfo: CGBitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue)
    ) -> CGImage? {
        guard let data = CFDataCreate(nil, bytes, width * height * 4),
            let provider = CGDataProvider(data: data)
        else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: width * 4, space: colorSpace,
            bitmapInfo: bitmapInfo,
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    /// Only use free buffers of the current size. A displayed target is
    /// excluded even before the Core Animation transaction has committed.
    private func acquire(_ width: Int, _ height: Int) -> Int? {
        if let first = targets.first?.surface, first.width != width || first.height != height {
            targets.removeAll()
        }
        if let free = targets.firstIndex(where: { $0.surface !== current && !$0.surface.isInUse }) {
            return free
        }
        guard targets.count < 3,
            let surface = IOSurface(properties: [
                .width: width, .height: height, .bytesPerElement: 4, .pixelFormat: 0x4247_5241,  // BGRA
            ])
        else { return nil }
        if let profile = colorSpace.copyPropertyList() {
            IOSurfaceSetValue(surface, kIOSurfaceColorSpace, profile)
        }
        targets.append(Target(surface: surface))
        return targets.count - 1
    }

    private func write(_ index: Int) -> IOSurface? {
        let surface = targets[index].surface
        guard surface.lock(options: [], seed: nil) == 0 else { return nil }
        let generation = peakmon_scene_present_bgra_v1(
            handle, surface.baseAddress.assumingMemoryBound(to: UInt8.self),
            surface.allocationSize, surface.bytesPerRow, targets[index].generation)
        guard surface.unlock(options: [], seed: nil) == 0, generation != 0 else {
            targets.remove(at: index)
            return nil
        }
        targets[index].generation = generation
        return surface
    }

    /// Present to this scene's single backing layer. When all slots are busy,
    /// take an independent snapshot instead of blocking or reusing live pixels.
    @MainActor public func present(to layer: CALayer, input: [String: Any]?, size: CGSize, scale: Int) -> Bool
    {
        guard let (bytes, width, height) = update(input, size, scale) else { return false }
        let target = acquire(width, height).flatMap(write)
        let contents: AnyObject
        if let target {
            contents = target
        } else if let snapshot = image(bytes, width, height) {
            contents = snapshot
        } else {
            return false
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if layer.contentsScale != CGFloat(scale) { layer.contentsScale = CGFloat(scale) }
        layer.contents = contents
        CATransaction.commit()
        current = target
        return true
    }
}
