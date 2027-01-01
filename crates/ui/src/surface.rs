//! The shared software target. Layout and input use points, textures use
//! device pixels. Hosts present a straight RGBA image and never draw into it.
mod fonts;
mod icons;
mod wordmark;

use crate::rgb;
use mirui::render::{
    Canvas, FullFrameFactory, SwRasterizer, SwRenderer, SwRendererFactory,
    painter::Painter,
    path::Path,
    texture::{AlphaMode, ColorFormat, Texture, blend_straight_source_over},
};
use mirui::surface::framebuf::FramebufSurface;
use mirui::types::{Color, Fixed, PhysicalRect, Point, Rect as Bounds, Viewport};

pub type Rect = [i32; 4];

const RASTER: SwRasterizer = SwRasterizer::BASIC.with_path().with_gradient().with_arc();

pub struct Surface {
    pub(crate) language: crate::Language,
    pixels: Vec<u8>,
    width: i32,
    height: i32,
    scale: i32,
    cutout: Cutout,
    factory: SwRendererFactory,
    path: Path,
}

impl Default for Surface {
    fn default() -> Self {
        Self {
            language: Default::default(),
            pixels: Vec::new(),
            width: 0,
            height: 0,
            scale: 0,
            cutout: Cutout::default(),
            factory: SwRendererFactory::from_rasterizer(RASTER),
            path: Path::new(),
        }
    }
}

#[derive(Default)]
struct Cutout {
    shape: [i32; 3],
    mask: Vec<u8>,
}

fn renderer(pixels: &mut [u8], width: i32, height: i32) -> Option<SwRenderer<'_>> {
    let target = Texture::new(pixels, width as u16, height as u16, ColorFormat::RGBA8888).ok()?;
    Some(RASTER.renderer(target).with_alpha_mode(AlphaMode::Blend))
}

// Integer-positioned glyph masks and plots need no resampling. On opaque
// paper mirui's straight-alpha denominator reduces to a constant. Preserve
// the full source-over operation for glass and anti-aliased edges.
#[inline]
fn over(dst: &mut [u8], [r, g, b, a]: [u8; 4]) {
    if a == 0 {
        return;
    }
    if a == 255 || dst[3] == 0 {
        dst.copy_from_slice(&[r, g, b, a]);
    } else if dst[3] == 255 {
        over_opaque(dst, [r, g, b, a]);
    } else {
        let c = blend_straight_source_over(
            &Color::rgba(r, g, b, a),
            &Color::rgba(dst[0], dst[1], dst[2], dst[3]),
            a,
        );
        dst.copy_from_slice(&[c.r, c.g, c.b, c.a]);
    }
}

#[inline]
fn over_opaque(dst: &mut [u8], [r, g, b, a]: [u8; 4]) {
    let a = u16::from(a);
    let mix = |s, d| ((u16::from(s) * a + u16::from(d) * (255 - a) + 127) / 255) as u8;
    dst[0] = mix(r, dst[0]);
    dst[1] = mix(g, dst[1]);
    dst[2] = mix(b, dst[2]);
}

impl Surface {
    /// On an invalid resize leave the previous image intact.
    pub fn begin(&mut self, width: i32, height: i32, scale: i32, background: Option<u32>) -> bool {
        if !(1..=2).contains(&scale)
            || !(1..=16384).contains(&width)
            || !(1..=16384).contains(&height)
        {
            return false;
        }
        let (w, h) = (width * scale, height * scale);
        if w > 16384 || h > 16384 || w * h > 32 * 1024 * 1024 {
            return false;
        }
        let len = (w * h * 4) as usize;
        if self
            .pixels
            .try_reserve_exact(len.saturating_sub(self.pixels.len()))
            .is_err()
        {
            return false;
        }
        fonts::begin_frame();
        self.pixels.resize(len, 0);
        (self.width, self.height, self.scale) = (w, h, scale);
        let Some(mut canvas) = renderer(&mut self.pixels, w, h) else {
            return false;
        };
        if let Some(area) = PhysicalRect::new(0, 0, w as u16, h as u16) {
            canvas.clear(&area, &background.map_or(Color::rgba(0, 0, 0, 0), rgb));
        }
        canvas.flush().is_ok()
    }

    /// Replace whole interior rows with their unblended background. Call only
    /// when the retained geometry and scale match the previous frame.
    pub(crate) fn reset_rows(&mut self, rows: std::ops::Range<i32>, color: u32, alpha: u8) {
        fonts::begin_frame();
        let pitch = (self.width * self.scale * 4) as usize;
        let pixel = [(color >> 16) as u8, (color >> 8) as u8, color as u8, alpha];
        for p in
            self.pixels[rows.start as usize * pitch..rows.end as usize * pitch].chunks_exact_mut(4)
        {
            p.copy_from_slice(&pixel);
        }
    }

