import CPeakmon
import Foundation

/// Content and input rectangles in logical points, before backing-scale conversion.
public struct MiruiLayout: Equatable {
    public let navigation, content, activity, resources, processes: CGRect
    public let sidebar, detail: CGRect
    public let tabs: [CGRect]
    public let headerHeight, gutter: CGFloat

    public static func floatingSize(horizontal: Bool, count: Int) -> CGSize {
        let bounds = peakmon_floating_bounds_v1(horizontal ? 1 : 0, UInt32(clamping: count))
        return CGSize(width: CGFloat(bounds.width), height: CGFloat(bounds.height))
    }

    public init(size: CGSize, chinese: Bool) {
        func length(_ n: CGFloat) -> Int32 {
            n.isFinite ? Int32(max(0, min(32768, n.rounded()))) : 0
        }
        func rect(_ value: PeakmonPane) -> CGRect {
            CGRect(
                x: CGFloat(value.x), y: CGFloat(value.y), width: CGFloat(value.width),
                height: CGFloat(value.height))
        }
        let l = peakmon_mirui_layout_v1(length(size.width), length(size.height), chinese ? 1 : 0)
        navigation = rect(l.navigation)
        tabs = [rect(l.tabs.0), rect(l.tabs.1), rect(l.tabs.2)]
        content = rect(l.content)
        activity = rect(l.activity)
        resources = rect(l.resources)
        processes = rect(l.processes)
        sidebar = rect(l.sidebar)
        detail = rect(l.detail)
        headerHeight = CGFloat(l.header_height)
        gutter = CGFloat(l.gutter)
    }
}
