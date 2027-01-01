use crate::{
    scene::{Action, Desktop, Page, Quick, Scene},
    storage::{Measurements, Store, directory},
};
use peakmon_theme::Pack;
use std::{
    io::Read,
    path::Path,
    time::{SystemTime, UNIX_EPOCH},
};
pub fn now_ms() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_millis() as u64
}

#[derive(Default, Clone, Copy)]
pub struct Sensors {
    pub battery: Option<f64>,
    pub gpu: Option<f64>,
    pub watts: Option<f64>,
    pub temperature: Option<f64>,
    pub fan: Option<f64>,
}
#[derive(Default)]
pub struct Observation {
    pub start: Option<u64>,
    pub samples: Vec<(u64, f64)>,
    previous: Option<(u64, u64)>,
    pub unavailable: bool,
}
impl Observation {
    fn toggle(&mut self, now: u64) {
        if self.start.is_some() {
            self.start = None
        } else {
            self.samples.clear();
            self.start = Some(now);
            self.previous = None;
            self.unavailable = false;
        }
    }
    pub fn update(&mut self, now: u64, displayed: Option<u64>) {
        let Some(start) = self.start else { return };
        if let Some(frames) = displayed {
            if let Some((t, count)) = self.previous.replace((now, frames)) {
                let dt = now.saturating_sub(t);
                if let Some(delta) = frames
                    .checked_sub(count)
                    .filter(|_| (1..=3000).contains(&dt))
                {
                    self.samples.push((now, delta as f64 * 1000. / dt as f64));
                }
            }
        }
        let last = self.samples.last().map_or(start, |s| s.0);
        if now < start || now.saturating_sub(last) > 5000 {
            self.unavailable = true;
            self.start = None;
        } else if now - start >= 60000 {
            self.start = None;
        }
    }
}
#[derive(Clone, Copy)]
pub struct Incident {
    pub start: u64,
    pub end: u64,
    pub peak: f64,
}

