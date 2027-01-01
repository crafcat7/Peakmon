//! All counters must refer to the same physical interfaces. Adapters clear
//! the baseline on an interface change or wake.
#[derive(Clone, Copy, Default)]
#[repr(C)]
pub struct Network {
    pub at_ms: u64,
    pub rx: u64,
    pub tx: u64,
}

pub fn rates(before: Network, now: Network) -> Option<(f64, f64)> {
    let interval = now.at_ms.checked_sub(before.at_ms)?;
    if !(1..=10_000).contains(&interval) {
        return None;
    }
    let per_second = 1000.0 / interval as f64;
    Some((
        now.rx.checked_sub(before.rx)? as f64 * per_second,
        now.tx.checked_sub(before.tx)? as f64 * per_second,
    ))
}

pub fn usage(used: u64, total: u64) -> Option<f64> {
    (total > 0 && used <= total).then(|| 100.0 * used as f64 / total as f64)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn rates_follow_elapsed_time() {
        let a = Network {
            at_ms: 0,
            rx: 1,
            tx: 20,
        };
        let b = Network {
            at_ms: 500,
            rx: 5,
            tx: 20,
        };
        assert_eq!(rates(a, b), Some((8.0, 0.0)));
        assert_eq!(rates(a, a), None);
        assert_eq!(rates(b, Network { at_ms: 1000, ..a }), None);
        assert_eq!(rates(a, Network { at_ms: 20000, ..b }), None);
        assert_eq!(usage(0, 10), Some(0.0));
        assert_eq!(usage(4, 0), None);
    }
}
