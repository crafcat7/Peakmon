//! Shared time series. Hosts supply the axis, normalized samples and gaps,
//! and composite the resulting straight RGBA over their own window material.
use mirui::render::{
    Canvas, FillRule, FullFrameFactory, GradientStop, GradientUnits, LineCap, LineJoin,
    LinearGradient, Paint, SpreadMode, SwRasterizer, SwRendererFactory,
    path::Path,
    texture::{AlphaMode, ColorFormat, Texture, blend_straight_source_over},
};
use mirui::surface::framebuf::FramebufSurface;
use mirui::types::{Color, Fixed, Point, Rect, Transform, Viewport};
use std::cell::RefCell;

pub struct TrendPoint {
    pub age_ms: u64,
    pub percent: f64,
    pub starts_segment: bool,
}

pub struct CpuTrend<'a> {
    pub points: &'a [TrendPoint],
    pub window_ms: u64,
    pub maximum: u32,
    pub width: u32,
    pub height: u32,
    pub scale: u32,
    pub dark: bool,
}

// The host only lends its buffer for the lifetime of each surface.
struct Scratch {
    factory: SwRendererFactory,
    line: Path,
    area: Path,
    whiskers: Path,
    grid: Grid,
}

#[derive(Default)]
struct Grid {
    key: (u16, u16, u32, bool),
    dots: Vec<(u32, Color)>,
}

impl Grid {
    // Convert only the filled bounds. Pixels outside the plot area or
    // without a sample stay transparent until the grid is applied.
    fn resolve(&self, pixels: &mut [u8], tint: Color, mask: Option<Rect>) {
        if let Some(area) = mask {
            let (x0, y0, x1, y1) = area.pixel_bounds();
            let pitch = usize::from(self.key.0) * 4;
            let rows = &mut pixels[y0 as usize * pitch..y1 as usize * pitch];
            for row in rows.chunks_exact_mut(pitch) {
                tint_mask(&mut row[x0 as usize * 4..x1 as usize * 4], tint);
            }
        }
        for &(offset, background) in &self.dots {
            let i = offset as usize;
            let pixel = &mut pixels[i..i + 4];
            let c = blend_straight_source_over(&tint, &background, pixel[3]);
            pixel.copy_from_slice(&[c.r, c.g, c.b, c.a]);
        }
    }
}

struct Style<'a> {
    tint: Color,
    live: bool,
    stepped: bool,
    ranges: &'a [(f64, f64)],
}

thread_local! {
    static SCRATCH: RefCell<Scratch> = RefCell::new(Scratch {
        factory: SwRendererFactory::from_rasterizer(SwRasterizer::BASIC.with_path().with_gradient()),
        line: Path::new(),
        area: Path::new(),
        whiskers: Path::new(),
        grid: Grid::default(),
    });
}

