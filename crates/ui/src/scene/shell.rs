use super::*;

pub(super) fn draw(f: &mut Frame<'_>, v: &Value, l: &Layout, now: u64) {
    let left = if v["native"] == true { 96 } else { l.content.x };
    let form = string(&v["decoration"]["form"]);
    brand(f, v, left, 31);
    let info = if v["page"] == "settings" {
        settings::column(l)
    } else {
        l.content
    };
    let name = string(&v["device"]);
    let device = if name.is_empty() { "Peakmon" } else { name };
    let size =
        f.s.measure(device, 23, "bold serif")
            .min(f.w / 2)
            .min(info.width - 21);
    f.text([info.x, 59, size + 4, 41], device, 23, f.ink, "bold serif");
    let x = info.x + size + 21;
    f.text(
        [x, 60, info.right() - x, 41],
        string(&v["details"]),
        13,
        f.muted,
        "",
    );

    let r = l.navigation.bounds();
    let radius = match form {
        "square" => 0,
        "pixel" => 2,
        "cut" => 8,
        _ => 22,
    };
    for i in (1..=5).rev() {
        f.s.fill(
            [r[0] - i, r[1] + 2 - i, r[2] + 2 * i, r[3] + 2 * i],
            radius + i,
            0x11110e,
            3,
        )
    }
    f.s.fill(r, radius, f.line, 255);
    let inner = [r[0] + 1, r[1] + 1, r[2] - 2, r[3] - 2];
    if v["native"] == true && v["opaque"] != true {
        f.s.clear(inner, radius);
        f.material = Some(r);
        f.s.fill(inner, radius, f.paper, 156);
    } else {
        f.s.fill(inner, radius, mix(f.paper, f.track, 46), 255)
    }
    let tab = match string(&v["page"]) {
        "history" | "fps" => 1,
        "settings" => 2,
        _ => 0,
    };
    let to = l.tabs[tab].bounds();
    let st = &mut f.st;
    if st.tab != to {
        // Only slide between tabs in the same layout. Resizing or switching
        // languages can change the whole navigation bar's position and width.
        if v["reduceMotion"] != true && l.tabs.iter().any(|a| a.bounds() == st.tab) {
            st.origin = position(st, now);
            st.start = Some(now);
        } else {
            st.start = None
        }
        st.tab = to;
    }
    let pos = position(st, now);
    f.s.fill(
        [pos[0] - 1, pos[1] + 1, pos[2] + 2, pos[3] + 1],
        radius.min(18),
        0x10100a,
        15,
    );
    f.s.fill(pos, radius.min(17), f.selected(), 255);
    let tabs = [
        (
            "dashboard",
            "page:overview",
            f.lang("Dashboard", "仪表盘", "ダッシュボード", "대시보드"),
        ),
        (
            "history",
            "page:history",
            f.lang("History", "历史", "履歴", "기록"),
        ),
        (
            "settings",
            "page:settings",
            f.lang("Settings", "设置", "設定", "설정"),
        ),
    ];
    for (i, (icon, cmd, label)) in tabs.iter().enumerate() {
        let a = l.tabs[i].bounds();
        let active = i == tab;
        let color = if active || f.hover(a) { f.ink } else { f.muted };
        let style = if active { "bold" } else { "" };
        let w = f.s.measure(label, 13, style);
        let x = a[0] + (a[2] - w - 22).max(0) / 2;
        f.s.icon([x, a[1] + 9, 16, 16], icon, color);
        f.text(
            [x + 22, a[1], a[0] + a[2] - x - 22, a[3]],
            label,
            13,
            color,
            style,
        );
        f.hit(a, cmd, label)
    }
}

// A short, interruptible critically damped transition. A second click starts
// from the interpolated rectangle, including the variable label width.
fn position(st: &State, now: u64) -> Rect {
    let Some(start) = st.start else { return st.tab };
    let t = now.saturating_sub(start) as f64 / 260.;
    if t >= 1. {
        return st.tab;
    }
    let weight = (1. + 8. * t) * (-8. * t).exp();
    std::array::from_fn(|i| st.tab[i] + ((st.origin[i] - st.tab[i]) as f64 * weight).round() as i32)
}

pub(super) fn brand(f: &mut Frame<'_>, v: &Value, left: i32, center_y: i32) -> Rect {
    let mark = list(&v["decoration"]["mark"]);
    for (y, row) in mark.iter().take(16).enumerate() {
        let row = row.as_u64().unwrap_or(0);
        for x in 0..16 {
            if row & (0x8000 >> x) != 0 {
                f.s.fill([left + x, center_y - 8 + y as i32, 1, 1], 0, f.accent, 255)
            }
        }
    }
    let x = left + if mark.is_empty() { 0 } else { 22 };
    let rect = f.s.wordmark(x, center_y, f.dark);
    f.readout(rect, "Peakmon");
    rect
}
