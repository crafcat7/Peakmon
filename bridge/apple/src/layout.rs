use peakmon_ui::layout::{Layout, Rect, floating_bar};

#[unsafe(no_mangle)]
pub extern "C" fn peakmon_floating_bounds_v1(horizontal: u32, fields: u32) -> Rect {
    floating_bar(horizontal != 0, fields as usize)
}

#[unsafe(no_mangle)]
pub extern "C" fn peakmon_mirui_layout_v1(width: i32, height: i32, chinese: u32) -> Layout {
    Layout::new(width, height, true, chinese != 0)
}
