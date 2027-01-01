use peakmon_model::{CpuReading, CpuState, CpuTicks};
use std::collections::VecDeque;

/// Keep the last actual sample in each monotonic second. Both boundary
/// seconds may intersect a 60 s window, so this holds at most 61 points.
pub const TREND_WINDOW_MS: u64 = 60_000;

#[derive(Clone, Copy, Debug)]
pub struct CpuPoint {
    pub at_ms: u64,
    pub percent: f64,
    /// Percentages of the same host interval. User includes nice time.
    pub user: f64,
    pub system: f64,
    pub idle: f64,
    pub starts_segment: bool,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct CpuSummary {
    pub minimum: f64,
    pub maximum: f64,
    pub average: f64,
}

/// One host owns its baseline, last observation and one-minute plot.
pub struct CpuStream {
    max_age_ms: u64,
    revision: u64,
    baseline: Option<(u64, CpuTicks)>,
    // A failed read publishes a timestamp with no value. A new baseline has neither.
    latest: Option<(u64, Option<f64>)>,
    points: VecDeque<CpuPoint>,
    last_poll_ms: u64,
    gap: bool,
}

impl CpuStream {
    pub fn new(max_age_ms: u64) -> Self {
        Self {
            max_age_ms,
            points: VecDeque::with_capacity((TREND_WINDOW_MS / 1000 + 1) as usize),
            revision: 0,
            baseline: None,
            latest: None,
            last_poll_ms: 0,
            gap: false,
        }
    }

    /// Start a fresh session without invalidating the revision sequence.
    pub fn reset(&mut self) {
        self.baseline = None;
        self.latest = None;
        self.points.clear();
        self.last_poll_ms = 0;
        self.gap = false;
    }

    /// Consume exactly one poll. A cached reply cannot refresh the last observation.
    pub fn push(&mut self, at_ms: u64, ticks: Option<CpuTicks>) -> CpuReading {
        let mut point = None;
        match (ticks, self.baseline) {
            (None, _) => {
                self.baseline = None;
                self.latest = Some((at_ms, None));
            }
            (Some(now), Some((last_ms, last))) if at_ms >= last_ms && now == last => {}
            (Some(now), baseline) => {
                self.baseline = Some((at_ms, now));
                // Rebase across sleep, clock reversal and counter rollback.
                point = baseline.and_then(|(last_ms, last)| {
                    let elapsed = at_ms.saturating_sub(last_ms);
                    if elapsed == 0 || elapsed > self.max_age_ms {
                        return None;
                    }
                    usage(at_ms, last, now)
                });
                self.latest = point.map(|p| (at_ms, Some(p.percent)));
            }
        }

        self.revision += 1;
        let reading = crate::reading(self.revision, self.latest, at_ms, self.max_age_ms);
        self.update(at_ms, reading.state, point);
        reading
    }

    fn update(&mut self, now_ms: u64, state: CpuState, point: Option<CpuPoint>) {
        if now_ms < self.last_poll_ms {
            self.points.clear();
        }
        self.last_poll_ms = now_ms;
        let cutoff = now_ms.saturating_sub(TREND_WINDOW_MS);
        while self.points.front().is_some_and(|p| p.at_ms < cutoff) {
            self.points.pop_front();
        }
        if let Some(first) = self.points.front_mut() {
            first.starts_segment = true;
        }
        if !matches!(state, CpuState::Ready(_)) {
            self.gap = true;
            return;
        }
        // Polling a cached Mach response only advances the window.
        let Some(mut point) = point else { return };

        point.starts_segment = self.gap || self.points.is_empty();
        self.gap = false;
        if let Some(last) = self
            .points
            .back_mut()
            .filter(|p| p.at_ms / 1000 == now_ms / 1000)
        {
            point.starts_segment |= last.starts_segment;
            *last = point;
        } else {
            self.points.push_back(point);
        }
    }

    pub fn trend(&self) -> impl ExactSizeIterator<Item = &CpuPoint> {
        self.points.iter()
    }

