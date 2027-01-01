//! Retained per-window presentation state. Hosts supply facts and perform side effects.
//! A frame emits pixels, accessibility targets and input regions from the same geometry.
mod dashboard;
mod history;
mod panels;
mod retained;
mod settings;
mod shell;
#[cfg(test)]
mod tests;
use crate::{
    Language,
    cpu_trend::{CpuTrend, TrendPoint},
    layout::Layout,
    surface::{Rect, Surface},
};
use serde_json::Value;
use std::fmt::Write;

/// Shared by the activity plots, hover lookup and host history queries.
pub const DASHBOARD_SECONDS: u64 = 5 * 60;

#[derive(Debug, Clone, PartialEq)]
pub struct Hit {
    pub rect: Rect,
    pub action: String,
    pub label: String,
}

// Reuse the previous frame's accessibility strings in display order. Only
// new or longer labels need storage after the first frame.
fn record(items: &mut Vec<Hit>, len: &mut usize, rect: Rect, action: &str, label: &str) {
    if let Some(item) = items.get_mut(*len) {
        item.rect = rect;
        action.clone_into(&mut item.action);
        label.clone_into(&mut item.label);
    } else {
        items.push(Hit {
            rect,
            action: action.into(),
            label: label.into(),
        });
    }
    *len += 1;
}

#[derive(Default)]
struct State {
    page: String,
    mouse: Option<(i32, i32)>,
    focus: Option<usize>,
    // Editing the floating bar can reorder or disable keyboard targets.
    bar_focus: Option<String>,
    search: bool,
    query: String,
    marked: String,
    select_all: bool,
    // Always a UTF-8 character boundary. IME composition is not part of the filter.
    caret: usize,
    sort: String,
    ascending: bool,
    offset: usize,
    limit: usize,
    overlay: String,
    event: String,
    current_only: bool,
    full_range: bool,
    tab: Rect,
    origin: Rect,
    start: Option<u64>,
}

#[derive(Default)]
struct Scratch {
    pixels: Vec<u8>,
    points: Vec<TrendPoint>,
    ranges: Vec<(f64, f64)>,
    rows: Vec<usize>,
    text: String,
}

#[derive(Default)]
pub struct Ui {
    s: Surface,
    retained: retained::Retained,
    state: State,
    hits: Vec<Hit>,
    readouts: Vec<Hit>,
    scratch: Scratch,
    pub status_width: i32,
    pub material: Option<Rect>,
}

fn contains([x, y, w, h]: Rect, px: i32, py: i32) -> bool {
    px >= x && py >= y && px < x + w && py < y + h
}
fn string(v: &Value) -> &str {
    v.as_str().unwrap_or_default()
}
fn list(v: &Value) -> &[Value] {
    v.as_array().map_or(&[], Vec::as_slice)
}
fn color(v: &Value, fallback: u32) -> u32 {
    u32::from_str_radix(string(v).trim_start_matches('#'), 16).unwrap_or(fallback)
}

