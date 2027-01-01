//! Shared CPU observations and snapshots. Times use one monotonic clock per epoch.

/// Raw, cumulative host counters in a common unit. The adapter must supply
/// disjoint buckets (in particular, system must not include idle).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct CpuTicks {
    pub user: u64,
    pub system: u64,
    pub idle: u64,
    pub nice: u64,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Scope {
    Host,
    Process,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct CpuSample {
    pub epoch: u64,
    pub at_ms: u64,
    pub scope: Scope,
    /// None explicitly invalidates the metric. Zero is a valid observation.
    pub percent: Option<f64>,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum CpuState {
    WarmingUp,
    Ready(f64),
    Unavailable,
    Stale,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct CpuReading {
    pub revision: u64,
    pub sampled_at_ms: Option<u64>,
    pub state: CpuState,
}