    /// The chart, extrema and arithmetic mean use exactly the same buckets.
    pub fn summary(&self) -> Option<CpuSummary> {
        let mut values = self.points.iter().map(|point| point.percent);
        let first = values.next()?;
        let (mut minimum, mut maximum, mut sum) = (first, first, first);
        for value in values {
            minimum = minimum.min(value);
            maximum = maximum.max(value);
            sum += value;
        }
        Some(CpuSummary {
            minimum,
            maximum,
            average: sum / self.points.len() as f64,
        })
    }
}

fn usage(at_ms: u64, old: CpuTicks, new: CpuTicks) -> Option<CpuPoint> {
    let user = new.user.checked_sub(old.user)?;
    let system = new.system.checked_sub(old.system)?;
    let nice = new.nice.checked_sub(old.nice)?;
    let idle = new.idle.checked_sub(old.idle)?;
    let user = u128::from(user) + u128::from(nice);
    let busy = user + u128::from(system);
    let total = busy + u128::from(idle);
    let percent = |ticks: u128| 100.0 * ticks as f64 / total as f64;
    (total > 0).then(|| CpuPoint {
        at_ms,
        percent: percent(busy),
        user: percent(user),
        system: percent(system.into()),
        idle: percent(idle.into()),
        starts_segment: false,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use peakmon_model::CpuState::*;

    fn ticks(user: u64, idle: u64) -> Option<CpuTicks> {
        Some(CpuTicks {
            user,
            idle,
            ..CpuTicks::default()
        })
    }

    #[test]
    fn uses_deltas_and_includes_nice_without_double_counting() {
        let mut stream = CpuStream::new(2000);
        let mut raw = CpuTicks {
            user: 100,
            system: 80,
            nice: 20,
            idle: 300,
        };
        let first = stream.push(0, Some(raw));
        assert_eq!(
            (first.revision, first.state, first.sampled_at_ms),
            (1, WarmingUp, None)
        );
        raw.user += 20;
        raw.system += 10;
        raw.nice += 7;
        raw.idle += 63;
        let next = stream.push(1000, Some(raw));
        assert_eq!(
            (next.revision, next.state, next.sampled_at_ms),
            (2, Ready(37.0), Some(1000))
        );
        let point = stream.trend().next().unwrap();
        assert_eq!((point.user, point.system, point.idle), (27.0, 10.0, 63.0));
        raw.idle += 1;
        assert_eq!(stream.push(1500, Some(raw)).state, Ready(0.0));
    }

    #[test]
    fn identical_ticks_expire_without_inventing_an_idle_sample() {
        let mut stream = CpuStream::new(100);
        stream.push(0, ticks(10, 10));
        assert_eq!(stream.push(20, ticks(10, 10)).state, WarmingUp);
        assert_eq!(stream.push(50, ticks(20, 10)).state, Ready(100.0));
        let boundary = stream.push(150, ticks(20, 10));
        assert_eq!(
            (boundary.state, boundary.sampled_at_ms),
            (Ready(100.0), Some(50))
        );
        assert_eq!(stream.push(151, ticks(20, 10)).state, Stale);
        assert_eq!(stream.push(200, ticks(30, 10)).state, WarmingUp);
        assert_eq!(stream.push(250, ticks(35, 15)).state, Ready(50.0));
    }

    #[test]
    fn reset_failure_and_recovery_require_a_fresh_pair() {
        let mut stream = CpuStream::new(100);
        stream.push(0, ticks(10, 10));
        let failed = stream.push(50, None);
        assert_eq!(
            (failed.state, failed.sampled_at_ms),
            (Unavailable, Some(50))
        );
        assert_eq!(stream.push(60, ticks(30, 20)).state, WarmingUp);
        assert_eq!(stream.push(70, ticks(40, 50)).state, Ready(25.0));
        stream.reset();
        let after_reset = stream.push(80, ticks(50, 50));
        assert_eq!((after_reset.state, after_reset.revision), (WarmingUp, 5));
    }

    #[test]
    fn discards_counter_rollbacks_time_reversal_and_sleep_gaps() {
        let mut stream = CpuStream::new(100);
        stream.push(10, ticks(u32::MAX.into(), 20));
        assert_eq!(stream.push(20, ticks(0, 25)).state, WarmingUp);
        assert_eq!(stream.push(30, ticks(5, 30)).state, Ready(50.0));
        assert_eq!(stream.push(5, ticks(6, 30)).state, WarmingUp);
        assert_eq!(stream.push(2000, ticks(206, 30)).state, WarmingUp);
        assert_eq!(stream.push(2010, ticks(206, 40)).state, Ready(0.0));
    }

    #[test]
    fn one_minute_uses_sample_time_at_fast_and_slow_rates() {
        for step in [50, 1000, 5000] {
            let mut stream = CpuStream::new(15_000);
            for ms in (0..=120_000).step_by(step) {
                stream.push(ms, ticks(ms, ms));
                assert!(stream.trend().len() <= 61);
            }
            let times: Vec<_> = stream.trend().map(|point| point.at_ms).collect();
            assert_eq!(times.len(), 60_000 / step.max(1000) + 1);
            assert!((60_000..61_000).contains(&times[0]));
            assert_eq!(times.last(), Some(&120_000));
            assert!(stream.trend().all(|p| p.percent == 50.0));
            // Even a poll with no new value must evict expired history.
            stream.push(180_001, ticks(120_000, 120_000));
            assert_eq!(stream.trend().len(), 0);
        }
    }

    #[test]
    fn summary_excludes_missing_and_replaced_points() {
        let mut stream = CpuStream::new(2000);
        stream.push(0, ticks(0, 0));
        assert_eq!(stream.summary(), None);
        stream.push(1000, ticks(20, 80));
        stream.push(1500, ticks(20, 180));
        stream.push(2000, None);
        stream.push(3000, ticks(30, 190));
        stream.push(4000, ticks(90, 230));
        assert_eq!(
            stream.summary(),
            Some(CpuSummary {
                minimum: 0.0,
                maximum: 60.0,
                average: 30.0
            })
        );
        stream.push(65_000, None);
        assert_eq!(stream.summary(), None);
    }

    #[test]
    fn trend_keeps_real_zero_and_breaks_across_missing_samples() {
        let mut stream = CpuStream::new(2000);
        stream.push(0, ticks(0, 0));
        stream.push(1000, ticks(0, 10));
        stream.push(2000, ticks(10, 10));
        stream.push(3000, ticks(10, 10));
        stream.push(4000, None);
        stream.push(5000, ticks(10, 20));
        stream.push(6000, ticks(20, 30));
        stream.push(6500, ticks(25, 35));
        stream.push(9000, ticks(25, 35));
        stream.push(10_000, ticks(35, 45));
        stream.push(11_000, ticks(45, 55));
        let points: Vec<_> = stream
            .trend()
            .map(|p| (p.at_ms, p.percent, p.starts_segment))
            .collect();
        assert_eq!(
            points,
            [
                (1000, 0.0, true),
                (2000, 100.0, false),
                (6500, 50.0, true),
                (11_000, 50.0, true)
            ]
        );
        stream.push(1, ticks(50, 60));
        assert_eq!(stream.trend().len(), 0);
        stream.push(1001, ticks(60, 70));
        stream.reset();
        assert_eq!(stream.trend().len(), 0);
    }
}