impl CpuTrend<'_> {
    /// Original CPU palette used by the v1 ABI.
    pub fn draw(&self, pixels: &mut [u8]) -> Option<()> {
        self.draw_color(pixels, super::cpu_colors(self.dark).1, true)
    }

    /// Render one stored or live series using an sRGB 0xRRGGBB tint.
    /// An interrupted stream keeps its trace without a live endpoint.
    pub fn draw_tinted(&self, pixels: &mut [u8], tint_rgb: u32, live: bool) -> Option<()> {
        self.draw_color(pixels, super::rgb(tint_rgb), live)
    }

    fn draw_color(&self, pixels: &mut [u8], tint: Color, live: bool) -> Option<()> {
        self.render(
            pixels,
            Style {
                tint,
                live,
                stepped: false,
                ranges: &[],
            },
        )
    }

    /// A bucket's extrema are separate from the line value. Never connect
    /// ranges between buckets or interpolate a discrete pressure level.
    pub fn draw_timeline(
        &self,
        pixels: &mut [u8],
        tint_rgb: u32,
        live: bool,
        stepped: bool,
        ranges: &[(f64, f64)],
    ) -> Option<()> {
        self.render(
            pixels,
            Style {
                tint: super::rgb(tint_rgb),
                live,
                stepped,
                ranges,
            },
        )
    }

    fn render(&self, pixels: &mut [u8], style: Style<'_>) -> Option<()> {
        if !(1..=2).contains(&self.scale)
            || !(16..=4096).contains(&self.width)
            || !(16..=2048).contains(&self.height)
            || !(1..=100).contains(&self.maximum)
            || self.window_ms == 0
            || (style.live && self.points.is_empty())
            || (!style.ranges.is_empty() && style.ranges.len() != self.points.len())
            || style.ranges.iter().any(|&(lo, hi)| {
                !(0.0..=f64::from(self.maximum)).contains(&lo)
                    || !(lo..=f64::from(self.maximum)).contains(&hi)
            })
            || self.points.iter().any(|p| {
                p.age_ms > self.window_ms || !(0.0..=f64::from(self.maximum)).contains(&p.percent)
            })
            || self.points.windows(2).any(|p| p[0].age_ms <= p[1].age_ms)
        {
            return None;
        }
        let w = (self.width * self.scale) as u16;
        let h = (self.height * self.scale) as u16;
        if pixels.len() != usize::from(w) * usize::from(h) * 4 {
            return None;
        }
        // White on black gives exact coverage via mirui's constant-row
        // gradient kernel. For a single area, apply the grid only before
        // stroking. Multiple segments can overlap and need full paint order.
        let mask = self.height > 32
            && self.points.len() > 1
            && !self.points[1..].iter().any(|p| p.starts_segment);
        SCRATCH
            .try_with(|slot| {
                let mut scratch = slot.try_borrow_mut().ok()?;
                self.paint(pixels, w, h, &mut scratch, style, mask)
            })
            .ok()?
    }

    fn draw_grid(&self, canvas: &mut impl Canvas, clip: Rect) {
        let px = |v: f64| Fixed::from_f32((v * f64::from(self.scale)) as f32);
        let inset = px(4.0);
        let right = clip.w - inset;
        let bottom = clip.h - inset;
        let ink = super::cpu_colors(self.dark).0;
        let mut grid = Path::new();
        for i in 0..=4 {
            let x = inset + (right - inset) * i / 4;
            grid.move_to(Point::new(x, inset))
                .line_to(Point::new(x, bottom));
        }
        for y in [inset, clip.h / 2] {
            grid.move_to(Point::new(inset, y))
                .line_to(Point::new(right, y));
        }
        let mut baseline = Path::new();
        baseline
            .move_to(Point::new(inset, bottom))
            .line_to(Point::new(right, bottom));
        for (path, opacity, dash) in [
            (&grid, 41, &[px(2.0), px(3.0)][..]),
            (&baseline, 51, &[][..]),
        ] {
            canvas.stroke_path(
                path,
                &clip,
                px(0.7),
                &Paint::Color(ink),
                opacity,
                LineCap::Butt,
                LineJoin::Miter,
                px(4.0),
                dash,
            );
        }
    }

    fn paint(
        &self,
        pixels: &mut [u8],
        w: u16,
        h: u16,
        scratch: &mut Scratch,
        style: Style<'_>,
        mask: bool,
    ) -> Option<()> {
        let Style {
            tint,
            live: show_live,
            stepped,
            ranges,
        } = style;
        let miniature = self.height <= 32;
        let clip = Rect::new(0, 0, i32::from(w), i32::from(h));
        pixels.fill(0);
        if !miniature {
            let grid = &mut scratch.grid;
            let key = (w, h, self.scale, self.dark);
            if grid.key != key {
                let target = Texture::new(pixels, w, h, ColorFormat::RGBA8888).ok()?;
                let mut canvas = SwRasterizer::BASIC
                    .with_path()
                    .renderer(target)
                    .with_alpha_mode(AlphaMode::Blend);
                self.draw_grid(&mut canvas, clip);
                canvas.flush().ok()?;
                drop(canvas);
                // Reuse only the nonempty pixels across all three series.
                grid.dots.clear();
                for (i, p) in pixels.chunks_exact_mut(4).enumerate() {
                    if p[3] != 0 {
                        grid.dots
                            .push(((i * 4) as u32, Color::rgba(p[0], p[1], p[2], p[3])));
                        p.fill(0);
                    }
                }
                grid.key = key;
            }
            if !mask {
                grid.resolve(pixels, tint, None);
            }
        }
        let mut surface =
            FramebufSurface::from_buffer(&mut *pixels, w, h, ColorFormat::RGBA8888, |_, _| {})
                .build()
                .ok()?;
        let mut canvas = scratch
            .factory
            .try_make(&mut surface, &Viewport::new(w, h, Fixed::ONE))
            .ok()?
            .with_alpha_mode(if miniature || mask {
                AlphaMode::Opaque
            } else {
                AlphaMode::Blend
            });

        let px = |v: f64| Fixed::from_f32((v * f64::from(self.scale)) as f32);
        let inset = px(4.0);
        let right = clip.w - inset;
        let bottom = clip.h - inset;
        let accent = if miniature {
            Color::rgb(255, 255, 255)
        } else {
            tint
        };
        const MASK_STOPS: [GradientStop; 2] = [
            GradientStop::new(Fixed::ZERO, Color::rgba(255, 255, 255, 66)),
            GradientStop::new(Fixed::ONE, Color::rgba(255, 255, 255, 9)),
        ];
        let fill = Paint::LinearGradient(LinearGradient {
            start: Point::new(0, inset),
            end: Point::new(0, bottom),
            stops: if miniature || mask {
                (&MASK_STOPS[..]).into()
            } else {
                vec![
                    GradientStop::new(Fixed::ZERO, accent.scale_alpha(66)),
                    GradientStop::new(Fixed::ONE, accent.scale_alpha(9)),
                ]
                .into()
            },
            spread: SpreadMode::Pad,
            units: GradientUnits::UserSpaceOnUse,
            transform: Transform::IDENTITY,
        });

        // Never interpolate across a missing interval, even in the shaded area.
        let ordinate =
            |p: f64| bottom - px(f64::from(self.height - 8) * p / f64::from(self.maximum));
        let position = |point: &TrendPoint| {
            Point::new(
                right - px(f64::from(self.width - 8) * point.age_ms as f64 / self.window_ms as f64),
                ordinate(point.percent),
            )
        };
        let line = &mut scratch.line;
        let area = &mut scratch.area;
        for segment in self.points.chunk_by(|_, next| !next.starts_segment) {
            let first = position(segment.first()?);
            let last = segment.last()?;
            let end = position(last);
            if segment.len() > 1 {
                line.clear().move_to(first);
                area.clear().move_to(first);
                let mut previous = first;
                for p in &segment[1..] {
                    let pt = position(p);
                    if stepped && previous.y != pt.y {
                        let corner = Point::new(pt.x, previous.y);
                        line.line_to(corner);
                        area.line_to(corner);
                    }
                    line.line_to(pt);
                    area.line_to(pt);
                    previous = pt;
                }
                area.line_to(Point::new(end.x, bottom))
                    .line_to(Point::new(first.x, bottom))
                    .close();
                canvas.fill_path(
                    area,
                    &clip,
                    &fill,
                    if miniature { 115 } else { 255 },
                    FillRule::NonZero,
                );
                if mask {
                    let resolve = &mut |target: &mut Texture<'_>| {
                        scratch
                            .grid
                            .resolve(target.pixels_mut()?.bytes_mut(), tint, area.bbox());
                        Ok(())
                    };
                    mirui::render::Renderer::modify_target_region(&mut canvas, &clip, resolve)
                        .ok()?
                        .then_some(())?;
                    canvas = canvas.with_alpha_mode(AlphaMode::Blend);
                }
                canvas.stroke_path(
                    line,
                    &clip,
                    px(if miniature { 1.5 } else { 1.8 }),
                    &Paint::Color(accent),
                    255,
                    LineCap::Round,
                    LineJoin::Round,
                    px(4.0),
                    &[],
                );
            }
            let live = show_live && last.age_ms == self.points.last()?.age_ms;
            if live || segment.len() == 1 {
                let radius = if miniature {
                    1.5
                } else if live {
                    3.1
                } else {
                    1.7
                };
                for (r, color) in [
                    (radius + 1.25, Color::rgba(255, 255, 255, 214)),
                    (radius, accent),
                ] {
                    if miniature && r > radius {
                        continue;
                    }
                    let r = px(r);
                    let bounds = Rect::new(end.x - r, end.y - r, r * 2, r * 2);
                    canvas.fill_rect(&bounds, &clip, &color, r, 255);
                }
            }
        }
        if !ranges.is_empty() {
            let whiskers = scratch.whiskers.clear();
            let mut has_range = false;
            for (point, &(lo, hi)) in self.points.iter().zip(ranges) {
                if hi > lo {
                    let x = position(point).x;
                    whiskers
                        .move_to(Point::new(x, ordinate(lo)))
                        .line_to(Point::new(x, ordinate(hi)));
                    has_range = true;
                }
            }
            if has_range {
                canvas.stroke_path(
                    whiskers,
                    &clip,
                    px(1.0),
                    &Paint::Color(accent),
                    115,
                    LineCap::Butt,
                    LineJoin::Miter,
                    px(4.0),
                    &[],
                );
            }
        }
        canvas.flush().ok()?;
        drop(canvas);
        if miniature {
            tint_mask(pixels, tint);
        }
        Some(())
    }
}