impl Ui {
    pub fn pixels(&self) -> &[u8] {
        self.s.pixels()
    }
    pub fn hits(&self) -> &[Hit] {
        &self.hits
    }
    /// Text for assistive technologies, separate from keyboard and pointer targets.
    pub fn readouts(&self) -> &[Hit] {
        &self.readouts
    }
    pub fn hit(&self, x: i32, y: i32) -> Option<&Hit> {
        self.hits.iter().rev().find(|hit| contains(hit.rect, x, y))
    }
    pub fn searching(&self) -> bool {
        self.state.search
    }
    pub fn query(&self) -> &str {
        &self.state.query
    }
    pub fn selection(&self) -> (usize, usize) {
        let st = &self.state;
        if st.select_all {
            (0, st.query.encode_utf16().count())
        } else {
            (st.query[..st.caret].encode_utf16().count(), 0)
        }
    }
    pub fn animating(&self, now_ms: u64) -> bool {
        self.state
            .start
            .is_some_and(|t| now_ms.saturating_sub(t) < 260)
    }
    pub fn render(
        &mut self,
        input: &Value,
        width: i32,
        height: i32,
        scale: i32,
        now_ms: u64,
    ) -> bool {
        let page = string(&input["page"]);
        let dark = input["dark"] == true;
        let language = match input["language"].as_str() {
            Some(code) => Language::from_code(code),
            None if input["zh"] == true => Language::Chinese,
            None => Language::English,
        };
        let palette = &input["palette"];
        let paper = color(&palette["canvas"], if dark { 0x1c1d1c } else { 0xfaf9f5 });
        let ink = color(&palette["ink"], if dark { 0xf7f6f2 } else { 0x141413 });
        let panel = matches!(page, "quick" | "bar" | "narrow" | "status");
        let Some(partial) = self.begin_frame(input, [width, height, scale], paper, panel, language)
        else {
            return false;
        };
        self.s.language = language;
        let st = &mut self.state;
        if st.page != page {
            st.page = page.to_owned();
            st.offset = 0;
            st.focus = None;
            st.bar_focus = None;
            st.search = false;
            st.select_all = false;
            st.marked.clear();
            st.overlay.clear();
            if page != "history" {
                st.event.clear()
            }
        }
        st.limit = 0;
        let chart_color = |rgb| {
            if palette.is_object() && peakmon_theme::contrast(rgb, paper) < 3.0 {
                ink
            } else {
                rgb
            }
        };
        let [nhits, ntexts] = self.retained.prefix;
        let mut frame = Frame {
            nhits,
            ntexts,
            s: &mut self.s,
            st,
            hits: &mut self.hits,
            readouts: &mut self.readouts,
            scratch: &mut self.scratch,
            w: width,
            h: height,
            scale,
            language,
            dark,
            paper,
            ink,
            muted: color(
                &palette["secondary"],
                if dark { 0xbdbdb7 } else { 0x5e5d59 },
            ),
            line: color(&palette["divider"], if dark { 0x41423e } else { 0xdfddd4 }),
            track: if palette.is_object() {
                mix(paper, ink, 8)
            } else if dark {
                0x343632
            } else {
                0xecebe4
            },
            accent: color(&palette["accent"], if dark { 0x86cebb } else { 0x2c695f }),
            blue: chart_color(if dark { 0x94b8eb } else { 0x496c9b }),
            amber: chart_color(if dark { 0xe3b573 } else { 0x93662a }),
            status_width: 0,
            material: self.material,
        };
        if panel {
            // Keep fine labels on glass legible on both full and retained frames.
            if page == "quick" && panels::background_alpha(input) < 255 {
                frame.muted = mix(frame.muted, frame.ink, 38);
            }
            if partial {
                panels::activity(&mut frame, input);
            } else {
                panels::draw(&mut frame, input, page, &mut self.retained);
            }
        } else {
            let l = Layout::for_language(width, height, true, language);
            if !partial {
                shell::draw(&mut frame, input, &l, now_ms);
                self.retained.prefix = [frame.nhits, frame.ntexts];
            }
            match page {
                "history" | "fps" => history::draw(&mut frame, input, &l),
                "settings" => settings::draw(&mut frame, input, &l),
                _ => dashboard::draw(&mut frame, input, &l),
            }
        }
        // A standard quick panel updates exactly three activity rows in
        // place. Its footer keeps both its pixels and accessibility entries.
        if !partial || !panel {
            frame.hits.truncate(frame.nhits);
            frame.readouts.truncate(frame.ntexts);
        }
        if let Some(hit) = frame.st.focus.and_then(|i| frame.hits.get(i)) {
            let [x, y, w, h] = hit.rect;
            frame
                .s
                .fill([x + 4, y + h - 2, w - 8, 2], 1, frame.accent, 255);
        }
        self.status_width = frame.status_width;
        self.material = frame.material;
        if self.animating(now_ms) {
            self.retained.invalidate();
        }
        true
    }

