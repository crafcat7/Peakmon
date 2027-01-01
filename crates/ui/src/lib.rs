//! Presentation for fixed and live samples. No windowing or polling.

pub mod capacity;
pub mod cpu_trend;
mod language;
pub use language::Language;
pub mod layout;
pub mod scene;
pub mod surface;

use peakmon_model::CpuState;
use std::io::Write;

fn rgb(value: u32) -> mirui::types::Color {
    let [_, red, green, blue] = value.to_be_bytes();
    mirui::types::Color::rgb(red, green, blue)
}

fn cpu_colors(dark: bool) -> (mirui::types::Color, mirui::types::Color) {
    use mirui::types::Color;
    if dark {
        (Color::rgb(255, 255, 255), Color::rgb(133, 219, 199))
    } else {
        (Color::rgb(20, 20, 19), Color::rgb(44, 105, 95))
    }
}

/// Format the menu and shared detail labels in the host's NUL-terminated buffers.
/// Percentages are bounded by 100, so even "100.0%" fits with room to spare.
pub fn cpu_texts(state: CpuState) -> [[u8; 16]; 2] {
    let value = match state {
        CpuState::Ready(value) if (0.0..=100.0).contains(&value) => value,
        _ => {
            let mut missing = [0; 16];
            missing[.."—".len()].copy_from_slice("—".as_bytes());
            return [missing; 2];
        }
    };
    let mut menu = [0; 16];
    let mut detail = [0; 16];
    // Menu ties round away from zero, matching the native status item.
    write!(&mut menu[..], "{}%", value.round() as u8).unwrap();
    write!(&mut detail[..], "{value:.1}%").unwrap();
    [menu, detail]
}
