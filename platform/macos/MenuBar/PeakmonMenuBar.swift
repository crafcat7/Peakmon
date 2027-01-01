import AppKit
import Darwin
import PeakmonBridge

@main
@MainActor
final class PeakmonMenuBar: NSObject, NSApplicationDelegate {
    private var desktop: CPUDesktop?
    private var sampling: Task<Void, Never>?
    private let feed = DesktopFeed(database: ThemeRegistry.directory.appending(path: "history-v2.sqlite"))
    private lazy var schedule = MenuBarSchedule(
        poll: { [weak self] in self?.poll(at: $0) },
        expire: { [weak self] in self?.desktop?.display(nil) })

    static func main() {
        // Keep one writer, including during an explicit offline import.
        let directory = ThemeRegistry.directory
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            NSLog("Peakmon storage unavailable: %@", error.localizedDescription)
            return
        }
        let fd = open(directory.appending(path: "history.lock").path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard fd >= 0 else {
            NSLog("Cannot open history lock")
            return
        }
        defer { close(fd) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            NSLog("Peakmon history already in use")
            return
        }
        let app = NSApplication.shared
        let delegate = PeakmonMenuBar()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let showBar = CommandLine.arguments.contains("--bar") || CommandLine.arguments.contains("--edge-bar")
        desktop = CPUDesktop(barSettings: FloatingBarSettings(showOnce: showBar))
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(
            self, selector: #selector(displaysChanged(_:)),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(displaysChanged(_:)),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        center.addObserver(
            self, selector: #selector(sleeping(_:)), name: NSWorkspace.willSleepNotification, object: nil)
        center.addObserver(
            self, selector: #selector(woke(_:)), name: NSWorkspace.didWakeNotification, object: nil)
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification] {
            center.addObserver(self, selector: #selector(screensChanged(_:)), name: name, object: nil)
        }
        startSampling()
        let history = CommandLine.arguments.contains("--history")
        if history || CommandLine.arguments.contains("--dashboard") {
            desktop?.dashboard.openCPU(nil, timestamp: Date())
            if history { desktop?.dashboard.tab = .history }
        } else if CommandLine.arguments.contains("--show") {
            desktop?.status.showPopCover()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if desktop?.dashboard.bringToFront() != true {
            desktop?.status.showPopCover()
        }
        return false
    }

    private func startSampling() {
        let previous = sampling
        stopSampling()
        desktop?.display(nil)
        sampling = Task { [weak self, feed] in
            await previous?.value
            guard !Task.isCancelled else { return }
            await feed.reset()
            guard !Task.isCancelled else { return }
            self?.schedule.start()
        }
    }

    private func poll(at tick: DispatchTime) {
        guard let desktop else { return }
        let demand = desktop.dashboard.demand
        sampling = Task { [feed, schedule] in
            guard let sample = try? await feed.next(demand, scheduled: tick),
                !Task.isCancelled
            else { return }
            schedule.finish(for: tick, interval: sample.pollInterval) {
                desktop.publish(sample)
            }
        }
    }

    private func stopSampling() {
        schedule.stop()
        sampling?.cancel()
    }

    @objc private func displaysChanged(_ notification: Notification) {
        desktop?.status.displaysChanged(count: NSScreen.screens.count)
    }

    @objc private func screensChanged(_ notification: Notification) {
        desktop?.status.screensAsleep = notification.name == NSWorkspace.screensDidSleepNotification
    }

    @objc private func sleeping(_ notification: Notification) {
        stopSampling()
        desktop?.dashboard.fpsSession = nil
        desktop?.display(nil)
        Task { await feed.flush() }
    }

    @objc private func woke(_ notification: Notification) {
        startSampling()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        stopSampling()
        Task {
            await sampling?.value
            await feed.flush()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        stopSampling()
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        desktop?.status.remove()
    }
}
