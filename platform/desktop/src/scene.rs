//! Desktop collectors are adapted to the same scene and interaction model as macOS.
//! The platform host receives only pixels and forwards input and OS commands.
use crate::{
    session::{Incident, Observation, Sensors},
    storage::{Measurements, Store},
};
use peakmon_engine::history::Series;
use peakmon_theme::Pack;
use peakmon_ui::{
    Language,
    scene::{DASHBOARD_SECONDS, Ui},
    surface::Surface,
};
use serde_json::{Value, json};
use std::{fmt::Write, time::Instant};

mod bar;
pub use bar::BarOrder;

pub(crate) type ProcessRow = (String, u32, f32, u64, Option<u32>);
#[derive(Clone, Copy, PartialEq, Debug, Default)]
pub enum Page {
    #[default]
    Hidden,
    Quick,
    Overview,
    History,
    Bar,
    Narrow,
    Settings,
    Fps,
}

impl Page {
    fn name(self) -> &'static str {
        match self {
            Self::Hidden => "hidden",
            Self::Quick => "quick",
            Self::Overview => "overview",
            Self::History => "history",
            Self::Bar => "bar",
            Self::Narrow => "narrow",
            Self::Settings => "settings",
            Self::Fps => "fps",
        }
    }
    pub fn overlay(self) -> bool {
        matches!(self, Self::Quick | Self::Bar | Self::Narrow)
    }
}
#[derive(Clone, Copy, PartialEq, Debug, Default)]
pub enum Quick {
    #[default]
    Standard,
    Menu,
    Resources,
    Processes,
}
impl Quick {
    fn name(self) -> &'static str {
        match self {
            Self::Standard => "standard",
            Self::Menu => "menu",
            Self::Resources => "resources",
            Self::Processes => "processes",
        }
    }
}
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Action {
    Open(Page),
    Expand(Quick),
    HistoryRange(u64),
    Compare(usize),
    SetLanguage(Language),
    BarToggle(usize),
    BarMove(usize, usize),
    BarReset,
    Select(usize),
    Apply,
    Reset,
    Remove,
    Cancel,
    Observe,
    Import,
    CheckUpdate,
    OpenUpdate,
    Dark,
    Quit,
}
#[derive(Default)]
pub struct Desktop {
    pub now: u64,
    pub page: Page,
    pub quick: Quick,
    pub rows: Vec<ProcessRow>,
    pub memory_bytes: (u64, u64),
    pub disk_bytes: Option<(u64, u64)>,
    pub values: Measurements,
    pub series: [Series; 7],
    pub metric: usize,
    pub range_s: u64,
    pub dark: bool,
    pub language: Language,
    pub bar: BarOrder,
    pub packs: Vec<Pack>,
    pub selected: Option<String>,
    pub store: Option<Store>,
    pub sensors: Sensors,
    pub observation: Observation,
    pub incidents: Vec<Incident>,
    pub high: Option<Incident>,
    pub staged: bool,
    pub reactivate: bool,
    pub problem: bool,
    pub preview: Option<Pack>,
    pub message: Option<String>,
    pub update: crate::updates::Update,
    pub return_to: Option<Page>,
    pub smoke: bool,
}