    pub fn pixels(&self) -> &[u8] {
        &self.pixels
    }

    fn bounds(&self) -> Bounds {
        Bounds::new(0, 0, self.width, self.height)
    }

    fn area(&self, rect: Rect) -> Option<Rect> {
        let [x, y, w, h] = rect.map(|v| v.clamp(-32768, 32768) * self.scale);
        (x < self.width && y < self.height && w > 0 && h > 0 && x + w > 0 && y + h > 0)
            .then_some([x, y, w, h])
    }

    fn paint(&mut self, draw: impl FnOnce(&mut Painter<'_, SwRenderer<'_>>, Bounds)) {
        let bounds = self.bounds();
        let (w, h) = (self.width as u16, self.height as u16);
        // Borrow the pixels for this draw and keep mirui's path and scanline
        // storage on the surface across icons, controls and frames.
        let Ok(mut target) = FramebufSurface::from_buffer(
            &mut self.pixels[..],
            w,
            h,
            ColorFormat::RGBA8888,
            |_, _| {},
        )
        .build() else {
            return;
        };
        if let Ok(canvas) = self
            .factory
            .try_make(&mut target, &Viewport::new(w, h, Fixed::ONE))
        {
            let mut canvas = canvas.with_alpha_mode(AlphaMode::Blend);
            draw(&mut Painter::new(&mut canvas), bounds);
            let _ = canvas.flush();
        }
    }

    pub fn fill(&mut self, rect: Rect, radius: i32, color: u32, alpha: u8) {
        let Some([x, y, w, h]) = self.area(rect) else {
            return;
        };
        let radius = radius.saturating_mul(self.scale).clamp(0, w.min(h) / 2);
        self.paint(|p, clip| {
            p.fill_rect(
                &Bounds::new(x, y, w, h),
                &clip,
                &rgb(color),
                Fixed::from_int(radius),
                alpha,
            );
        });
    }

    /// First layer on a cleared transparent target. The interior is a direct
    /// RGBA overwrite, only the four corners need mirui's edge coverage.
    pub(crate) fn panel_background(&mut self, radius: i32, color: u32, alpha: u8) {
        if alpha == 0 {
            return;
        }
        let (w, h) = (self.width, self.height);
        let r = radius.saturating_mul(self.scale).clamp(0, w.min(h) / 2);
        let ink = Color {
            a: alpha,
            ..rgb(color)
        };
        self.paint(|p, bounds| {
            for [x, y, width, height] in [
                [0, r, w, h - 2 * r],
                [r, 0, w - 2 * r, r],
                [r, h - r, w - 2 * r, r],
            ] {
                if let Some(area) =
                    PhysicalRect::new(x as u16, y as u16, width as u16, height as u16)
                {
                    p.backend.clear(&area, &ink);
                }
            }
            if r > 0 {
                for x in [0, w - r] {
                    for y in [0, h - r] {
                        p.fill_rect(
                            &bounds,
                            &Bounds::new(x, y, r, r),
                            &ink,
                            Fixed::from_int(r),
                            255,
                        );
                    }
                }
            }
        });
    }

    /// Punch a rounded hole for native material behind an opaque content page.
    /// mirui has no destination-out operator, so cache its coverage and remove
    /// just that fraction of destination alpha (the target is straight RGBA).
    pub(crate) fn clear(&mut self, rect: Rect, radius: i32) {
        let Some([x, y, w, h]) = self.area(rect) else {
            return;
        };
        let radius = radius.saturating_mul(self.scale).clamp(0, w.min(h) / 2);
        if radius == 0 {
            let left = x.max(0);
            let top = y.max(0);
            let width = (x + w).min(self.width) - left;
            let height = (y + h).min(self.height) - top;
            if let Some(area) =
                PhysicalRect::new(left as u16, top as u16, width as u16, height as u16)
            {
                self.paint(|p, _| p.backend.clear(&area, &Color::rgba(0, 0, 0, 0)));
            }
            return;
        }
        let cutout = &mut self.cutout;
        if cutout.shape != [w, h, radius] {
            if i64::from(w) * i64::from(h) > 4 * 1024 * 1024 {
                return;
            }
            let mut mask = vec![0; (w * h * 4) as usize];
            {
                let Some(mut canvas) = renderer(&mut mask, w, h) else {
                    return;
                };
                let area = Bounds::new(0, 0, w, h);
                canvas.fill_rect(&area, &area, &rgb(0), Fixed::from_int(radius), 255);
                if canvas.flush().is_err() {
                    return;
                }
            }
            cutout.mask = mask.chunks_exact(4).map(|p| 255 - p[3]).collect();
            cutout.shape = [w, h, radius];
        }
        for row in y.max(0)..(y + h).min(self.height) {
            let left = x.max(0);
            let n = ((x + w).min(self.width) - left) as usize;
            let dest = ((row * self.width + left) * 4) as usize;
            let src = ((row - y) * w + left - x) as usize;
            for (p, a) in self.pixels[dest..dest + n * 4]
                .chunks_exact_mut(4)
                .zip(&cutout.mask[src..])
            {
                p[3] = ((u16::from(p[3]) * u16::from(*a) + 127) / 255) as u8;
            }
        }
    }

