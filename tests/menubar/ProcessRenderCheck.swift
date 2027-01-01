import CoreGraphics
import PeakmonBridge

extension PopCoverCheck {
    static func checkProcessRendering() {
        let size = CGSize(width: 1000, height: 720)
        for scale in [1, 2] {
            for disk in [false, true] {
                let scene = MiruiScene()
                let columns =
                    disk
                    ? ["pid", "read", "written", "readRate", "writeRate"]
                    : ["pid", "cpu", "gpu", "energy", "bytes", "threads"]
                let first: [String: Any] = [
                    "name": "编译工具", "pid": 93528, "cpu": 312.4, "gpu": 0.0, "energy": 12.3,
                    "bytes": 5_452_918_784, "memory": "5.45 GB", "threads": 317,
                    "read": 0, "written": 1_414_520, "readRate": 1024,
                    "display": ["read": "0 字节", "written": "1.41 MB", "readRate": "1,024 bytes/s"],
                ]
                let other: [String: Any] = ["name": "Music", "pid": 765, "cpu": 0.1, "written": 0]
                var input: [String: Any] = [
                    "page": "overview", "native": true, "diskTable": disk, "processes": [first, other],
                ]
                let frame = SceneCheckFrame(scene, input, size: size, scale: scale)
                let name = frame.hit("sort:name")
                let row = CGRect(x: name.minX, y: name.maxY + 2, width: name.width, height: 29)
                for key in columns {
                    let heading = frame.hit("sort:" + key)
                    require(
                        frame.hasInk(
                            CGRect(
                                x: heading.minX + 3, y: row.minY, width: heading.width - 3, height: row.height
                            )))
                    require(!frame.hasInk(CGRect(x: heading.minX, y: row.minY, width: 2, height: row.height)))
                }
                require(frame.hasInk(row))
                require(frame.click("sort:pid", in: scene).isEmpty)
                let descending = SceneCheckFrame(scene, nil, size: size, scale: scale)
                require(descending.region(row) == frame.region(row))
                require(descending.click("sort:pid", in: scene).isEmpty)
                let ascending = SceneCheckFrame(scene, nil, size: size, scale: scale)
                require(ascending.region(row) != frame.region(row))
                require(ascending.click("search", in: scene).isEmpty)
                scene.event("marked", text: "编")
                scene.event("input", text: "编译")
                let filtered = SceneCheckFrame(scene, nil, size: size, scale: scale)
                require(scene.searching && scene.query == "编译")
                require(filtered.region(row) == frame.region(row))
                scene.event("key", text: "SelectAll")
                scene.event("input", text: "765")
                let pid = SceneCheckFrame(scene, nil, size: size, scale: scale)
                require(scene.query == "765" && pid.region(row) == ascending.region(row))
                require(pid.click("clear", in: scene).isEmpty && scene.query.isEmpty)
                input["dark"] = true
                let dark = SceneCheckFrame(scene, input, size: size, scale: scale)
                require(dark.region(row) != ascending.region(row))
            }
        }
        print("mirui process columns, missing values, sorting, localized units, search by PID and IME passed")
    }
}
