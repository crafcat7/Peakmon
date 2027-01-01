//! Versioned, in-process C boundary for Apple hosts. See include/peakmon.h.
mod capacity;
mod cpu_trend;
mod layout;
mod present;
mod resources;
mod scene;

use peakmon_engine::{CpuPoint, CpuStream};
use peakmon_model::{CpuState, CpuTicks};
use std::ffi::{CStr, c_char};

#[unsafe(no_mangle)]
pub extern "C" fn peakmon_version_v1() -> *const c_char {
    concat!(env!("CARGO_PKG_VERSION"), "\0").as_ptr().cast()
}

/// # Safety
/// The version is NUL-terminated. The input and output buffers must be valid
/// for count and capacity bytes respectively, for the duration of this call.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn peakmon_update_tag_v1(
    current: *const c_char,
    json: *const u8,
    count: u32,
    tag: *mut u8,
    capacity: u32,
) -> i32 {
    if current.is_null() || json.is_null() || tag.is_null() {
        return -1;
    }
    let Ok(version) = unsafe { CStr::from_ptr(current) }.to_str() else {
        return -1;
    };
    let data = unsafe { std::slice::from_raw_parts(json, count as usize) };
    match peakmon_features::updates::newer(data, version) {
        Ok(None) => 0,
        Ok(Some(value)) if value.len() <= capacity as usize => {
            unsafe { std::ptr::copy_nonoverlapping(value.as_ptr(), tag, value.len()) };
            value.len() as i32
        }
        _ => -1,
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn peakmon_contrast_v1(a: u32, b: u32) -> f64 {
    peakmon_theme::contrast(a, b)
}

/// # Safety
/// The byte slice is borrowed for this call only.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn peakmon_theme_validate_v1(bytes: *const u8, count: u32) -> u32 {
    if bytes.is_null() || count as usize > peakmon_theme::LIMIT {
        return 1;
    }
    // SAFETY: the caller provides count readable bytes.
    let buffer = unsafe { std::slice::from_raw_parts(bytes, count as usize) };
    peakmon_theme::parse(buffer)
        .err()
        .map_or(0, |error| error as u32)
}

#[repr(C)]
pub struct Ticks {
    pub user: u64,
    pub system: u64,
    pub idle: u64,
    pub nice: u64,
    pub available: u32,
}

#[repr(C)]
pub struct Frame {
    pub revision: u64,
    pub sampled_at_ms: u64,
    pub percent: f64,
    pub state: u32,
    pub menu: [u8; 16],
    pub popcover: [u8; 16],
    pub dashboard: [u8; 16],
}

#[repr(C)]
pub struct Point {
    pub at_ms: u64,
    pub percent: f64,
    pub starts_segment: u32,
}

#[repr(C)]
pub struct PointV2 {
    pub sample: Point,
    pub user: f64,
    pub system: f64,
    pub idle: f64,
}

impl From<&CpuPoint> for PointV2 {
    fn from(p: &CpuPoint) -> Self {
        Self {
            sample: Point {
                at_ms: p.at_ms,
                percent: p.percent,
                starts_segment: u32::from(p.starts_segment),
            },
            user: p.user,
            system: p.system,
            idle: p.idle,
        }
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn peakmon_cpu_new_v1(max_age_ms: u64) -> *mut CpuStream {
    Box::into_raw(Box::new(CpuStream::new(max_age_ms)))
}

/// # Safety
/// The handle must come from peakmon_cpu_new_v1, be live and exclusively borrowed.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn peakmon_cpu_push_v1(
    stream: *mut CpuStream,
    at_ms: u64,
    ticks: Ticks,
) -> Frame {
    let raw = (ticks.available != 0).then_some(CpuTicks {
        user: ticks.user,
        system: ticks.system,
        idle: ticks.idle,
        nice: ticks.nice,
    });
    // SAFETY: the caller holds the unique live handle for this call.
    let reading = unsafe { &mut *stream }.push(at_ms, raw);
    let (state, percent) = match reading.state {
        CpuState::WarmingUp => (0, f64::NAN),
        CpuState::Ready(value) => (1, value),
        CpuState::Unavailable => (2, f64::NAN),
        CpuState::Stale => (3, f64::NAN),
    };
    let [menu, detail] = peakmon_ui::cpu_texts(reading.state);
    Frame {
        revision: reading.revision,
        sampled_at_ms: reading.sampled_at_ms.unwrap_or(u64::MAX),
        percent,
        state,
        menu,
        popcover: detail,
        dashboard: detail,
    }
}

#[repr(C)]
pub struct TrendV2 {
    pub count: u32,
    pub minimum: f64,
    pub maximum: f64,
    pub average: f64,
}

/// # Safety
/// The stream must be live and not mutated during the call. A non-null out
/// must point to capacity writable, aligned PointV2 values separate from the stream.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn peakmon_cpu_trend_v2(
    stream: *const CpuStream,
    out: *mut PointV2,
    capacity: u32,
) -> TrendV2 {
    // SAFETY: the caller keeps the stream unchanged for the entire copy.
    let stream = unsafe { &*stream };
    let points = stream.trend();
    let count = points.len() as u32;
    if !out.is_null() && count <= capacity {
        for (i, point) in points.enumerate() {
            // SAFETY: i < count <= capacity, and out is caller-owned.
            unsafe { out.add(i).write(point.into()) };
        }
    }
    let summary = stream.summary();
    TrendV2 {
        count,
        minimum: summary.map_or(f64::NAN, |s| s.minimum),
        maximum: summary.map_or(f64::NAN, |s| s.maximum),
        average: summary.map_or(f64::NAN, |s| s.average),
    }
}

/// # Safety
/// The handle must come from peakmon_cpu_new_v1, be live and exclusively borrowed.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn peakmon_cpu_reset_v1(stream: *mut CpuStream) {
    // SAFETY: the caller holds the unique live handle for this call.
    unsafe { &mut *stream }.reset();
}

/// # Safety
/// The handle must come from peakmon_cpu_new_v1, with no outstanding or later uses.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn peakmon_cpu_free_v1(stream: *mut CpuStream) {
    if !stream.is_null() {
        // SAFETY: ownership is returned once, using the original allocation.
        drop(unsafe { Box::from_raw(stream) });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn cpu_labels_share_the_revision_and_missing_state() {
        let mut stream = CpuStream::new(1000);
        let ticks = |user, idle, available| Ticks {
            user,
            idle,
            system: 0,
            nice: 0,
            available,
        };
        let mut push = |at, ticks| unsafe { peakmon_cpu_push_v1(&mut stream, at, ticks) };
        for (i, frame) in [
            push(0, ticks(0, 0, 1)),
            push(1000, ticks(435, 565, 1)),
            push(2001, ticks(435, 565, 1)),
            push(3000, ticks(0, 0, 0)),
        ]
        .iter()
        .enumerate()
        {
            assert_eq!(frame.revision, i as u64 + 1);
            assert_eq!(frame.state, [0, 1, 3, 2][i]);
            assert_eq!(frame.popcover, frame.dashboard);
            let (menu, detail) = if i == 1 {
                ("44%", "43.5%")
            } else {
                ("—", "—")
            };
            assert_eq!(
                CStr::from_bytes_until_nul(&frame.menu).unwrap().to_bytes(),
                menu.as_bytes()
            );
            assert_eq!(
                CStr::from_bytes_until_nul(&frame.dashboard)
                    .unwrap()
                    .to_bytes(),
                detail.as_bytes()
            );
        }
    }
}