    pub(crate) fn blit(&mut self, rect: Rect, rgba: &[u8]) {
        self.blit_with(rect, rgba, over);
    }

    /// The dashboard plots have an opaque backing. Without per-pixel alpha
    /// branches the compiler can blend multiple adjacent samples at once.
    pub(crate) fn blit_opaque(&mut self, rect: Rect, rgba: &[u8]) {
        self.blit_with(rect, rgba, over_opaque);
    }

    fn blit_with(&mut self, rect: Rect, rgba: &[u8], blend: impl Fn(&mut [u8], [u8; 4])) {
        let Some([x, y, w, h]) = self.area(rect) else {
            return;
        };
        if w > 16384 || h > 16384 || rgba.len() != (w * h * 4) as usize {
            return;
        }
        let left = x.max(0);
        let len = ((x + w).min(self.width) - left) as usize * 4;
        for row in y.max(0)..(y + h).min(self.height) {
            let dest = ((row * self.width + left) * 4) as usize;
            let src = (((row - y) * w + left - x) * 4) as usize;
            let target = &mut self.pixels[dest..dest + len];
            let source = &rgba[src..src + len];
            // Trend grids and sparse curves leave long transparent runs.
            let mix = |d: &mut [u8], s: &[u8]| {
                for (d, s) in d.chunks_exact_mut(4).zip(s.chunks_exact(4)) {
                    blend(d, [s[0], s[1], s[2], s[3]]);
                }
            };
            let mut dst = target.chunks_exact_mut(64);
            let mut src = source.chunks_exact(64);
            for (d, s) in dst.by_ref().zip(src.by_ref()) {
                if s != [0; 64] {
                    mix(d, s);
                }
            }
            mix(dst.into_remainder(), src.remainder());
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn at(surface: &Surface, x: i32, y: i32) -> &[u8] {
        let i = ((surface.width * y + x) * surface.scale * 4) as usize;
        &surface.pixels()[i..i + 4]
    }

    #[test]
    fn rounded_panel_matches_the_full_blend() {
        let (mut fast, mut reference) = (Surface::default(), Surface::default());
        for scale in [1, 2] {
            for (w, h, radius, alpha) in [
                (336, 384, 24, 68),
                (133, 66, 24, 140),
                (82, 17, 24, 255),
                (12, 12, 6, 1),
                (32, 81, 0, 113),
            ] {
                assert!(fast.begin(w, h, scale, None));
                assert!(reference.begin(w, h, scale, None));
                fast.panel_background(radius, 0xfaf9f5, alpha);
                reference.fill([0, 0, w, h], radius, 0xfaf9f5, alpha);
                assert!(fast.pixels() == reference.pixels(), "{w}×{h} @{scale}");
            }
        }
    }

    #[test]
    fn sparse_plots_match_source_over_including_clipped_tails() {
        let (mut fast, mut reference) = (Surface::default(), Surface::default());
        for scale in [1, 2] {
            for paper in [0xfaf9f5, 0x1c1d1c, 0x0788fe] {
                for s in [&mut fast, &mut reference] {
                    assert!(s.begin(53, 23, scale, Some(paper)));
                }
                let mut tile: Vec<u8> = (0..49 * 17 * scale * scale)
                    .flat_map(|i| [i as u8, 0xfe, 0x20, (i * 97) as u8])
                    .collect();
                // Cover transparent blocks, an unaligned leading crop and a
                // partially visible final block against varying destinations.
                tile[..320].fill(0);
                for rect in [[0, 0, 49, 17], [-5, -2, 49, 17], [21, 11, 49, 17]] {
                    fast.blit_opaque(rect, &tile);
                    reference.blit(rect, &tile);
                    assert_eq!(fast.pixels(), reference.pixels());
                }
            }
        }
    }

    #[test]
    fn clipped_rgba_matches_mirui_over_paper_and_glass() {
        let (mut fast, mut reference) = (Surface::default(), Surface::default());
        for scale in [1, 2] {
            for alpha in [0, 1, 68, 140, 254, 255] {
                for s in [&mut fast, &mut reference] {
                    assert!(s.begin(34, 15, scale, None));
                    s.fill([0, 0, 34, 15], 0, 0x0788fe, alpha);
                }
                for [x, y] in [[0, 0], [-5, -3], [28, 10]] {
                    let (w, h) = (32 * scale, 12 * scale);
                    let tile: Vec<u8> = (0..w * h)
                        .flat_map(|i| [i as u8, 0xfe, 0x20, (i * 97) as u8])
                        .collect();
                    fast.blit([x, y, 32, 12], &tile);
                    let src = Texture::from_ref(&tile, w as u16, h as u16, ColorFormat::RGBA8888)
                        .unwrap();
                    reference.paint(|p, clip| {
                        p.draw_image(
                            &src,
                            &Bounds::new(0, 0, w, h),
                            Point::new(x * scale, y * scale),
                            Point::new(w, h),
                            &clip,
                            255,
                        )
                    });
                    assert!(
                        fast.pixels() == reference.pixels(),
                        "{x},{y} @{scale}, {alpha}"
                    );
                }
            }
        }
    }

    #[test]
    fn reuse_clip_and_cut_out_the_material_without_erasing_the_page() {
        for scale in [1, 2] {
            let mut s = Surface::default();
            assert!(s.begin(60, 30, scale, Some(0xfaf9f5)));
            let address = s.pixels().as_ptr();
            s.clear([10, 5, 40, 20], 10);
            assert_eq!(at(&s, 10, 5), &[250, 249, 245, 255]);
            assert_eq!(at(&s, 30, 15)[3], 0);
            s.fill([10, 5, 40, 20], 10, 0x123456, 145);
            assert_eq!(at(&s, 30, 15), &[18, 52, 86, 145]);
            assert!(!s.begin(i32::MAX, 20, scale, None));
            assert_eq!(at(&s, 30, 15), &[18, 52, 86, 145]);
            assert!(s.begin(60, 30, scale, None));
            assert_eq!(address, s.pixels().as_ptr());
            assert!(s.pixels().iter().all(|v| *v == 0));
            let tile = [19u8, 37, 56, 123].repeat((scale * scale * 4 * 4) as usize);
            s.blit([-2, -1, 4, 4], &tile);
            assert_eq!(at(&s, 0, 0), &tile[..4]);
            assert_eq!(at(&s, 2, 0), &[0; 4]);
            s.clear([-10, -10, 20, 20], 6);
            assert_eq!(at(&s, 0, 0)[3], 0);
        }
    }

    #[test]
    fn glyphs_are_visible_and_clipped_at_both_scales() {
        let mut s = Surface::default();
        for scale in [1, 2] {
            for (label, style) in [
                ("CPU", ""),
                ("GPU", "bold"),
                ("Peakmon", "bold serif"),
                ("↑1.2M", "mono right"),
            ] {
                assert!(s.begin(100, 28, scale, None));
                assert!(s.measure(label, 13, style) > 14);
                s.text([10, 3, 80, 22], label, 13, 0x141413, style);
                let ink = s.pixels().chunks_exact(4).filter(|p| p[3] != 0).count();
                assert!(ink > 25, "missing visible text {label}");
            }
            s.begin(100, 28, scale, None);
            s.text([10, 3, 42, 22], "Long process name 1234", 13, 0x141413, "");
            let mut ink = 0;
            for (i, pixel) in s.pixels().chunks_exact(4).enumerate() {
                if pixel[3] != 0 {
                    let i = i as i32;
                    assert!((10..52).contains(&(i % s.width / scale)));
                    assert!((3..25).contains(&(i / s.width / scale)));
                    ink += 1;
                }
            }
            assert!(ink > 20);
        }
    }

    #[cfg(target_os = "macos")]
    #[test]
    fn chinese_labels_do_not_resolve_to_the_same_missing_glyph() {
        let mut s = Surface::default();
        for style in ["", "bold"] {
            let mut mask = |text: &str| {
                s.begin(28, 28, 2, None);
                s.text([0, 0, 28, 28], text, 18, 0x141413, style);
                assert!(s.pixels().chunks_exact(4).any(|p| p[3] > 128));
                s.pixels().to_vec()
            };
            assert_ne!(mask("仪"), mask("表"));
        }
    }
}