    /// Returns a host command only for an external effect (window, preference,
    /// sampling demand, file picker). Pure presentation changes remain local.
    pub fn event(&mut self, kind: &str, x: i32, y: i32, text: &str, _now_ms: u64) -> String {
        self.retained.invalidate();
        let st = &mut self.state;
        let action = match kind {
            "hover" => {
                st.mouse = Some((x, y));
                return String::new();
            }
            "leave" => {
                st.mouse = None;
                return String::new();
            }
            "scroll" => {
                if y > 0 {
                    st.offset = st.offset.saturating_add(y as usize).min(st.limit)
                } else {
                    st.offset = st.offset.saturating_sub(y.unsigned_abs() as usize)
                }
                return String::new();
            }
            "query" => {
                st.query = text.chars().take(128).collect();
                st.caret = st.query.len();
                st.select_all = false;
                st.offset = 0;
                return String::new();
            }
            "menu" => {
                st.overlay = "menu".into();
                return String::new();
            }
            "input" | "marked" if st.search => {
                if kind == "marked" {
                    st.marked = text.chars().take(128).collect();
                    return String::new();
                }
                st.marked.clear();
                if st.select_all {
                    st.query.clear();
                    st.caret = 0;
                    st.select_all = false
                }
                let insert: String = text
                    .chars()
                    .filter(|c| !c.is_control())
                    .take(128usize.saturating_sub(st.query.chars().count()))
                    .collect();
                st.query.insert_str(st.caret, &insert);
                st.caret += insert.len();
                st.offset = 0;
                return String::new();
            }
            "key" if text == "Escape" => {
                if st.page == "quick" {
                    st.focus = None;
                    return "back".into();
                }
                if !st.overlay.is_empty() {
                    st.overlay.clear();
                    st.offset = 0;
                    st.focus = None
                } else if st.search {
                    st.search = !st.query.is_empty();
                    st.query.clear();
                    st.caret = 0;
                    st.marked.clear();
                    st.select_all = false;
                    st.offset = 0
                } else if st.focus.take().is_none() {
                    return "back".into();
                }
                return String::new();
            }
            "key"
                if st.search
                    && matches!(
                        text,
                        "Backspace" | "Delete" | "ArrowLeft" | "ArrowRight" | "Home" | "End"
                    ) =>
            {
                let previous = st.query[..st.caret]
                    .char_indices()
                    .next_back()
                    .map_or(0, |p| p.0);
                let next = st.caret
                    + st.query[st.caret..]
                        .chars()
                        .next()
                        .map_or(0, char::len_utf8);
                match text {
                    "Home" => st.caret = 0,
                    "End" => st.caret = st.query.len(),
                    "ArrowLeft" => st.caret = if st.select_all { 0 } else { previous },
                    "ArrowRight" => st.caret = if st.select_all { st.query.len() } else { next },
                    _ if st.select_all => {
                        st.query.clear();
                        st.caret = 0
                    }
                    "Backspace" => {
                        st.query.replace_range(previous..st.caret, "");
                        st.caret = previous
                    }
                    _ => st.query.replace_range(st.caret..next, ""),
                }
                st.select_all = false;
                st.offset = 0;
                return String::new();
            }
            "key" if text == "SelectAll" && st.search => {
                st.select_all = true;
                return String::new();
            }
            "key"
                if matches!(
                    text,
                    "Tab" | "ShiftTab" | "ArrowUp" | "ArrowDown" | "ArrowLeft" | "ArrowRight"
                ) =>
            {
                let n = self.hits.len();
                st.search = false;
                st.select_all = false;
                if n != 0 {
                    let prev = matches!(text, "ShiftTab" | "ArrowUp" | "ArrowLeft");
                    st.focus = Some(match st.focus {
                        Some(i) if prev => (i + n - 1) % n,
                        Some(i) => (i + 1) % n,
                        None if prev => n - 1,
                        None => 0,
                    });
                }
                return String::new();
            }
            "key" if text == "Enter" => st
                .focus
                .and_then(|i| self.hits.get(i))
                .map(|h| h.action.clone())
                .unwrap_or_else(|| match st.page.as_str() {
                    "settings" if st.overlay == "bar" => "dismiss".into(),
                    "quick" => "page:overview".into(),
                    "bar" | "narrow" => "page:quick".into(),
                    _ => String::new(),
                }),
            "click" | "focus" => {
                let index = self.hits.iter().rposition(|h| contains(h.rect, x, y));
                if kind == "focus" {
                    st.focus = index;
                    return String::new();
                }
                st.focus = None;
                index
                    .map(|i| self.hits[i].action.clone())
                    .unwrap_or_default()
            }
            _ => return String::new(),
        };
        st.search = matches!(action.as_str(), "search" | "clear");
        st.select_all = false;
        st.marked.clear();
        match action.as_str() {
            "search" => {
                st.caret = st.query.len();
                if kind == "click" && !st.query.is_empty() {
                    if let Some(field) = self.hits.iter().find(|h| h.action == "search") {
                        let dx = x - field.rect[0] - 32;
                        let mut left = 0;
                        for (byte, c) in st.query.char_indices() {
                            let w = self.s.measure(c.encode_utf8(&mut [0; 4]), 12, "");
                            if dx < left + w / 2 {
                                st.caret = byte;
                                break;
                            }
                            left += w;
                        }
                    }
                }
            }
            "clear" => {
                st.query.clear();
                st.caret = 0;
                st.offset = 0
            }
            "dismiss" => {
                if st.overlay == "bar" {
                    st.focus = None;
                }
                st.overlay.clear();
                st.offset = 0
            }
            "fit" => st.full_range = !st.full_range,
            "filter" => {
                st.current_only = !st.current_only;
                st.offset = 0;
                st.event.clear()
            }
            "scroll:down" => st.offset = (st.offset + 1).min(st.limit),
            "scroll:up" => st.offset = st.offset.saturating_sub(1),
            _ if action.starts_with("overlay:") => {
                st.overlay = action[8..].to_string();
                st.offset = 0;
                st.focus = None;
                if st.overlay == "bar" {
                    // Select the mode even when the user accepts the saved order unchanged.
                    return "readings:custom".into();
                }
            }
            _ if action.starts_with("sort:") => {
                let field = &action[5..];
                st.ascending = if st.sort == field {
                    !st.ascending
                } else {
                    field == "name"
                };
                st.sort = field.into();
                st.offset = 0
            }
            _ if action.starts_with("event:") => {
                st.offset = 0;
                let mut parts = action.splitn(3, ':').skip(1);
                let metric = parts.next().unwrap_or("");
                let id = parts.next().unwrap_or("");
                if st.event == id {
                    st.event.clear()
                } else {
                    st.event = id.into();
                    return format!("metric:{metric}");
                }
            }
            _ => {
                if kind == "key" && st.overlay == "bar" {
                    st.bar_focus = Some(action.clone());
                }
                if let Some(pid) = action.strip_prefix("process:") {
                    st.query = pid.into();
                    st.caret = st.query.len();
                    st.offset = 0
                }
                if action.starts_with("table:") {
                    st.sort.clear();
                    st.offset = 0
                }
                if action.starts_with("metric:") || action.starts_with("hours:") {
                    st.event.clear();
                    st.offset = 0
                }
                if action.starts_with("theme:") || action == "reset" || action == "import" {
                    st.overlay.clear()
                }
                return action;
            }
        }
        String::new()
    }
}

