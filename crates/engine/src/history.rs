//! Bounded, monotonic buckets for desktop session history. Gaps have no bucket.
use std::collections::VecDeque;

#[derive(Debug, Clone, Copy)]
pub struct Bucket {
    pub last_ms: u64,
    pub last: f64,
    pub mean: f64,
    pub min: f64,
    pub max: f64,
    pub count: u64,
    pub gap: bool,
}

#[derive(Default)]
pub struct Series {
    levels: [VecDeque<Bucket>; 3],
    gap: bool,
    clock: Option<u64>,
}

impl Series {
    /// Restart, wake and an explicit device switch start a fresh segment.
    pub fn discontinuity(&mut self) {
        self.gap = true;
    }

    const RESOLUTIONS: [(u64, u64); 3] = [
        (1000, 3_600_000),
        (10_000, 21_600_000),
        (60_000, 86_400_000),
    ];

    pub fn push(&mut self, at: u64, value: Option<f64>) {
        self.push_with_gap(at, value, 3000)
    }

    pub fn push_with_gap(&mut self, at: u64, value: Option<f64>, gap_ms: u64) {
        if let Some(last) = self.clock {
            if last == at {
                return;
            }
            if last > at {
                *self = Self::default()
            } else if at - last > gap_ms {
                self.gap = true
            }
        }
        self.clock = Some(at);
        let value = value.filter(|x| x.is_finite() && *x >= 0.);
        for (level, (step, duration)) in self.levels.iter_mut().zip(Self::RESOLUTIONS) {
            while level.front().is_some_and(|b| at - b.last_ms > duration) {
                level.pop_front();
            }
            let Some(x) = value else { continue };
            let start = at - at % step;
            if let Some(b) = level.back_mut().filter(|b| b.last_ms >= start) {
                b.last_ms = at;
                b.last = x;
                b.count += 1;
                b.mean += (x - b.mean) / b.count as f64;
                b.min = b.min.min(x);
                b.max = b.max.max(x);
                b.gap |= self.gap;
            } else {
                level.push_back(Bucket {
                    last_ms: at,
                    last: x,
                    mean: x,
                    min: x,
                    max: x,
                    count: 1,
                    gap: self.gap,
                });
            }
        }
        self.gap = value.is_none();
    }

    /// Include the left boundary even when the queue wraps in storage.
    pub fn window(&self, end_ms: u64, seconds: u64) -> impl ExactSizeIterator<Item = &Bucket> {
        let i = match seconds {
            ..=3600 => 0,
            3601..=21600 => 1,
            _ => 2,
        };
        let level = &self.levels[i];
        let start = end_ms.saturating_sub(seconds.saturating_mul(1000));
        let first = level.partition_point(|b| b.last_ms < start);
        let end = if level.back().is_some_and(|b| b.last_ms > end_ms) {
            level.partition_point(|b| b.last_ms <= end_ms)
        } else {
            level.len()
        };
        level.range(first..end)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn resolution_extrema_gaps_and_rebase() {
        let mut s = Series::default();
        for (t, x) in [
            (0, Some(0.)),
            (1200, Some(2.)),
            (2200, None),
            (10000, Some(6.)),
        ] {
            s.push(t, x)
        }
        assert_eq!(s.window(10000, 60).len(), 3);
        let v: Vec<_> = s.window(10000, 21600).collect();
        assert_eq!(v.len(), 2);
        assert_eq!((v[0].min, v[0].mean, v[0].max, v[0].last), (0., 1., 2., 2.));
        assert!(v[1].gap);
        assert_eq!(s.window(10000, 86400).len(), 1);
        s.push(86412000, None);
        assert_eq!(s.window(86412000, 86400).len(), 0);
        s.push(0, Some(1.));
        assert_eq!(s.window(0, 60).len(), 1);
    }

    #[test]
    fn live_window_seeks_in_a_wrapped_queue() {
        let mut series = Series::default();
        for t in 0..=8200 {
            series.push(t * 1000, Some(t as f64));
        }
        for seconds in [0, 60, 300, 3600] {
            let mut window = series.window(8_200_000, seconds);
            assert_eq!(window.len(), seconds as usize + 1);
            assert_eq!(window.next().unwrap().last_ms, (8200 - seconds) * 1000);
        }
        series.push(8_201_000, None);
        assert_eq!(series.window(8_201_000, 60).len(), 60);
        assert_eq!(series.window(8_201_000, 0).len(), 0);
        assert_eq!(
            series.window(8_000_000, 60).last().unwrap().last_ms,
            8_000_000
        );
        assert_eq!(series.window(8_300_000, 60).len(), 0);
        assert_eq!(series.window(0, u64::MAX).len(), 0);
    }
}
