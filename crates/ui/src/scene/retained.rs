//! During live updates retain the shell (and the quick-view footer) in place.
//! Events, animation, overlays and geometry/style changes force a full frame.
use super::*;
use std::ops::Range;

// A different power label can change the quick panel's readout count.
const FIELDS: [&str; 12] = [
    "page",
    "dark",
    "palette",
    "native",
    "opaque",
    "solid",
    "device",
    "details",
    "decoration",
    "model",
    "reduceMotion",
    "powerLabel",
];

struct Key {
    size: [i32; 3],
    language: Language,
    fields: [Value; FIELDS.len()],
}

#[derive(Default)]
pub(super) struct Retained {
    key: Option<Key>,
    pub(super) prefix: [usize; 2],
    generation: u64,
    rows: Range<i32>,
}

impl Retained {
    pub(super) fn invalidate(&mut self) {
        self.key = None;
    }
}

impl Ui {
    /// Below the navigation cutout the overview is composited on opaque paper.
    /// Other surfaces can contain translucent pixels anywhere.
    pub fn opaque_from(&self) -> i32 {
        if self.state.page == "overview" {
            108
        } else {
            i32::MAX
        }
    }

    /// The unchanged rows are valid for any target that has already presented
    /// this generation, even if it skipped one or more intermediate updates.
    pub fn presentation_rows(&self) -> (u64, Range<i32>) {
        (self.retained.generation, self.retained.rows.clone())
    }

    pub(super) fn begin_frame(
        &mut self,
        v: &Value,
        size: [i32; 3],
        paper: u32,
        panel: bool,
        language: Language,
    ) -> Option<bool> {
        let [w, h, scale] = size;
        let cache = &mut self.retained;
        let rows = match string(&v["page"]) {
            "overview" if w >= 790 && h >= 558 && list(&v["resources"]).len() <= 5 => 108..h,
            "quick" if v["quick"] == "standard" && w >= 300 && h >= 360 => 49..206,
            _ => 0..0,
        };
        let retain =
            !rows.is_empty() && self.state.overlay.is_empty() && self.state.focus.is_none();
        // Compare borrowed values. Copy the shell fields only on a full repaint.
        if retain
            && cache.key.as_ref().is_some_and(|key| {
                key.size == size
                    && key.language == language
                    && key.fields.iter().eq(FIELDS.iter().map(|&k| &v[k]))
            })
        {
            cache.rows = rows;
            let alpha = if panel {
                panels::background_alpha(v)
            } else {
                255
            };
            self.s.reset_rows(cache.rows.clone(), paper, alpha);
            return Some(true);
        }
        if !self.s.begin(w, h, scale, (!panel).then_some(paper)) {
            cache.invalidate();
            return None;
        }
        // Failed resizes leave both the last pixels and their damage valid.
        cache.generation = cache.generation.wrapping_add(1).max(1);
        cache.rows = 0..h;
        cache.key = retain.then(|| Key {
            size,
            language,
            fields: FIELDS.map(|k| v[k].clone()),
        });
        cache.prefix = [0; 2];
        self.material = None;
        Some(false)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn language_change_repaints_the_retained_header_and_footer_once() {
        for (page, w, h, band) in [
            ("overview", 790, 558, 108..558),
            ("quick", 336, 360, 49..206),
        ] {
            let mut ui = Ui::default();
            let mut v = json!({"page":page, "quick":"standard", "zh":true});
            for (code, tab, link) in [
                (None, "仪表盘", "打开仪表盘"),
                (Some("ja"), "ダッシュボード", "ダッシュボードを開く"),
                (Some("ko"), "대시보드", "대시보드 열기"),
                (Some("unknown"), "Dashboard", "Open dashboard"),
                (Some("zh"), "仪表盘", "打开仪表盘"),
                (Some("en"), "Dashboard", "Open dashboard"),
            ] {
                if let Some(code) = code {
                    v["language"] = code.into();
                }
                assert!(ui.render(&v, w, h, 1, 0));
                let (generation, rows) = ui.presentation_rows();
                assert_eq!(rows, 0..h);
                assert!(!ui.animating(0));
                let dashboard = ui
                    .hits()
                    .iter()
                    .find(|a| a.action == "page:overview")
                    .unwrap();
                assert_eq!(dashboard.label, if page == "quick" { link } else { tab });
                let mut fresh = Ui::default();
                assert!(fresh.render(&v, w, h, 1, 0));
                assert!(ui.pixels() == fresh.pixels());
                assert!(ui.render(&v, w, h, 1, 1));
                assert_eq!(ui.presentation_rows(), (generation, band.clone()));
                assert_eq!(ui.hits(), fresh.hits());
                assert_eq!(ui.readouts(), fresh.readouts());
            }
        }
    }
}
