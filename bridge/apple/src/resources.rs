use peakmon_engine::resources::{Network, rates, usage};
use peakmon_features::Demand;
#[repr(C)]
pub struct Resources {
    pub used_percent: f64,
    pub down: f64,
    pub up: f64,
}

#[unsafe(no_mangle)]
pub extern "C" fn peakmon_resources_v1(
    used: u64,
    total: u64,
    before: Network,
    now: Network,
) -> Resources {
    let (down, up) = rates(before, now).unwrap_or((f64::NAN, f64::NAN));
    Resources {
        used_percent: usage(used, total).unwrap_or(f64::NAN),
        down,
        up,
    }
}

#[repr(C)]
pub struct Intervals {
    pub poll: u64,
    pub sensors: u64,
    pub processes: u64,
    pub fps: u64,
}

#[unsafe(no_mangle)]
pub extern "C" fn peakmon_intervals_v1(
    detail: u32,
    processes: u32,
    fps: u32,
    low_power: u32,
) -> Intervals {
    let [poll, sensors, processes, fps] = Demand {
        detailed: detail != 0,
        processes: processes != 0,
        recording_fps: fps != 0,
        low_power: low_power != 0,
    }
    .intervals_ms();
    Intervals {
        poll,
        sensors,
        processes,
        fps,
    }
}
