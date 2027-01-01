//! Segmented meters in physical pixels. Gaps expose the host's surface.
use mirui::render::{
    Canvas, SwRasterizer,
    texture::{AlphaMode, ColorFormat, Texture},
};
use mirui::types::{Fixed, Rect};

#[derive(Clone, Copy)]
pub struct Capacity {
    pub ratio: Option<f64>,
    pub segments: u32,
    pub tint: u32,
    pub track: u32,
}

impl Capacity {
    /// Return straight RGBA. The label distinguishes a missing reading from zero.
    pub fn draw(&self, pixels: &mut [u8], width: u32, height: u32, scale: u32) -> Option<()> {
        if !(1..=8192).contains(&width)
            || !(1..=256).contains(&height)
            || !(1..=2).contains(&scale)
            || !(1..=100).contains(&self.segments)
            || pixels.len() != (width * height * 4) as usize
        {
            return None;
        }
        pixels.fill(0);
        let texture =
            Texture::new(pixels, width as u16, height as u16, ColorFormat::RGBA8888).ok()?;
        let mut canvas = SwRasterizer::BASIC
            .renderer(texture)
            .with_alpha_mode(AlphaMode::Blend);
        let clip = Rect::new(0, 0, width as i32, height as i32);
        let tint = super::rgb(self.tint);
        let track = super::rgb(self.track);
        let ratio = self
            .ratio
            .filter(|v| v.is_finite())
            .unwrap_or_default()
            .clamp(0., 1.);
        let count = self.segments.min((width / (3 * scale)).max(1));
        let gap = if count > 1 { scale * 3 / 2 } else { 0 };
        let boundary = |i: u32| (i * width + count / 2) / count;
        for i in 0..count {
            let x = boundary(i);
            let w = boundary(i + 1) - x - gap;
            let fraction = (ratio * f64::from(count) - f64::from(i)).clamp(0., 1.);
            let filled = (fraction * f64::from(w)).round() as u32;
            for (left, span, ink) in [(x, filled, &tint), (x + filled, w - filled, &track)] {
                if span > 0 {
                    let rect = Rect::new(left as i32, 0, span as i32, height as i32);
                    canvas.fill_rect(&rect, &clip, ink, Fixed::ZERO, 255);
                }
            }
        }
        canvas.flush().ok()
    }
}

#[cfg(test)]
mod tests {
    use super::Capacity;
    #[test]
    fn meters_clear_old_pixels_and_preserve_fractional_fill() {
        for scale in [1, 2] {
            for segments in [40, 50] {
                let mut meter = Capacity {
                    ratio: Some(1.1),
                    segments,
                    tint: 0x123456,
                    track: 0xabcdef,
                };
                let step = 10 * scale;
                let width = step * segments;
                let mut pixels = vec![255; (width * 4) as usize];
                let pixel = |data: &[u8], x: u32| {
                    let offset = x as usize * 4;
                    <[u8; 4]>::try_from(&data[offset..offset + 4]).unwrap()
                };
                meter.draw(&mut pixels, width, 1, scale).unwrap();
                assert_eq!(pixel(&pixels, width - step), [18, 52, 86, 255]);
                assert_eq!(pixel(&pixels, step - 1), [0; 4]);
                meter.ratio = Some(1.5 / f64::from(segments));
                meter.draw(&mut pixels, width, 1, scale).unwrap();
                assert_eq!(pixel(&pixels, step), [18, 52, 86, 255]);
                assert_eq!(pixel(&pixels, step + 7 * scale), [171, 205, 239, 255]);
                for ratio in [None, Some(f64::NAN), Some(-1.), Some(0.)] {
                    meter.ratio = ratio;
                    meter.draw(&mut pixels, width, 1, scale).unwrap();
                    assert_eq!(pixel(&pixels, 0), [171, 205, 239, 255]);
                }
                assert!(meter.draw(&mut pixels[1..], width, 1, scale).is_none());
                assert!(meter.draw(&mut [0; 4], 1, 1, scale).is_some());
            }
        }
    }
}
