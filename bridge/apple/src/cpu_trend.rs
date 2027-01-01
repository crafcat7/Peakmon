#[repr(C)]
pub struct PlotPoint {
    pub age_ms: u64,
    pub percent: f64,
    pub starts_segment: u32,
}

#[repr(C)]
pub struct Plot {
    pub width: u32,
    pub height: u32,
    pub scale: u32,
    pub dark: u32,
    pub maximum: u32,
    pub count: u32,
    pub points: *const PlotPoint,
}

/// Draw a 60-second activity trace. Hosts normalize power against its own axis.
/// # Safety
/// The caller lends `count` initialized, aligned points and a disjoint
/// writable output of `capacity` bytes until the call returns.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn peakmon_mirui_trend_v2(
    plot: Plot,
    tint: u32,
    live: u32,
    out: *mut u8,
    capacity: u32,
) -> u32 {
    use peakmon_engine::TREND_WINDOW_MS;
    use peakmon_ui::cpu_trend::{CpuTrend, TrendPoint};
    const CAPACITY: usize = (TREND_WINDOW_MS / 1000 + 1) as usize;
    if plot.points.is_null() || out.is_null() || plot.count == 0 || plot.count as usize > CAPACITY {
        return 0;
    }
    let result = std::panic::catch_unwind(|| {
        // SAFETY: both buffers are borrowed from the host under the contract above.
        let (samples, pixels) = unsafe {
            (
                std::slice::from_raw_parts(plot.points, plot.count as usize),
                std::slice::from_raw_parts_mut(out, capacity as usize),
            )
        };
        let mut buffer = [const {
            TrendPoint {
                age_ms: 0,
                percent: 0.0,
                starts_segment: false,
            }
        }; CAPACITY];
        let points = &mut buffer[..samples.len()];
        for (point, p) in points.iter_mut().zip(samples) {
            *point = TrendPoint {
                age_ms: p.age_ms,
                percent: p.percent,
                starts_segment: p.starts_segment != 0,
            };
        }
        let trend = CpuTrend {
            points,
            window_ms: TREND_WINDOW_MS,
            maximum: plot.maximum,
            width: plot.width,
            height: plot.height,
            scale: plot.scale,
            dark: plot.dark != 0,
        };
        trend.draw_tinted(pixels, tint, live != 0)
    });
    u32::from(matches!(result, Ok(Some(()))))
}

#[repr(C)]
pub struct TimelinePoint {
    pub age_ms: u64,
    pub value: f64,
    pub low: f64,
    pub high: f64,
    pub starts_segment: u32,
}

#[repr(C)]
pub struct Timeline {
    pub window_ms: u64,
    pub width: u32,
    pub height: u32,
    pub scale: u32,
    pub dark: u32,
    pub tint: u32,
    pub live: u32,
    pub stepped: u32,
    pub count: u32,
    pub points: *const TimelinePoint,
}

#[derive(Default)]
struct Series {
    points: Vec<peakmon_ui::cpu_trend::TrendPoint>,
    ranges: Vec<(f64, f64)>,
}

thread_local! {
    static SERIES: std::cell::RefCell<Series> = std::cell::RefCell::default();
}

/// # Safety
/// The caller lends the indicated, aligned samples and a disjoint writable
/// pixel buffer only for this call. Empty timelines may omit the sample pointer.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn peakmon_mirui_timeline_v1(
    plot: Timeline,
    out: *mut u8,
    capacity: u32,
) -> u32 {
    use peakmon_ui::cpu_trend::{CpuTrend, TrendPoint};
    if out.is_null() || plot.count > 8192 || (plot.count != 0 && plot.points.is_null()) {
        return 0;
    }
    let result = std::panic::catch_unwind(|| {
        // SAFETY: validated non-null, remaining preconditions belong to the caller.
        let input = if plot.count == 0 {
            &[][..]
        } else {
            unsafe { std::slice::from_raw_parts(plot.points, plot.count as usize) }
        };
        let pixels = unsafe { std::slice::from_raw_parts_mut(out, capacity as usize) };
        SERIES
            .try_with(|storage| {
                let mut data = storage.try_borrow_mut().ok()?;
                let Series { points, ranges } = &mut *data;
                points.clear();
                ranges.clear();
                points.reserve(input.len());
                let extrema = input.iter().any(|p| p.low != p.high);
                if extrema {
                    ranges.reserve(input.len());
                }
                for sample in input {
                    points.push(TrendPoint {
                        age_ms: sample.age_ms,
                        percent: sample.value,
                        starts_segment: sample.starts_segment != 0,
                    });
                    if extrema {
                        ranges.push((sample.low, sample.high));
                    }
                }
                CpuTrend {
                    points,
                    window_ms: plot.window_ms,
                    maximum: 100,
                    width: plot.width,
                    height: plot.height,
                    scale: plot.scale,
                    dark: plot.dark != 0,
                }
                .draw_timeline(
                    pixels,
                    plot.tint,
                    plot.live != 0,
                    plot.stepped != 0,
                    ranges,
                )
            })
            .ok()?
    });
    u32::from(matches!(result, Ok(Some(()))))
}
