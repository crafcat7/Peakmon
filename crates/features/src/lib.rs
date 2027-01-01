//! Sampling policy and release checks shared by desktop hosts.

pub mod updates;

/// A single schedule for every visible surface. Rendering never requests its own poll.
#[derive(Debug, Clone, Copy)]
pub struct Demand {
    pub detailed: bool,
    pub processes: bool,
    pub recording_fps: bool,
    pub low_power: bool,
}

impl Demand {
    pub fn intervals_ms(self) -> [u64; 4] {
        let slow = self.low_power && !self.detailed;
        [
            if self.recording_fps || !slow {
                1000
            } else {
                2000
            },
            if self.detailed {
                3000
            } else if slow {
                30000
            } else {
                10000
            },
            if self.processes { 2000 } else { 0 },
            if self.recording_fps { 1000 } else { 0 },
        ]
    }
}