fn tint_mask(pixels: &mut [u8], tint: Color) {
    for pixel in pixels.chunks_exact_mut(4) {
        let a = pixel[0];
        let mask = 0u8.wrapping_sub(u8::from(a != 0));
        pixel.copy_from_slice(&[tint.r & mask, tint.g & mask, tint.b & mask, a]);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sample(age_ms: u64, percent: f64, starts_segment: bool) -> TrendPoint {
        TrendPoint {
            age_ms,
            percent,
            starts_segment,
        }
    }

    fn plot(points: &[TrendPoint], scale: u32) -> CpuTrend<'_> {
        // 240 × 100 pt inside the insets, so a second is four points.
        CpuTrend {
            points,
            window_ms: 60_000,
            maximum: 100,
            width: 248,
            height: 108,
            scale,
            dark: true,
        }
    }

    #[test]
    fn cached_grid_matches_fresh_raster_at_the_same_pixel_size() {
        let mut chart = plot(&[], 1);
        let mut actual = vec![0; 248 * 108 * 4];
        for (scale, dark) in [(1, false), (1, true), (2, true), (2, false), (1, false)] {
            chart.scale = scale;
            chart.width = 248 / scale;
            chart.height = 108 / scale;
            chart.dark = dark;
            let mut expected = vec![0; actual.len()];
            {
                let mut target = FramebufSurface::from_buffer(
                    &mut expected,
                    248,
                    108,
                    ColorFormat::RGBA8888,
                    |_, _| {},
                )
                .build()
                .unwrap();
                let mut factory = SwRendererFactory::from_rasterizer(
                    SwRasterizer::BASIC.with_path().with_gradient(),
                );
                let mut canvas = factory
                    .try_make(&mut target, &Viewport::new(248, 108, Fixed::ONE))
                    .unwrap()
                    .with_alpha_mode(AlphaMode::Blend);
                chart.draw_grid(&mut canvas, Rect::new(0, 0, 248, 108));
                canvas.flush().unwrap();
            }
            for tint in [0x2c695f, 0x496c9b] {
                actual.fill(0xff);
                chart.draw_tinted(&mut actual, tint, false).unwrap();
                assert!(actual == expected, "@{scale}, dark={dark}");
            }
        }
    }

    #[test]
    fn masked_fill_matches_straight_alpha_over_the_grid() {
        let points = [
            sample(58_432, 0.0, true),
            sample(45_010, 100.0, false),
            sample(29_075, 13.25, false),
            sample(0, 62.73, false),
        ];
        for (scale, dark, tint) in [(1, false, 0x2c695f), (2, true, 0xf7b55c), (2, false, 0)] {
            let mut chart = plot(&points, scale);
            chart.dark = dark;
            let (w, h) = ((chart.width * scale) as u16, (chart.height * scale) as u16);
            let mut fast = vec![0xff; usize::from(w) * usize::from(h) * 4];
            let mut reference = fast.clone();
            for stepped in [true, false] {
                chart
                    .draw_timeline(&mut fast, tint, true, stepped, &[])
                    .unwrap();
                let style = Style {
                    tint: super::super::rgb(tint),
                    live: true,
                    stepped,
                    ranges: &[],
                };
                SCRATCH
                    .with(|s| chart.paint(&mut reference, w, h, &mut s.borrow_mut(), style, false))
                    .unwrap();
                assert!(
                    fast == reference,
                    "@{scale}, dark={dark}, stepped={stepped}"
                );
            }
        }
    }

    #[test]
    fn host_color_and_live_marker_are_independent_of_the_grid() {
        let points = [sample(60_000, 50.0, true), sample(0, 50.0, false)];
        let mut pixels = vec![0; 248 * 108 * 4];
        let at = |x: usize, y: usize| (y * 248 + x) * 4;
        let grid = plot(&[], 1);
        grid.draw_tinted(&mut pixels, 0x123456, false).unwrap();
        assert!(pixels.iter().any(|&p| p != 0));
        assert!(grid.draw_tinted(&mut pixels, 0x123456, true).is_none());
        let series = plot(&points, 1);
        series.draw_tinted(&mut pixels, 0x123456, false).unwrap();
        let center = at(30, 54);
        assert_eq!(&pixels[center..center + 3], &[0x12, 0x34, 0x56]);
        let marker = at(242, 52);
        let before = pixels[marker + 3];
        series.draw_tinted(&mut pixels, 0xabcdef, true).unwrap();
        assert!(pixels[marker + 3] > before);
        assert_eq!(&pixels[center..center + 3], &[0xab, 0xcd, 0xef]);
    }

    #[test]
    fn miniature_reuses_scratch_without_carrying_color_or_bridging_gaps() {
        let points = [
            sample(60_000, 75.0, true),
            sample(45_000, 75.0, false),
            sample(15_000, 25.0, true),
            sample(0, 25.0, false),
        ];
        for scale in [2, 1, 2] {
            let s = scale as usize;
            let mut pixels = vec![255; 86 * 28 * 4 * s * s];
            for dark in [false, true] {
                let chart = CpuTrend {
                    width: 86,
                    height: 28,
                    dark,
                    ..plot(&points, scale)
                };
                chart.draw(&mut pixels).unwrap();
                let (_, tint) = super::super::cpu_colors(dark);
                for px in pixels.chunks_exact(4) {
                    if px[3] == 0 {
                        assert_eq!(px, [0; 4]);
                    } else {
                        assert_eq!(px[..3], [tint.r, tint.g, tint.b]);
                    }
                }
                let alpha = |x: usize, y: usize| pixels[(y * s * 86 * s + x * s) * 4 + 3];
                assert!(alpha(14, 9) > 150);
                assert!(alpha(14, 13) > alpha(14, 21) && alpha(14, 21) > 0);
                assert!((0..28).all(|y| alpha(43, y) == 0));
                assert_eq!(alpha(82, 19), 255);
            }
        }
    }

    #[test]
    fn leaves_gaps_in_both_trace_and_fill() {
        let points = [
            sample(60_000, 75.0, true),
            sample(45_000, 75.0, false),
            sample(20_000, 75.0, true),
            sample(2_500, 75.0, false),
        ];
        for scale in [1, 2] {
            let chart = plot(&points, scale);
            let s = scale as usize;
            let mut pixels = vec![255; 248 * 108 * 4 * s * s];
            chart.draw(&mut pixels).unwrap();
            let alpha = |x: usize, y: usize| pixels[(y * s * 248 * s + x * s) * 4 + 3];
            assert!(alpha(30, 29) > 160 && alpha(180, 29) > 160);
            assert!(alpha(30, 40) > alpha(30, 90) && alpha(30, 40) < 70);
            assert_eq!((alpha(100, 29), alpha(100, 65)), (0, 0));
            assert_eq!(alpha(30, 15), 0);
            // Cached readings stay at their true age, including the endpoint.
            assert_eq!(alpha(234, 29), 255);
            assert_eq!(alpha(241, 29), 0);
            assert!(alpha(30, 104) > 0);
        }
    }

    #[test]
    fn draws_isolated_zero_and_peak_and_discards_previous_trace() {
        let samples: Vec<_> = (0..=60)
            .rev()
            .map(|t| sample(t * 1000, if t % 2 == 0 { 100.0 } else { 0.0 }, t == 60))
            .collect();
        let mut pixels = vec![0; 248 * 108 * 4];
        plot(&samples, 1).draw(&mut pixels).unwrap();
        let alpha = |x, y| (y * 248usize + x) * 4 + 3;
        assert!(pixels[alpha(26, 54)] > 150);
        let pair = [sample(51_000, 0.0, true), sample(0, 25.0, true)];
        let mut chart = plot(&pair, 1);
        chart.maximum = 25;
        chart.draw(&mut pixels).unwrap();
        assert_eq!(pixels[alpha(40, 104)], 255);
        assert_eq!(pixels[alpha(244, 4)], 255);
        assert_eq!(pixels[alpha(26, 62)], 0);
    }

    #[test]
    fn pressure_steps_and_bucket_extrema_keep_their_sample_positions() {
        let samples = [
            sample(60_000, 20., true),
            sample(40_000, 80., false),
            sample(0, 80., true),
        ];
        for scale in [1, 2] {
            let plot = plot(&samples, scale);
            let s = scale as usize;
            let mut rgba = vec![0; 248 * 108 * 4 * s * s];
            let alpha = |x: usize, y: usize| ((y * 248 * s + x) * s) * 4 + 3;
            plot.draw_timeline(
                &mut rgba,
                0x2c695f,
                false,
                true,
                &[(20., 20.), (10., 95.), (80., 80.)],
            )
            .unwrap();
            assert!(rgba[alpha(42, 84)] > 100); // previous level held until x=84
            assert_eq!(rgba[alpha(42, 52)], 0); // no diagonal
            assert!(rgba[alpha(84, 16)] > 0); // peak above the line
            assert_eq!(rgba[alpha(85, 16)], 0);
            assert_eq!(rgba[alpha(150, 24)], 0); // no line across a gap
            for invalid in [
                vec![(20., 20.)],
                vec![(80., 10.); 3],
                vec![(0., f64::NAN); 3],
            ] {
                assert!(
                    plot.draw_timeline(&mut rgba, 0, false, false, &invalid)
                        .is_none()
                );
            }
        }
    }

    #[test]
    fn invalid_data_or_output_rejected() {
        let mut pixels = vec![0; 248 * 108 * 4];
        for points in [
            vec![],
            vec![sample(0, f64::NAN, true)],
            vec![sample(60_001, 10.0, true)],
            vec![sample(0, 20.0, true), sample(1000, 20.0, false)],
        ] {
            assert!(plot(&points, 1).draw(&mut pixels).is_none());
        }
        assert!(
            plot(&[sample(0, 0.0, true)], 1)
                .draw(&mut pixels[1..])
                .is_none()
        );
    }
}