fn mix(a: u32, b: u32, percent: u32) -> u32 {
    [0, 8, 16].iter().fold(0, |rgb, &shift| {
        rgb | (((((a >> shift) & 255) * (100 - percent) + ((b >> shift) & 255) * percent) / 100)
            << shift)
    })
}

// Plots and capacity bars overwrite their entire target. Keep the high-water
// length so a small bar doesn't force the next chart to zero its buffer again.
fn scratch_pixels(scratch: &mut Vec<u8>, len: usize) -> &mut [u8] {
    if scratch.len() < len {
        scratch.resize(len, 0);
    }
    &mut scratch[..len]
}

struct Frame<'a> {
    s: &'a mut Surface,
    st: &'a mut State,
    hits: &'a mut Vec<Hit>,
    readouts: &'a mut Vec<Hit>,
    nhits: usize,
    ntexts: usize,
    scratch: &'a mut Scratch,
    w: i32,
    h: i32,
    scale: i32,
    language: Language,
    dark: bool,
    paper: u32,
    ink: u32,
    muted: u32,
    line: u32,
    track: u32,
    accent: u32,
    blue: u32,
    amber: u32,
    status_width: i32,
    material: Option<Rect>,
}

impl Frame<'_> {
    fn lang(
        &self,
        en: &'static str,
        zh: &'static str,
        ja: &'static str,
        ko: &'static str,
    ) -> &'static str {
        self.language.text(en, zh, ja, ko)
    }
    fn text(&mut self, r: Rect, label: &str, size: i32, rgb: u32, style: &str) {
        if r[2] > 0 && r[3] > 0 {
            self.s.text(r, label, size, rgb, style);
            self.readout(r, label);
        }
    }
    // Keep the total on the same baseline as the used amount. VoiceOver
    // receives the original, complete capacity as one reading.
    fn capacity_text(&mut self, rect: Rect, value: &str, size: i32) {
        let [x, y, w, h] = rect;
        if let Some(slash) = value.find('/') {
            let (used, total) = value.split_at(slash);
            let total_width = self.s.measure(total, size, "") + 1;
            let used_width = w - total_width - 5;
            let used = used.trim_end();
            if used_width >= self.s.measure(used, size, "bold") {
                self.s
                    .text([x, y, used_width, h], used, size, self.ink, "bold right");
                self.s.text(
                    [x + w - total_width, y, total_width, h],
                    total,
                    size,
                    self.muted,
                    "right",
                );
                self.readout(rect, value);
                return;
            }
        }
        self.text(rect, value, size, self.ink, "bold right");
    }
    fn readout(&mut self, rect: Rect, label: &str) {
        if !label.is_empty() {
            record(self.readouts, &mut self.ntexts, rect, "", label);
        }
    }
    fn hit(&mut self, rect: Rect, action: &str, label: &str) {
        record(self.hits, &mut self.nhits, rect, action, label);
    }
    fn hover(&self, r: Rect) -> bool {
        self.st.mouse.is_some_and(|(x, y)| contains(r, x, y))
    }
    fn selected(&self) -> u32 {
        if self.dark {
            mix(self.paper, self.ink, 18)
        } else {
            mix(self.paper, 0xffffff, 92)
        }
    }
    fn button(&mut self, r: Rect, label: &str, action: &str, primary: bool) {
        let c = if primary { self.accent } else { self.track };
        self.s.fill(
            r,
            8,
            if self.hover(r) {
                mix(c, self.ink, 7)
            } else {
                c
            },
            255,
        );
        self.text(
            r,
            label,
            13,
            if primary { self.paper } else { self.ink },
            "center bold",
        );
        self.hit(r, action, label)
    }
    fn segments(&mut self, r: Rect, items: &[(&str, &str)], active: &str) {
        self.s.fill(r, 9, self.track, 255);
        let [x, y, w, h] = r;
        let n = items.len() as i32;
        for (i, &(label, action)) in items.iter().enumerate() {
            let i = i as i32;
            let left = x + 2 + i * (w - 4) / n;
            let cell = [left, y + 3, x + 2 + (i + 1) * (w - 4) / n - left, h - 6];
            let on = active == action;
            if on {
                self.s.fill([left, y + 4, cell[2], h - 6], 7, self.ink, 16);
                self.s.fill(cell, 7, self.selected(), 255);
            } else if self.hover(cell) {
                self.s.fill(cell, 7, self.ink, 12)
            }
            self.text(
                cell,
                label,
                12,
                if on { self.ink } else { self.muted },
                if on { "bold center" } else { "center" },
            );
            self.hit(cell, action, label);
        }
    }
    fn plot(
        &mut self,
        rect: Rect,
        data: &[Value],
        (seconds, offset): (f64, f64),
        maximum: f64,
        tint: u32,
        stepped: bool,
    ) {
        let [_, _, w, h] = rect;
        if !(16..=4096).contains(&w) || !(16..=2048).contains(&h) || seconds <= 0. || maximum <= 0.
        {
            return;
        }
        let window_ms = (seconds * 1000.).round() as u64;
        let norm = |v: f64| (v / maximum * 100.).clamp(0., 100.);
        let points = &mut self.scratch.points;
        let ranges = &mut self.scratch.ranges;
        points.clear();
        ranges.clear();
        points.reserve(data.len());
        ranges.reserve(data.len());
        let mut extrema = false;
        for row in data {
            let (Some(age), Some(v)) = (row[0].as_f64(), row[1].as_f64()) else {
                continue;
            };
            let age = age - offset;
            if !(0.0..=seconds).contains(&age) {
                continue;
            }
            let age_ms = (age * 1000.).round() as u64;
            let mut gap = row[2] == true;
            let percent = norm(v);
            let mut lo = row[3].as_f64().map_or(percent, norm);
            let mut hi = row[4].as_f64().map_or(percent, norm);
            if let Some(last) = points.last() {
                if last.age_ms < age_ms {
                    continue;
                }
                if last.age_ms == age_ms {
                    gap |= last.starts_segment;
                    points.pop();
                    if let Some((low, high)) = ranges.pop() {
                        lo = lo.min(low);
                        hi = hi.max(high)
                    }
                }
            }
            extrema |= lo < hi;
            ranges.push((lo, hi.max(lo)));
            points.push(TrendPoint {
                age_ms,
                percent,
                starts_segment: gap,
            });
        }
        if !extrema {
            ranges.clear()
        }
        let chart = CpuTrend {
            points,
            window_ms,
            maximum: 100,
            width: w as u32,
            height: h as u32,
            scale: self.scale as u32,
            dark: self.dark,
        };
        let pixels = scratch_pixels(
            &mut self.scratch.pixels,
            (w * h * self.scale * self.scale * 4) as usize,
        );
        let live = points.last().is_some_and(|p| p.age_ms <= 3000);
        if chart
            .draw_timeline(pixels, tint, live, stepped, ranges)
            .is_some()
        {
            if self.st.page == "overview" {
                self.s.blit_opaque(rect, pixels);
            } else {
                self.s.blit(rect, pixels);
            }
        }
    }
    fn axis(&mut self, r: Rect, end: i64, seconds: i64) {
        let [x, y, w, h] = r;
        let mut label = std::mem::take(&mut self.scratch.text);
        for i in 0..5 {
            let t = (end - seconds * (4 - i) / 4).rem_euclid(86400);
            label.clear();
            write!(label, "{:02}:{:02}:{:02}", t / 3600, t / 60 % 60, t % 60).unwrap();
            self.text(
                [x + (w - 68) * i as i32 / 4, y, 68, h],
                &label,
                11,
                self.muted,
                match i {
                    0 => "mono",
                    4 => "mono right",
                    _ => "mono center",
                },
            );
        }
        self.scratch.text = label;
    }
}
