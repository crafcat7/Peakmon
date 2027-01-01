use super::*;
use mirui::render::{
    GradientStop, GradientUnits, LineCap, LineJoin, LinearGradient, Paint, SpreadMode, path::Path,
};
use mirui::types::Transform;
use std::sync::OnceLock;

// 11/64 fits the 208 × 136 SVG crop in 36 × 24 pt. Both this scale
// and its quarter-width shear are exact in mirui's 24.8 fixed point.
const POINTS_PER_UNIT: f32 = 11. / 64.;
const WIDTH: i32 = 36;
const HEIGHT: i32 = 24;

impl Surface {
    pub(crate) fn wordmark(&mut self, x: i32, center_y: i32, dark: bool) -> Rect {
        // The same four transparent rasters serve every window and theme.
        static MARKS: [[OnceLock<Vec<u8>>; 2]; 2] = [const { [const { OnceLock::new() }; 2] }; 2];
        let pixels = MARKS[dark as usize][(self.scale - 1) as usize]
            .get_or_init(|| raster(self.scale, dark));
        // The p descender puts the visual center above the bounding-box center.
        let rect = [x, center_y + 2 - HEIGHT / 2, WIDTH, HEIGHT];
        self.blit(rect, pixels);
        rect
    }
}

// The pen-1 path from assets/peakmon.svg, without the application icon tile.
// Crop to (22, 72, 208, 136) and apply the same shear to the pen and gradient.
fn raster(scale: i32, dark: bool) -> Vec<u8> {
    let mut target = Surface::default();
    if !target.begin(WIDTH, HEIGHT, scale, None) {
        return Vec::new();
    }
    let unit = Fixed::from_f32(scale as f32 * POINTS_PER_UNIT);
    let transform = Transform {
        m00: unit,
        m01: -unit / 4,
        m10: Fixed::ZERO,
        m11: unit,
        tx: unit * 11,
        ty: unit * -70,
    };
    let at = |x, y| transform.apply_point(Point::new(x, y));
    let mut path = Path::new();
    path.move_to(at(48, 193))
        .cubic_to(at(49, 145), at(39, 82), at(75, 82))
        .cubic_to(at(114, 82), at(109, 158), at(77, 158))
        .cubic_to(at(51, 158), at(83, 110), at(110, 102))
        .quad_to(at(123, 97), at(124, 89))
        .line_to(at(123, 156))
        .cubic_to(at(127, 119), at(136, 86), at(151, 86))
        .cubic_to(at(170, 86), at(161, 129), at(161, 156))
        .cubic_to(at(168, 116), at(178, 86), at(193, 86))
        .cubic_to(at(216, 86), at(186, 157), at(212, 157))
        .quad_to(at(218, 157), at(223, 151));
    let (green, blue) = if dark {
        (0x86cebb, 0x94b8eb)
    } else {
        (0x2c695f, 0x4e6d96)
    };
    let ink = Paint::LinearGradient(LinearGradient {
        start: Point::new(106, 0),
        end: Point::new(124, 0),
        stops: vec![
            GradientStop::new(Fixed::ZERO, rgb(green)),
            GradientStop::new(Fixed::ONE, rgb(blue)),
        ]
        .into(),
        spread: SpreadMode::Pad,
        units: GradientUnits::UserSpaceOnUse,
        transform,
    });
    target.paint(|p, clip| {
        p.stroke_path(
            &path,
            &clip,
            unit * Fixed::from_f32(14.5),
            &ink,
            255,
            LineCap::Round,
            LineJoin::Round,
            Fixed::from_int(2),
            &[],
        );
    });
    target.pixels
}
