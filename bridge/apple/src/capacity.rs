#[repr(C)]
pub struct CapacityBar {
    ratio: f64,
    width: u32,
    height: u32,
    scale: u32,
    segments: u32,
    tint: u32,
    track: u32,
}

/// # Safety
/// The host lends an exclusive writable buffer of length bytes for this call.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn peakmon_mirui_capacity_v1(
    bar: CapacityBar,
    out: *mut u8,
    length: u32,
) -> u32 {
    if out.is_null() {
        return 0;
    }
    let result = std::panic::catch_unwind(|| {
        // SAFETY: the output is borrowed only until the host call returns.
        let pixels = unsafe { std::slice::from_raw_parts_mut(out, length as usize) };
        peakmon_ui::capacity::Capacity {
            ratio: bar.ratio.is_finite().then_some(bar.ratio),
            segments: bar.segments,
            tint: bar.tint,
            track: bar.track,
        }
        .draw(pixels, bar.width, bar.height, bar.scale)
    });
    u32::from(matches!(result, Ok(Some(()))))
}