pub fn tray_menu(language: Language) -> [(&'static str, Action); 5] {
    let text = |en, zh, ja, ko| language.text(en, zh, ja, ko);
    [
        (
            text("Quick view", "快速查看", "クイックビュー", "빠른 보기"),
            Action::Open(Page::Quick),
        ),
        (
            text("Dashboard", "仪表盘", "ダッシュボード", "대시보드"),
            Action::Open(Page::Overview),
        ),
        (
            text("Settings", "设置", "設定", "설정"),
            Action::Open(Page::Settings),
        ),
        (
            text("Floating bar", "悬浮条", "フローティングバー", "플로팅 바"),
            Action::Open(Page::Bar),
        ),
        (text("Quit", "退出", "終了", "종료"), Action::Quit),
    ]
}

fn fmt(x: Option<f64>, suffix: &str) -> String {
    x.map(|x| format!("{x:.1}{suffix}"))
        .unwrap_or_else(|| "—".into())
}

fn rate(mb: Option<f64>) -> String {
    match mb {
        Some(x) if x >= 1_000. => format!("{:.2} GB/s", x / 1_000.),
        Some(x) if x >= 1. => format!("{x:.1} MB/s"),
        Some(x) if x >= 0.001 => format!("{:.1} KB/s", x * 1_000.),
        Some(x) => format!("{:.0} B/s", x * 1e6),
        None => "—".into(),
    }
}
fn local_seconds(ms: u64) -> u64 {
    let Ok(seconds) = (ms / 1000).try_into() else {
        return ms / 1000;
    };
    let mut local = std::mem::MaybeUninit::<libc::tm>::uninit();
    // SAFETY: the supplied output buffer belongs to this invocation, read only on success.
    unsafe {
        #[cfg(unix)]
        if !libc::localtime_r(&seconds, local.as_mut_ptr()).is_null() {
            #[allow(clippy::unnecessary_cast)] // c_long is 32 bits on ILP32.
            let offset = local.assume_init().tm_gmtoff as i64;
            return (seconds as u64).saturating_add_signed(offset);
        }
        #[cfg(windows)]
        if libc::localtime_s(local.as_mut_ptr(), &seconds) == 0 {
            let local = local.assume_init();
            let mut utc = std::mem::MaybeUninit::<libc::tm>::uninit();
            if libc::gmtime_s(utc.as_mut_ptr(), &seconds) == 0 {
                let utc = utc.assume_init();
                let days = match (local.tm_year, local.tm_yday).cmp(&(utc.tm_year, utc.tm_yday)) {
                    std::cmp::Ordering::Less => -1,
                    std::cmp::Ordering::Equal => 0,
                    std::cmp::Ordering::Greater => 1,
                };
                let offset = days * 86400
                    + (local.tm_hour - utc.tm_hour) * 3600
                    + (local.tm_min - utc.tm_min) * 60;
                return (seconds as u64).saturating_add_signed(i64::from(offset));
            }
        }
    }
    ms / 1000
}
fn timestamp(ms: u64) -> String {
    let t = local_seconds(ms);
    format!("{:02}:{:02}:{:02}", t / 3600 % 24, t / 60 % 60, t % 60)
}
fn capacity(bytes: (u64, u64), unit: f64) -> (String, Option<f64>) {
    let (used, total) = bytes;
    if total == 0 || used > total {
        return ("—".into(), None);
    }
    (
        format!("{:.2} / {:.2} GB", used as f64 / unit, total as f64 / unit),
        Some(used as f64 / total as f64),
    )
}
fn process_size(bytes: u64) -> String {
    let mb = bytes as f64 / (1 << 20) as f64;
    if mb >= 1024. {
        format!("{:.2} GB", mb / 1024.)
    } else {
        format!("{mb:.1} MB")
    }
}
impl Desktop {
    pub fn size(&self) -> (i32, i32) {
        match self.page {
            Page::Hidden => (0, 0),
            Page::Quick => match self.quick {
                Quick::Standard => (336, 360),
                Quick::Resources => (336, 468),
                Quick::Processes => (336, 460),
                Quick::Menu => (336, 384),
            },
            Page::Bar | Page::Narrow => self.bar.size(self.page == Page::Bar),
            _ => (1000, 720),
        }
    }

    /// Notification systems consume ARGB pixels rather than the RGBA frame format.
    pub fn icon(&self) -> [u32; 1024] {
        let theme = self.active();
        let tint = theme
            .and_then(|p| {
                peakmon_theme::rgb(if self.dark {
                    &p.dark.accent
                } else {
                    &p.light.accent
                })
            })
            .unwrap_or(0x73d5bb);
        let mut surface = Surface::default();
        let mut pixels = [0u32; 1024];
        if !surface.begin(32, 32, 1, None) {
            return pixels;
        }
        surface.ring([2, 2, 28, 28], 100.0, 0x738083);
        if let Some(cpu) = self.values[0] {
            surface.ring([2, 2, 28, 28], cpu, tint);
        }
        if let Some(d) = theme.and_then(|p| p.decoration.as_ref()) {
            for (x, y) in d.pixels() {
                surface.fill([8 + x, 8 + y, 1, 1], 0, tint, 255);
            }
        }
        for (p, rgba) in pixels.iter_mut().zip(surface.pixels().chunks_exact(4)) {
            *p = u32::from_be_bytes([rgba[3], rgba[0], rgba[1], rgba[2]]);
        }
        pixels
    }

    pub fn tooltip(&self) -> String {
        let mut tip = String::with_capacity(96);
        tip.push_str("Peakmon");
        let ram = self.language.text("RAM", "内存", "メモリ", "메모리");
        for (label, value, digits, unit) in [
            ("CPU", self.values[0].map(f64::round), 0, "%"),
            (ram, self.values[1], 1, "%"),
            ("↓", self.values[2], 1, " MB/s"),
            ("↑", self.values[3], 1, " MB/s"),
        ] {
            tip.push_str("   ");
            tip.push_str(label);
            tip.push(' ');
            if let Some(x) = value {
                let _ = write!(tip, "{x:.digits$}{unit}");
            } else {
                tip.push('—');
            }
        }
        tip
    }
    pub fn activity_seconds(&self) -> u64 {
        if self.page == Page::Quick {
            60
        } else {
            DASHBOARD_SECONDS
        }
    }
    fn history(&self, v: &mut Value) {
        let lang = |en, zh, ja, ko| self.language.text(en, zh, ja, ko);
        let metric = self.metric;
        let range = self.range_s.max(3600);
        let unit = ["%", "%", " MB/s", " MB/s", "%", " W", " °C"][metric];
        v["hours"] = (range / 3600).into();
        v["unit"] = unit.into();
        v["tolerance"] = match range {
            3600 if metric >= 4 => 5.,
            3600 => 1.5,
            21600 => 5.,
            _ => 30.,
        }
        .into();

        // Keep the chart and its summary on the same weighted history window.
        let buckets = self.series[metric].window(self.now, range);
        let mut points = Vec::with_capacity(buckets.len());
        let mut total = 0.;
        let mut count = 0u64;
        let mut low = f64::INFINITY;
        let mut high = f64::NEG_INFINITY;
        let mut latest = 0.;
        for b in buckets {
            let age = (self.now - b.last_ms) as f64 / 1000.;
            points.push(json!([age, b.mean, b.gap, b.min, b.max, b.count]));
            latest = b.last;
            low = low.min(b.min);
            high = high.max(b.max);
            total += b.mean * b.count as f64;
            count += b.count;
        }
        v["history"] = Value::Array(points);
        v["stats"] = if count == 0 {
            Value::Null
        } else {
            [latest, total / count as f64, low, high]
                .into_iter()
                .map(|v| format!("{v:.1}{unit}"))
                .collect()
        };
        v["events"] = self.incidents.iter().rev()
            .filter(|e| self.now.saturating_sub(e.end) <= range * 1000)
            .map(|e| json!({
                "id": e.start.to_string(),
                "start": self.now.saturating_sub(e.start) as f64 / 1000.,
                "end": self.now.saturating_sub(e.end) as f64 / 1000.,
                "name": lang("High CPU", "CPU 高负载", "CPU 高負荷", "높은 CPU 사용률"),
                "time": format!("{} – {}", timestamp(e.start), timestamp(e.end)),
                "detail": lang("CPU at or above 80% for at least 10 seconds",
                    "CPU ≥ 80% 持续至少 10 秒", "CPU 使用率が 80% 以上の状態が 10 秒以上続きました",
                    "CPU 사용률이 80% 이상인 상태가 10초 이상 지속되었습니다."),
                "value": format!("{:.1}%", e.peak),
                "metric": 0
            })).collect();
    }

    fn fps(&self) -> Vec<Value> {
        let obs = &self.observation;
        let end = if obs.start.is_some() {
            self.now
        } else {
            obs.samples.last().map_or(self.now, |s| s.0)
        };
        let mut previous = None;
        obs.samples
            .iter()
            .filter_map(|&(time, value)| {
                let age = end.checked_sub(time).filter(|age| *age <= 60000)?;
                let gap = previous
                    .replace(time)
                    .is_none_or(|t| time.saturating_sub(t) > 3000);
                Some(json!([age as f64 / 1000., value, gap]))
            })
            .collect()
    }

    fn resources(&self) -> Value {
        let lang = |en, zh, ja, ko| self.language.text(en, zh, ja, ko);
        let memory = capacity(self.memory_bytes, 1_073_741_824.);
        let disk = capacity(self.disk_bytes.unwrap_or_default(), 1e9);
        let down = rate(self.values[2]);
        let up = rate(self.values[3]);
        let mut rows = Vec::with_capacity(5);
        rows.push(json!({
            "name": lang("Memory", "内存", "メモリ", "메모리"), "icon": "memory",
            "value": memory.0, "ratio": memory.1, "metric": 1
        }));
        rows.push(json!({
            "name": lang("Disk", "磁盘", "ディスク", "디스크"), "icon": "disk",
            "value": disk.0, "ratio": disk.1
        }));
        rows.push(json!({
            "name": lang("Network", "网络", "ネットワーク", "네트워크"), "icon": "network",
            "value": format!("↓ {down}   ↑ {up}"), "down": format!("↓ {down}"),
            "up": format!("↑ {up}"), "metric": 2
        }));
        if let Some(battery) = self.sensors.battery {
            rows.push(json!({
                "name": lang("Battery", "电池", "バッテリー", "배터리"), "icon": "battery",
                "value": format!("{battery:.1}%")
            }));
        }
        let mut temp = fmt(self.sensors.temperature, " °C");
        if let Some(fan) = self.sensors.fan {
            let _ = write!(temp, "  {fan:.0} rpm");
        }
        rows.push(json!({
            "name": lang("Sensors", "传感器", "センサー", "센서"), "icon": "temp",
            "value": temp, "metric": 6
        }));
        Value::Array(rows)
    }

    fn input(&self) -> Value {
        if self.page == Page::Hidden {
            return Value::Null;
        }
        let lang = |en, zh, ja, ko| self.language.text(en, zh, ja, ko);
        let selected = self.active();
        let palette = selected.map(|p| if self.dark { &p.dark } else { &p.light });
        let names = [
            "CPU",
            lang("Memory", "内存", "メモリ", "메모리"),
            lang("Download", "下载", "受信", "다운로드"),
            lang("Upload", "上传", "送信", "업로드"),
            "GPU",
            lang("CPU package", "CPU 封装功耗", "CPUパッケージ", "CPU 패키지"),
            lang("CPU temp", "CPU 温度", "CPU温度", "CPU 온도"),
        ];
        let model = if cfg!(windows) { "Windows" } else { "Linux" };
        let mut v = json!({
            "page": self.page.name(), "language": self.language.code(), "dark": self.dark,
            "solid": true, "native": false, "palette": palette,
            "decoration": selected.and_then(|p| p.decoration.as_ref()),
        });
        if !self.page.overlay() {
            v["device"] = model.into();
            v["details"] = std::env::consts::ARCH.into();
        }
        match self.page {
            Page::Bar | Page::Narrow => {
                v["barReadings"] = "custom".into();
                v["barFields"] = self.bar.fields(&self.values, &names);
            }
            Page::Quick | Page::Overview => {
                if self.page == Page::Quick {
                    v["quick"] = self.quick.name().into();
                    v["model"] = model.into();
                    if self.quick == Quick::Menu {
                        v["canReset"] = selected.is_some().into();
                        return v;
                    }
                }
                let span = self.activity_seconds();
                v["powerLabel"] = names[5].into();
                for (key, i) in [("cpu", 0), ("gpu", 4), ("power", 5)] {
                    v[key] = self.values[i].into();
                    v["lines"][key] = self.series[i]
                        .window(self.now, span)
                        .map(|b| json!([(self.now - b.last_ms) as f64 / 1000., b.last, b.gap]))
                        .collect();
                }
                if self.page == Page::Overview {
                    v["clock"] = local_seconds(self.now).into();
                    v["activityMetrics"] = json!([0, 4, 5]);
                    v["processes"] = self.rows.iter().map(|(name, pid, cpu, bytes, threads)| {
                        let mut row = json!({
                            "name": name, "pid": pid, "cpu": cpu, "bytes": bytes, "threads": threads,
                        });
                        row["memory"] = process_size(*bytes).into();
                        row
                    }).collect();
                } else if self.quick == Quick::Processes {
                    v["processes"] = self
                        .rows
                        .iter()
                        .take(3)
                        .map(|(name, pid, cpu, ..)| json!({"name": name, "pid": pid, "cpu": cpu}))
                        .collect();
                }
                if self.page == Page::Overview || self.quick == Quick::Resources {
                    v["resources"] = self.resources();
                }
            }
            Page::History | Page::Fps => {
                v["clock"] = local_seconds(self.now).into();
                v["recording"] = self.observation.start.is_some().into();
                v["metrics"] = json!(names);
                v["metric"] = self.metric.into();
                v["metricIcons"] = json!(["cpu", "memory", "down", "up", "gpu", "power", "temp"]);
                if self.page == Page::Fps {
                    v["fps"] = Value::Array(self.fps());
                    v["unavailable"] = (!cfg!(windows) || self.observation.unavailable).into();
                    v["fpsSupported"] = json!(cfg!(windows));
                    v["source"] = json!(if cfg!(windows) {
                        lang(
                            "Windows DWM · Desktop presentation",
                            "Windows DWM · 全桌面呈现帧率",
                            "Windows DWM · デスクトップの描画フレームレート",
                            "Windows DWM · 데스크탑 프레임률",
                        )
                    } else {
                        lang(
                            "No desktop frame counter on this session",
                            "当前会话不提供桌面呈现帧计数",
                            "現在のセッションではデスクトップのフレーム数を取得できません",
                            "이 세션에서는 데스크탑 프레임률을 측정할 수 없습니다.",
                        )
                    });
                } else {
                    self.history(&mut v);
                }
            }
            Page::Settings => {
                self.bar.settings(&mut v, &names);
                v["appVersion"] = json!(env!("CARGO_PKG_VERSION"));
                v["updateState"] = json!(self.update.state());
                v["themes"] = self.packs.iter().map(|p| p.name.as_str()).collect();
                v["theme"] = json!(selected.map_or("Default", |p| p.name.as_str()));
                v["themeIndex"] =
                    json!(selected.and_then(|p| self.packs.iter().position(|t| t.id == p.id)));
                v["themeSwatches"] = self
                    .packs
                    .iter()
                    .map(|p| json!([p.light.accent, p.dark.accent, p.dark.canvas]))
                    .collect();
                if let Some(p) = &self.preview {
                    let installed = self.packs.iter().find(|old| old.id == p.id);
                    v["preview"] = json!(p.name);
                    v["previewInstalled"] = json!(installed.is_some());
                    v["replace"] = json!(installed.is_some_and(|old| old != p));
                    v["previewPalette"] = json!([p.light, p.dark]);
                }
                if let Some(m) = &self.message {
                    v["message"] = json!(m);
                } else if self.problem {
                    v["message"] = lang(
                        "Local history unavailable",
                        "本地存储失败",
                        "ローカル履歴を利用できません",
                        "로컬 기록을 사용할 수 없습니다.",
                    )
                    .into();
                }
                v["appearance"] = json!(if self.dark { "dark" } else { "light" });
            }
            _ => {}
        }
        v
    }
    fn action(&self, value: &str) -> Option<Action> {
        use Action::*;
        use Page::{Bar, Fps, Hidden, History, Narrow, Overview, Settings};
        Some(match value {
            "page:overview" => Open(Overview),
            "page:quick" => Open(Page::Quick),
            "page:bar" => Open(Bar),
            "page:narrow" => Open(Narrow),
            _ if value.starts_with("bar") => return self.bar.action(value),
            "page:settings" => Open(Settings),
            "page:history" => Open(History),
            "page:fps" => Open(Fps),
            "rotate" => Open(if self.page == Bar { Narrow } else { Bar }),
            "quick:standard" => Expand(Quick::Standard),
            "quick:menu" => Expand(Quick::Menu),
            "quick:resources" => Expand(Quick::Resources),
            "quick:processes" => Expand(Quick::Processes),
            "close" if self.page == Page::Quick => self.toggle_quick(),
            "close" => Open(Hidden),
            "back" => self.back(),
            "language:zh" => SetLanguage(Language::Chinese),
            "language:en" => SetLanguage(Language::English),
            "language:ja" => SetLanguage(Language::Japanese),
            "language:ko" => SetLanguage(Language::Korean),
            "appearance:light" if self.dark => Dark,
            "appearance:dark" if !self.dark => Dark,
            "apply" => Apply,
            "reset" => Reset,
            "remove" => Remove,
            "cancel" => Cancel,
            "import" => Import,
            "update:check" => CheckUpdate,
            "update:open" => OpenUpdate,
            "quit" => Quit,
            "observe" if cfg!(windows) => Observe,
            "metric:cpu" => Open(Overview),
            "metric:gpu" => Compare(4),
            "metric:power" => Compare(5),
            "metric:memory" => Compare(1),
            "metric:network" => Compare(2),
            _ => {
                let (name, index) = value.split_once(':')?;
                let index = index.parse::<usize>().ok()?;
                match name {
                    "hours" if self.page == History && matches!(index, 1 | 6 | 24) => {
                        HistoryRange(index as u64 * 3600)
                    }
                    "metric" if index < self.series.len() => Compare(index),
                    "theme" if index < self.packs.len() => Select(index),
                    "process" => Open(Overview),
                    _ => return None,
                }
            }
        })
    }
}

/// A native window owns one persistent UI instance. Input, hit testing, sorting,
/// scrolling, focus, search and animation all use the geometry of its last frame.
pub struct Scene {
    ui: Ui,
    input: Value,
    clock: Instant,
}

impl Default for Scene {
    fn default() -> Self {
        Self {
            ui: Ui::default(),
            input: Value::Null,
            clock: Instant::now(),
        }
    }
}
impl Scene {
    pub fn update(&mut self, app: &Desktop) {
        // A closed dashboard should not retain its high-DPI target while the
        // tray is the only surface on screen. Persisted preferences live on Desktop.
        if app.page == Page::Hidden && !self.input.is_null() {
            self.ui = Ui::default();
        }
        self.input = app.input();
    }
    fn now(&self) -> u64 {
        self.clock.elapsed().as_millis() as u64
    }
    pub fn animating(&self) -> bool {
        self.ui.animating(self.now())
    }
    #[cfg(target_os = "linux")]
    pub fn searching(&self) -> bool {
        self.ui.searching()
    }
    pub fn draggable(&self, x: i32, y: i32) -> bool {
        self.ui.hit(x, y).is_some_and(|h| h.action == "drag")
    }
    pub fn event(
        &mut self,
        app: &Desktop,
        kind: &str,
        x: i32,
        y: i32,
        text: &str,
    ) -> Option<Action> {
        let (kind, x, y, text) = if kind == "input" && !self.ui.searching() {
            match text {
                "q" | "Q" => return Some(Action::Quit),
                " " => ("key", 0, 0, "Enter"),
                _ => return None,
            }
        } else {
            (kind, x, y, text)
        };
        let command = self.ui.event(kind, x, y, text, self.now());
        app.action(&command)
    }
    // Smoke tests activate an actual painted control using its shared hit target.
    pub fn click_action(&mut self, app: &Desktop, wanted: Action) -> Option<Action> {
        let [x, y, w, h] = self
            .ui
            .hits()
            .iter()
            .find(|hit| app.action(&hit.action) == Some(wanted))?
            .rect;
        self.event(app, "click", x + w / 2, y + h / 2, "")
    }
    /// Cairo RGB24 and top-down BI_RGB both consume native-endian 0xXXRRGGBB.
    /// Only a byte-order conversion is performed here. Neither host paints widgets.
    pub fn write(&mut self, width: i32, height: i32, scale: i32, dest: &mut [u8]) -> bool {
        if self.input.is_null()
            || !self
                .ui
                .render(&self.input, width, height, scale, self.now())
        {
            return false;
        }
        let pixels = self.ui.pixels();
        if dest.len() != pixels.len() {
            return false;
        }
        for (dst, p) in dest.chunks_exact_mut(4).zip(pixels.chunks_exact(4)) {
            dst.copy_from_slice(&u32::from_be_bytes([255, p[0], p[1], p[2]]).to_ne_bytes());
        }
        true
    }
}

#[cfg(test)]
mod tests;
