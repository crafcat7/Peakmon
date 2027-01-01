//! Small vector symbols in a common 24-unit grid.
use super::*;
use mirui::render::{LineCap, LineJoin, Paint, path::Path};

impl Surface {
    pub fn ring(&mut self, rect: Rect, percent: f64, color: u32) {
        let Some([x, y, w, h]) = self.area(rect) else {
            return;
        };
        let scale = self.scale;
        let center = Point::new(x + w / 2, y + h / 2);
        let radius = Fixed::from_f32(w.min(h) as f32 * 0.5 - scale as f32);
        let stroke = Fixed::from_int(2 * scale);
        if radius <= Fixed::ZERO {
            return;
        }
        self.paint(|p, clip| {
            let mut arc = |end, alpha| {
                p.draw_arc(
                    center,
                    radius,
                    Fixed::from_int(-90),
                    Fixed::from_f32(end),
                    &clip,
                    stroke,
                    &rgb(color),
                    alpha,
                )
            };
            arc(270., 42);
            if percent.is_finite() && percent > 0. {
                arc((percent.min(100.) * 3.6 - 90.) as f32, 255);
            }
        });
    }

    pub(crate) fn icon(&mut self, rect: Rect, name: &str, color: u32) {
        let Some([x, y, w, h]) = self.area(rect) else {
            return;
        };
        let side = w.min(h);
        if side > 512 {
            return;
        }
        let unit = |v: i32| Fixed::from_f32((v * side) as f32 / 24.);
        let at = |u, v| {
            Point::new(
                Fixed::from_int(x + (w - side) / 2) + unit(u),
                Fixed::from_int(y + (h - side) / 2) + unit(v),
            )
        };
        let weight = Fixed::from_f32((side as f32 * 0.084).max(1.));
        let ink = rgb(color);
        let mut path = std::mem::take(&mut self.path);
        path.clear();
        self.paint(|p, clip| {
            let stroke = |p: &mut Painter<'_, SwRenderer<'_>>, path: &Path| {
                p.stroke_path(
                    path,
                    &clip,
                    weight,
                    &Paint::Color(ink),
                    255,
                    LineCap::Round,
                    LineJoin::Round,
                    Fixed::from_int(2),
                    &[],
                )
            };
            let border = |p: &mut Painter<'_, SwRenderer<'_>>, u, v, a, b, r| {
                let origin = at(u, v);
                stroke(
                    p,
                    &Path::rounded_rect(origin.x, origin.y, unit(a), unit(b), unit(r)),
                );
            };
            let dot = |p: &mut Painter<'_, SwRenderer<'_>>, u, v, r| {
                let center = at(u, v);
                let radius = Fixed::from_f32(side as f32 * r / 24.);
                let area =
                    Bounds::new(center.x - radius, center.y - radius, radius * 2, radius * 2);
                p.fill_rect(&area, &clip, &ink, radius, 255);
            };
            let arc = |p: &mut Painter<'_, SwRenderer<'_>>, u, v, r, start, end| {
                stroke(
                    p,
                    &Path::arc(
                        at(u, v),
                        unit(r),
                        Fixed::from_int(start),
                        Fixed::from_int(end),
                    ),
                );
            };
            let mut line = |points: &[(i32, i32)]| {
                let (u, v) = points[0];
                path.move_to(at(u, v));
                for &(u, v) in &points[1..] {
                    path.line_to(at(u, v));
                }
            };
            match name {
                "dashboard" => {
                    arc(p, 12, 13, 10, -217, 37);
                    line(&[(4, 19), (20, 19)]);
                    line(&[(12, 13), (16, 8)]);
                    for (u, v) in [(6, 12), (8, 8), (12, 6), (18, 12)] {
                        dot(p, u, v, 1.1);
                    }
                }
                "resources" => {
                    for (u, v) in [(3, 3), (14, 3), (3, 14), (14, 14)] {
                        border(p, u, v, 7, 7, 2);
                    }
                }
                "history" => {
                    line(&[(2, 3), (2, 21), (22, 21)]);
                    line(&[(6, 15), (11, 10), (15, 13), (22, 6)]);
                }
                "settings" => {
                    for (u, v) in [(8, 5), (16, 12), (9, 19)] {
                        line(&[(2, v), (u - 2, v)]);
                        line(&[(u + 2, v), (22, v)]);
                        border(p, u - 2, v - 2, 4, 4, 1);
                    }
                }
                "cpu" => {
                    border(p, 5, 5, 14, 14, 2);
                    border(p, 9, 9, 6, 6, 1);
                    for a in [8, 12, 16] {
                        for (i, j) in [(2, 5), (19, 22)] {
                            line(&[(a, i), (a, j)]);
                            line(&[(i, a), (j, a)]);
                        }
                    }
                }
                "gpu" => {
                    border(p, 2, 4, 20, 14, 2);
                    line(&[(12, 18), (12, 21)]);
                    line(&[(8, 21), (16, 21)]);
                }
                "power" => line(&[
                    (14, 2),
                    (4, 14),
                    (11, 14),
                    (10, 22),
                    (20, 10),
                    (13, 10),
                    (14, 2),
                ]),
                "memory" => {
                    border(p, 2, 6, 20, 11, 1);
                    for a in [6, 10, 14, 18] {
                        line(&[(a, 10), (a, 12)]);
                        line(&[(a, 17), (a, 19)]);
                    }
                }
                "disk" => {
                    border(p, 2, 13, 20, 6, 2);
                    line(&[(2, 15), (6, 5), (18, 5), (22, 15)]);
                    dot(p, 6, 16, 1.);
                }
                "network" => {
                    for r in [6, 11, 16] {
                        arc(p, 12, 20, r, -130, -50);
                    }
                    dot(p, 12, 20, 1.5);
                }
                "download" | "upload" => {
                    let direction = if name == "download" { 1 } else { -1 };
                    let tip = 12 + 9 * direction;
                    let base = 12 + 2 * direction;
                    line(&[(12, 24 - tip), (12, tip)]);
                    line(&[(5, base), (12, tip), (19, base)]);
                }
                "battery" => {
                    border(p, 1, 7, 18, 10, 2);
                    line(&[(22, 11), (22, 13)]);
                }
                "temp" => {
                    arc(p, 10, 16, 5, -53, 233);
                    arc(p, 10, 5, 3, 180, 360);
                    for u in [7, 13] {
                        line(&[(u, 5), (u, 12)]);
                    }
                    for v in [5, 9] {
                        line(&[(17, v), (20, v)]);
                    }
                    line(&[(10, 9), (10, 16)]);
                    dot(p, 10, 16, 1.8);
                }
                "fan" => {
                    dot(p, 12, 12, 2.);
                    for (dx, dy) in [(1, 0), (0, 1), (-1, 0), (0, -1)] {
                        let blade = |u, v| at(12 + u * dx - v * dy, 12 + u * dy + v * dx);
                        path.move_to(blade(-1, -3))
                            .cubic_to(blade(-5, -12), blade(6, -12), blade(5, -7))
                            .line_to(blade(1, -3))
                            .close();
                    }
                }
                "warning" => {
                    line(&[(12, 3), (22, 21), (2, 21), (12, 3)]);
                    line(&[(12, 10), (12, 14)]);
                    dot(p, 12, 18, 1.1);
                }
                "search" => {
                    arc(p, 10, 10, 7, 0, 360);
                    line(&[(15, 15), (21, 21)]);
                }
                "close" => {
                    line(&[(5, 5), (19, 19)]);
                    line(&[(5, 19), (19, 5)]);
                }
                "right" => line(&[(9, 5), (16, 12), (9, 19)]),
                "left" => line(&[(15, 5), (8, 12), (15, 19)]),
                "up" => line(&[(5, 15), (12, 8), (19, 15)]),
                "down" => line(&[(5, 9), (12, 16), (19, 9)]),
                "more" => {
                    for u in [5, 12, 19] {
                        dot(p, u, 12, 1.8);
                    }
                }
                "pin" => {
                    line(&[(10, 3), (21, 14)]);
                    line(&[(12, 5), (5, 12), (3, 12), (12, 21), (12, 19), (19, 12)]);
                    line(&[(7, 17), (2, 22)]);
                }
                "window" => {
                    border(p, 2, 4, 20, 16, 2);
                    for u in [6, 9, 12] {
                        dot(p, u, 8, 0.9);
                    }
                }
                "plus" => {
                    line(&[(12, 4), (12, 20)]);
                    line(&[(4, 12), (20, 12)]);
                }
                "check" => line(&[(3, 12), (9, 18), (21, 6)]),
                "grip" => {
                    for u in [9, 15] {
                        for v in [6, 12, 18] {
                            dot(p, u, v, 1.55);
                        }
                    }
                }
                "clock" => {
                    arc(p, 12, 12, 10, 0, 360);
                    line(&[(12, 5), (12, 12), (7, 12)]);
                }
                "refresh" => {
                    arc(p, 12, 12, 9, 29, 346);
                    line(&[(21, 4), (21, 10), (15, 10)]);
                }
                "trash" => {
                    line(&[(3, 6), (21, 6)]);
                    line(&[(9, 6), (9, 3), (15, 3), (15, 6)]);
                    line(&[(5, 6), (6, 21), (18, 21), (19, 6)]);
                    for u in [10, 14] {
                        line(&[(u, 10), (u, 17)]);
                    }
                }
                _ => return,
            }
            if !path.commands().is_empty() {
                stroke(p, &path);
            }
        });
        self.path = path;
    }
}
