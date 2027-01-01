import Dispatch

/// One main-queue timer alternates between starting a poll and guarding the
/// last published reading while that poll is in flight.
@MainActor
final class MenuBarSchedule {
    private let timer = DispatchSource.makeTimerSource(queue: .main)
    private let poll: (DispatchTime) -> Void
    private let expire: () -> Void
    private var next: DispatchTime?
    private var stale: DispatchTime?
    private var started: DispatchTime?

    init(poll: @escaping (DispatchTime) -> Void, expire: @escaping () -> Void) {
        self.poll = poll
        self.expire = expire
        timer.setEventHandler { [weak self] in self?.fire() }
        timer.activate()
    }

    func start() {
        stale = nil
        next = .now()
        fire()
    }

    func stop() {
        next = nil
        stale = nil
        started = nil
        timer.schedule(deadline: .distantFuture)
    }

    func finish(for tick: DispatchTime, interval: Double, publish: () -> Void) {
        guard let started else { return }
        self.started = nil
        let now = DispatchTime.now()
        next = Self.nextTick(after: tick, interval: interval, started: started, now: now)
        // Never give a delayed result a new lease after the watchdog cleared the UI.
        if now < started + 3 {
            stale = started + 3
            publish()
        } else if stale != nil {
            stale = nil
            expire()
        }
        arm()
    }

    static func nextTick(
        after tick: DispatchTime, interval: Double, started: DispatchTime, now: DispatchTime
    ) -> DispatchTime {
        // A slow collector can still finish before the next deadline. Only
        // rebase if we missed it or two starts would be too close together.
        let target = tick + interval
        if target <= now { return now + interval }
        return target >= started + interval / 2 ? target : started + interval
    }

    private func arm() {
        let deadline = min(next ?? .distantFuture, stale ?? .distantFuture)
        timer.schedule(deadline: deadline, leeway: .milliseconds(15))
    }

    private func fire() {
        let now = DispatchTime.now()
        if let stale, stale <= now {
            self.stale = nil
            expire()
        }
        guard let next, next <= now else {
            arm()
            return
        }
        // Clear before calling out. An expiry can clear the UI, never launch
        // another collection until the current result has been published.
        self.next = nil
        started = now
        arm()
        poll(next)
    }
}
