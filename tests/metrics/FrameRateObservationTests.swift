import Foundation
import PeakmonMetrics
import Testing

struct FrameRateObservationTests {
    @Test func averageUsesOnlyValidIntervalsFromOneSource() {
        let start = Date(timeIntervalSinceReferenceDate: 500)
        let source = FrameRateSource(id: "desktop.DCP", name: "Built-in display")
        let other = FrameRateSource(id: "desktop.EXT", name: "External display source")
        func reading(_ display: FrameRateSource, _ from: Double, _ to: Double, _ fps: Double)
            -> FrameRateReading
        {
            FrameRateReading(
                source: display, intervalStart: start.addingTimeInterval(from),
                intervalEnd: start.addingTimeInterval(to), framesPerSecond: fps)
        }
        var session = FPSSession()
        session.begin(source: source, at: start)
        #expect(session.averageFPS == nil)
        session.ingest([
            reading(source, 0, 1, 60), reading(other, 1, 2, 144),
            reading(source, 3, 5, 0), reading(source, 6, 7, .nan),
        ])
        #expect(session.readings.count == 2)
        #expect(session.averageFPS == 20)
        // A late interval can fill a gap. A repeat cannot overwrite a previous batch.
        session.ingest([
            reading(source, 2, 3, 24), reading(source, 0, 1, 90), reading(source, 1, 2, 10),
            reading(source, 1, 2, 16), reading(source, 1, 2, .nan),
        ])
        #expect(session.readings.map(\.framesPerSecond) == [60, 16, 24, 0])
        #expect(session.averageFPS == 20)
        session.finish(at: start.addingTimeInterval(5))
        session.ingest([reading(source, 5, 6, 90)])
        #expect(session.averageFPS == 20)
        session.begin(source: other, at: start.addingTimeInterval(10))
        #expect(session.readings.isEmpty && session.averageFPS == nil)
    }
}
