//! Time, validity and differencing rules for shared CPU readings.

mod cpu_stream;
pub mod history;
pub mod resources;
pub use cpu_stream::{CpuPoint, CpuStream, CpuSummary, TREND_WINDOW_MS};

use peakmon_model::{CpuReading, CpuSample, CpuState, Scope};

pub fn host_cpu(
    revision: u64,
    epoch: u64,
    samples: &[CpuSample],
    now_ms: u64,
    max_age_ms: u64,
) -> CpuReading {
    // max_by_key keeps the last arrival at equal timestamps.
    let latest = samples
        .iter()
        .filter(|s| s.scope == Scope::Host && s.epoch == epoch && s.at_ms <= now_ms)
        .max_by_key(|s| s.at_ms);
    reading(
        revision,
        latest.map(|s| (s.at_ms, s.percent)),
        now_ms,
        max_age_ms,
    )
}

// Live counters already identify the host and monotonic session. Only a
// mixed batch needs source selection before applying the same validity rules.
fn reading(
    revision: u64,
    latest: Option<(u64, Option<f64>)>,
    now_ms: u64,
    max_age_ms: u64,
) -> CpuReading {
    let state = match latest {
        None => CpuState::WarmingUp,
        Some((at, Some(value))) if (0.0..=100.0).contains(&value) => {
            if now_ms - at > max_age_ms {
                CpuState::Stale
            } else {
                CpuState::Ready(value)
            }
        }
        Some(_) => CpuState::Unavailable,
    };
    CpuReading {
        revision,
        sampled_at_ms: latest.map(|(at, _)| at),
        state,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn invalid_host_value_never_becomes_idle() {
        for value in [f64::NAN, f64::INFINITY, f64::NEG_INFINITY, -1.0, 101.0] {
            let sample = CpuSample {
                epoch: 1,
                at_ms: 0,
                scope: Scope::Host,
                percent: Some(value),
            };
            assert_eq!(host_cpu(1, 1, &[sample], 0, 0).state, CpuState::Unavailable);
        }
    }
}