impl Desktop {
    pub fn initialize(&mut self) -> Result<bool, String> {
        let path = directory().ok_or("Cannot determine profile folder")?;
        let Some(mut store) = Store::open(&path).map_err(|e| e.to_string())? else {
            return Ok(false);
        };
        store.load(self, now_ms()).map_err(|e| e.to_string())?;
        self.store = Some(store);
        Ok(true)
    }
    pub fn discontinuity(&mut self) {
        for line in &mut self.series {
            line.discontinuity()
        }
        self.high = None;
    }
    pub fn record(&mut self, ms: u64, values: Measurements) {
        for (line, &value) in self.series[..4].iter_mut().zip(&values[..4]) {
            line.push(ms, value);
        }
        // Sensor polls are sparse, so a missing reading between polls is not a gap.
        for (line, &value) in self.series[4..].iter_mut().zip(&values[4..]) {
            if value.is_some() {
                line.push_with_gap(ms, value, 12000);
            }
        }
        if self
            .incidents
            .first()
            .is_some_and(|e| ms.saturating_sub(e.end) > 86_400_000)
        {
            self.incidents
                .retain(|e| ms.saturating_sub(e.end) <= 86_400_000);
        }
        let Some(cpu) = values[0].filter(|p| *p >= 80.) else {
            self.high = None;
            return;
        };
        let Some(high) = self
            .high
            .as_mut()
            .filter(|e| ms.checked_sub(e.end).is_some_and(|dt| dt <= 3000))
        else {
            self.high = Some(Incident {
                start: ms,
                end: ms,
                peak: cpu,
            });
            return;
        };
        high.end = ms;
        high.peak = high.peak.max(cpu);
        if high.end - high.start < 10000 {
            return;
        }
        match self.incidents.last_mut() {
            Some(event) if event.start == high.start => *event = *high,
            _ => self.incidents.push(*high),
        }
    }
    pub fn tick(&mut self) {
        self.update.poll();
        if let Some(store) = &mut self.store {
            if self.staged {
                if store.confirm().is_err() {
                    self.problem = true;
                }
                self.staged = false;
            }
            if store.wake_requested() {
                self.page = Page::Overview;
                self.reactivate = true
            }
        }
    }
    pub fn active(&self) -> Option<&Pack> {
        self.packs
            .iter()
            .find(|p| Some(&p.id) == self.selected.as_ref())
    }
    pub fn load_preview(&mut self, path: &Path) {
        let invalid =
            self.language
                .text("Invalid theme", "主题无效", "無効なテーマ", "잘못된 테마");
        let load = || -> Result<Pack, String> {
            if !path
                .file_name()
                .and_then(|s| s.to_str())
                .is_some_and(|s| s.ends_with(".peaktheme.json"))
                || !path.is_file()
            {
                return Err(format!("{invalid} · *.peaktheme.json"));
            }
            let mut bytes = Vec::new();
            std::fs::File::open(path)
                .and_then(|f| {
                    f.take(peakmon_theme::LIMIT as u64 + 1)
                        .read_to_end(&mut bytes)
                })
                .map_err(|e| e.to_string())?;
            peakmon_theme::parse(&bytes).map_err(|e| format!("{invalid} · {e:?}"))
        };
        self.preview = None;
        self.message = None;
        match load() {
            Ok(p) => self.preview = Some(p),
            Err(e) => self.message = Some(e),
        }
        self.page = Page::Settings;
    }
    fn save(&mut self, apply: Option<&Pack>, remove: Option<&str>) -> bool {
        if let Some(store) = &mut self.store {
            if self.staged && store.confirm().is_err() {
                self.problem = true;
                return false;
            }
            if let Err(err) = store.save(
                self.dark,
                self.language,
                &self.bar,
                self.selected.as_deref(),
                apply,
                remove,
            ) {
                self.message = Some(err.to_string());
                return false;
            }
            self.staged = apply.is_some();
        }
        true
    }
    pub fn toggle_quick(&self) -> Action {
        Action::Open(if self.page == Page::Quick {
            self.return_to.unwrap_or(Page::Hidden)
        } else {
            Page::Quick
        })
    }
    pub fn back(&self) -> Action {
        if self.page == Page::Settings && self.preview.is_some() {
            return Action::Cancel;
        }
        if self.page == Page::Quick && self.quick != Quick::Standard {
            return Action::Expand(Quick::Standard);
        }
        Action::Open(match self.page {
            Page::Quick => self.return_to.unwrap_or(Page::Hidden),
            Page::Narrow => Page::Bar,
            Page::Fps => Page::History,
            Page::Bar => Page::Overview,
            _ => Page::Hidden,
        })
    }
    pub fn dispatch(&mut self, a: Action) {
        use Action::*;
        match a {
            Open(page) => {
                if page == Page::Quick && self.page != page {
                    self.return_to =
                        matches!(self.page, Page::Bar | Page::Narrow).then_some(self.page);
                }
                self.page = page;
                self.quick = Quick::Standard;
            }
            Expand(quick) => self.quick = quick,
            Compare(metric) => {
                if metric < self.series.len() {
                    self.metric = metric;
                    self.page = Page::History;
                }
            }
            HistoryRange(t) => self.range_s = t,
            Dark => {
                self.dark = !self.dark;
                self.save(None, None);
            }
            SetLanguage(language) => {
                if self.language != language {
                    self.language = language;
                    self.message = None;
                    self.save(None, None);
                }
            }
            BarToggle(_) | BarMove(_, _) | BarReset => {
                if self.bar.edit(a) {
                    self.save(None, None);
                }
            }
            Select(index) => {
                self.preview = self.packs.get(index).cloned();
                self.message = None;
            }
            Apply => {
                if let Some(pack) = self.preview.clone() {
                    if !self.save(Some(&pack), None) {
                        return;
                    }
                    self.selected = Some(pack.id.clone());
                    self.packs.retain(|p| p.id != pack.id);
                    self.packs.push(pack);
                    self.preview = None;
                    self.message = None;
                }
            }
            Reset | Remove => {
                let id = if a == Remove {
                    self.preview
                        .as_ref()
                        .map(|p| p.id.clone())
                        .or(self.selected.clone())
                } else {
                    None
                };
                let saved = self.selected.clone();
                if a == Reset || id == self.selected {
                    self.selected = None;
                }
                if self.save(None, id.as_deref()) {
                    self.packs.retain(|p| Some(&p.id) != id.as_ref());
                    self.preview = None;
                    self.message = None;
                } else {
                    self.selected = saved
                }
            }
            Cancel => {
                self.preview = None;
                self.message = None;
            }
            Observe => self.observation.toggle(self.now),
            CheckUpdate => self.update.check(),
            OpenUpdate => self.update.open(),
            Import | Quit => {}
        }
    }
}
/// Run through real host paints, reusing the regular command and collection paths.
#[derive(Default)]
pub struct Smoke {
    step: usize,
    last_paint: u64,
    process_seen: bool,
}
impl Smoke {
    pub fn advance(
        &mut self,
        app: &Desktop,
        scene: &mut Scene,
        paints: u64,
        size: (i32, i32),
    ) -> Result<Action, String> {
        use Page::*;
        let p = app.page;
        let expected = [
            Quick, Overview, Overview, Overview, History, Fps, Settings, Bar, Narrow, Quick,
            Overview,
        ];
        if expected.get(self.step) != Some(&p)
            || paints <= self.last_paint
            || size != app.size()
            || app.problem
        {
            return Err(format!(
                "native step {}: {p:?} {size:?} paints {paints}, storage error {}",
                self.step, app.problem
            ));
        }
        self.last_paint = paints;
        self.process_seen |= !app.rows.is_empty();
        self.step += 1;
        match self.step {
            // Keep three consecutive dashboard polls so process counters have
            // a baseline and a second sample before switching to history.
            2..=4 if app.activity_seconds() != 300 => Err("5-minute dashboard missing".into()),
            1..=3 | 10 => scene
                .click_action(app, Action::Open(Overview))
                .ok_or("dashboard action missing".into()),
            4 => scene
                .click_action(app, Action::Open(History))
                .ok_or("history action missing".into()),
            5 => scene
                .click_action(app, Action::Open(Fps))
                .ok_or("FPS history action missing".into()),
            11 if !self.process_seen
                || app.activity_seconds() != 300
                || app.series[0].window(app.now, 60).len() < 3 =>
            {
                Err("missing process data, fixed 5-minute range or live samples".into())
            }
            11 => Ok(Action::Quit),
            n => Ok(Action::Open(expected[n])),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn keyboard_return_and_theme_cancel() {
        use Action::*;
        let mut app = Desktop {
            page: Page::Narrow,
            ..Default::default()
        };
        let mut scene = Scene::default();
        scene.update(&app);
        let (w, h) = app.size();
        assert!(scene.write(w, h, 1, &mut vec![0; (w * h * 4) as usize]));
        let action = scene.event(&app, "key", 0, 0, "Enter").unwrap();
        app.dispatch(action);
        assert_eq!(app.page, Page::Quick);
        app.dispatch(app.back());
        assert_eq!(app.page, Page::Narrow);
        app.dispatch(Open(Page::Settings));
        let theme =
            Path::new(env!("CARGO_MANIFEST_DIR")).join("../../tests/contract/paper.peaktheme.json");
        app.load_preview(&theme);
        assert!(app.preview.is_some());
        app.dispatch(app.back());
        assert!(app.active().is_none() && app.packs.is_empty());
        app.load_preview(&theme);
        app.dispatch(Apply);
        assert_eq!(app.active().unwrap().id, "org.example.paper");
        app.dispatch(Reset);
        assert!(app.active().is_none() && app.packs.len() == 1);
    }
    #[test]
    fn telemetry_gaps_and_fps_scope() {
        let mut app = Desktop::default();
        for i in 0..14 {
            let mut v = [None; 7];
            v[0] = Some(89.);
            app.record(i * 1000, v)
        }
        assert_eq!(app.incidents.len(), 1);
        let mut fps = Observation::default();
        fps.toggle(1);
        fps.update(1, Some(220));
        fps.update(1001, Some(280));
        assert_eq!(fps.samples[0].1, 60.);
        fps.update(7500, None);
        assert!(fps.unavailable && fps.start.is_none());
    }
}
