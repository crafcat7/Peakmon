//! Ordered, data-only selection for the horizontal and vertical floating bar.
use super::{Action, Page, fmt, rate};
use crate::storage::{METRICS, Measurements};
use serde_json::{Value, json};

// Same indices as Feed::poll and the history picker. Only the stable IDs are persisted.
const IDS: [&str; METRICS] = [
    "cpuPercent",
    "memoryPercent",
    "download",
    "upload",
    "gpuPercent",
    "powerWatts",
    "cpuTemperature",
];
const MAX: usize = 6;

pub struct BarOrder(Vec<usize>);

impl Default for BarOrder {
    fn default() -> Self {
        Self(vec![0, 1, 2])
    }
}

impl BarOrder {
    pub fn restore(saved: &str) -> Self {
        let mut order = Vec::new();
        for id in saved.split(',') {
            let Some(i) = IDS.iter().position(|&name| name == id) else {
                continue;
            };
            if !order.contains(&i) {
                order.push(i);
            }
            if order.len() == MAX {
                break;
            }
        }
        if order.is_empty() {
            Self::default()
        } else {
            Self(order)
        }
    }

    pub fn ids(&self) -> Vec<&'static str> {
        self.0.iter().map(|&i| IDS[i]).collect()
    }

    pub(super) fn size(&self, horizontal: bool) -> (i32, i32) {
        let bounds = peakmon_ui::layout::floating_bar(horizontal, self.0.len());
        (bounds.width, bounds.height)
    }

    pub(super) fn settings(&self, v: &mut Value, names: &[&str; METRICS]) {
        v["readings"] = json!("custom");
        v["barOrder"] = json!(self.ids());
        v["choices"] = Value::Array(
            IDS.iter()
                .zip(names)
                .map(|(id, name)| json!({"id":id,"name":name}))
                .collect(),
        );
    }

    pub(super) fn fields(&self, values: &Measurements, names: &[&str; METRICS]) -> Value {
        Value::Array(
            self.0
                .iter()
                .map(|&i| {
                    let mut item = json!({"id":IDS[i],"name":names[i]});
                    let value = values[i].filter(|n| n.is_finite());
                    let text = match (i, value) {
                        (_, None) => "—".to_owned(),
                        (0 | 1 | 4, Some(n)) => {
                            item["percent"] = n.into();
                            item["detail"] = fmt(value, "%").into();
                            format!("{n:.0}%")
                        }
                        (2 | 3, Some(mb)) => {
                            item["detail"] = rate(value).into();
                            compact_rate(mb)
                        }
                        (5, _) => fmt(value, " W"),
                        (_, Some(n)) => format!("{n:.0}°C"),
                    };
                    item["value"] = text.into();
                    item
                })
                .collect(),
        )
    }

    pub(super) fn action(&self, command: &str) -> Option<Action> {
        if command == "barReset" {
            return Some(Action::BarReset);
        }
        let (kind, arg) = command.split_once(':')?;
        if kind == "barMove" {
            let (index, direction) = arg.split_once(':')?;
            let src = index.parse::<usize>().ok()?;
            let dst = match direction {
                "up" => src.checked_sub(1)?,
                "down" => src.checked_add(1)?,
                _ => return None,
            };
            return Some(Action::BarMove(src, dst));
        }
        let index = IDS.iter().position(|&id| id == arg)?;
        match kind {
            "barMetric" if self.0.contains(&index) => Some(Action::Open(Page::Quick)),
            "barToggle" => Some(Action::BarToggle(index)),
            _ => None,
        }
    }

    pub fn edit(&mut self, action: Action) -> bool {
        let len = self.0.len();
        match action {
            Action::BarReset => *self = Self::default(),
            Action::BarMove(src, dst) if src < len && dst < len => self.0.swap(src, dst),
            Action::BarToggle(i) if i < METRICS => match self.0.iter().position(|&id| id == i) {
                Some(pos) if len > 1 => {
                    self.0.remove(pos);
                }
                None if len < MAX => self.0.push(i),
                _ => return false,
            },
            _ => return false,
        }
        true
    }
}

// The feed stores MB/s. Use the same compact SI suffixes as the macOS bar.
fn compact_rate(mb: f64) -> String {
    let mut value = mb * 1e6;
    for suffix in ["B", "K", "M", "G", "T"] {
        if value < 999.5 || suffix == "T" {
            let digits = usize::from(suffix != "B" && value < 9.95);
            return format!("{value:.digits$}{suffix}");
        }
        value /= 1000.;
    }
    unreachable!()
}
