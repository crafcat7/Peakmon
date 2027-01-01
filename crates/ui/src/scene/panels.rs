//! Quick view, floating readout, edge tab and compact macOS status template.
//! All geometry, glyphs, plots, marks and hit targets use the same point space.
use super::*;
use crate::layout::BAR_CONTROLS;

pub(super) fn draw(f: &mut Frame<'_>, input: &Value, page: &str, cache: &mut retained::Retained) {
    if page == "status" {
        // NSStatusBar tints the resulting alpha mask for the current menu bar.
        f.status_width = status(f, &input["status"], 0, 0, 0);
        return;
    }
    let native = input["native"] == true;
    let horizontal = page == "bar";
    if input["tucked"] == true && page != "quick" {
        let (w, h) = if horizontal { (56, 6) } else { (6, 56) };
        let (x, y) = ((f.w - w) / 2, (f.h - h) / 2);
        f.s.fill([x - 1, y - 1, w + 2, h + 2], 4, f.paper, 230);
        f.s.fill([x, y, w, h], 3, f.ink, 200);
        f.hit(
            [0, 0, f.w, f.h],
            "reveal",
            f.lang(
                "Reveal floating bar",
                "展开悬浮条",
                "フローティングバーを表示",
                "플로팅 바 보기",
            ),
        );
        return;
    }
    f.s.panel_background(
        if native { 24 } else { 0 },
        f.paper,
        background_alpha(input),
    );
    if page == "quick" {
        quick(f, input, cache);
    } else {
        floating(f, input, horizontal, native);
    }
}

fn highlight(f: &mut Frame<'_>, rect: Rect) {
    if f.hover(rect) {
        f.s.fill(rect, 10, f.ink, 22);
    }
}

fn row(f: &mut Frame<'_>, y: i32, title: &str, icon: &str, action: &str, expanded: bool) {
    let bounds = [14, y, f.w - 28, 38];
    highlight(f, bounds);
    let tint = if expanded { f.accent } else { f.muted };
    let weight = if expanded { "bold" } else { "" };
    f.s.icon([27, y + 11, 16, 16], icon, tint);
    f.text([58, y, f.w - 107, 38], title, 13, f.ink, weight);
    if action != "quit" {
        let chevron = if expanded { "down" } else { "right" };
        f.s.icon([f.w - 36, y + 12, 14, 14], chevron, tint);
    }
    f.hit(bounds, action, title);
}

pub(super) fn background_alpha(input: &Value) -> u8 {
    if input["native"] != true || input["solid"] == true {
        255
    } else if input["dark"] == true {
        140
    } else {
        68
    }
}

fn quick_header(f: &mut Frame<'_>, input: &Value, quick: &str) {
    let [x, _, width, _] = shell::brand(f, input, 19, 25);
    let model = string(&input["model"]).trim();
    let actions = f.w - 76;
    if !model.is_empty() {
        let left = x + width + 12;
        f.text([left, 10, actions - left - 8, 30], model, 12, f.muted, "");
    }

    let navigation = match quick {
        "menu" => (
            "left",
            "quick:standard",
            f.lang(
                "Back to quick view",
                "返回快速查看",
                "クイックビューに戻る",
                "빠른 보기로 돌아가기",
            ),
        ),
        "metrics" => (
            "left",
            "quick:menu",
            f.lang(
                "Back to menu",
                "返回菜单",
                "メニューに戻る",
                "메뉴로 돌아가기",
            ),
        ),
        _ => (
            "more",
            "quick:menu",
            f.lang("More actions", "更多操作", "その他の操作", "추가 작업"),
        ),
    };
    let close = (
        "close",
        "close",
        f.lang(
            "Close quick view",
            "关闭快速查看",
            "クイックビューを閉じる",
            "빠른 보기 닫기",
        ),
    );
    for (x, (icon, action, label)) in [(actions, navigation), (actions + 32, close)] {
        let bounds = [x, 10, 30, 30];
        if f.hover(bounds) {
            f.s.fill(bounds, 15, f.ink, 22);
        }
        let size = if icon == "close" { 14 } else { 18 };
        f.s.icon(
            [x + 15 - size / 2, 25 - size / 2, size, size],
            icon,
            f.muted,
        );
        f.hit(bounds, action, label);
    }
}

fn quick(f: &mut Frame<'_>, input: &Value, cache: &mut retained::Retained) {
    let quick = string(&input["quick"]);
    let w = f.w;
    quick_header(f, input, quick);
    if quick == "metrics" {
        metric_options(f, input);
        return;
    }
    if quick == "menu" {
        let native = input["native"] == true;
        let can_reset = input["canReset"] != false;
        let mut y = if native { 77 } else { 58 };
        let quit_y = f.h - 53;
        // Share the space freed by hidden options, leaving a larger gap before Quit.
        let count = 4 + i32::from(native) + i32::from(can_reset);
        let step = ((quit_y - y - 14) / count).clamp(38, 56);
        if native {
            // Show complete readings only. With a long selection, the count
            // links to a submenu carrying all current values in full.
            let details = list(&input["statusDetails"]);
            let mut summary = String::new();
            for n in (0..=details.len().min(4)).rev() {
                let values = details[..n]
                    .iter()
                    .map(string)
                    .collect::<Vec<_>>()
                    .join("  ·  ");
                let extra = details.len() - n;
                summary = if n == 0 {
                    match f.language {
                        Language::Chinese => format!("{extra} 项菜单栏指标"),
                        Language::Japanese => format!("メニューバーの項目 {extra} 件"),
                        Language::Korean => format!("메뉴 막대 항목 {extra}개"),
                        Language::English => format!("{extra} menu bar readings"),
                    }
                } else if extra == 0 {
                    values
                } else {
                    format!("{values}  ·  +{extra}")
                };
                if f.s.measure(&summary, 11, "") <= w - 40 {
                    break;
                }
            }
            f.text([20, 51, w - 40, 25], &summary, 11, f.muted, "");
            row(
                f,
                y,
                f.lang(
                    "Menu bar readings",
                    "菜单栏指标",
                    "メニューバーの項目",
                    "메뉴 막대 항목",
                ),
                "window",
                "quick:metrics",
                false,
            );
            y += step;
        }
        let bar = if native && input["floating"] == true {
            f.lang(
                "Hide floating bar",
                "隐藏悬浮条",
                "フローティングバーを隠す",
                "플로팅 바 숨기기",
            )
        } else {
            f.lang("Floating bar", "悬浮条", "フローティングバー", "플로팅 바")
        };
        for (label, icon, action) in [
            (
                f.lang("Dashboard", "仪表盘", "ダッシュボード", "대시보드"),
                "dashboard",
                "page:overview",
            ),
            (
                f.lang("History", "历史", "履歴", "기록"),
                "history",
                "page:history",
            ),
            (bar, "pin", "page:bar"),
            (
                f.lang("Settings", "设置", "設定", "설정"),
                "settings",
                "page:settings",
            ),
            (
                f.lang(
                    "Restore Default",
                    "恢复默认",
                    "デフォルトに戻す",
                    "기본값 복원",
                ),
                "left",
                "reset",
            ),
        ] {
            if action != "reset" || can_reset {
                row(f, y, label, icon, action, false);
                y += step;
            }
        }
        row(
            f,
            quit_y,
            f.lang(
                "Quit Peakmon",
                "退出 Peakmon",
                "Peakmon を終了",
                "Peakmon 종료",
            ),
            "close",
            "quit",
            false,
        );
        return;
    }
    cache.prefix = [f.nhits, f.ntexts];
    activity(f, input);
    let mut y = 210;
    let resources = quick == "resources";
    let processes = quick == "processes";
    row(
        f,
        y,
        f.lang("Resources", "资源概览", "リソース", "리소스"),
        "resources",
        if resources {
            "quick:standard"
        } else {
            "quick:resources"
        },
        resources,
    );
    if resources {
        // The five details share the metric icon, label and value columns.
        // Keep them close to their heading and separate the next disclosure.
        y += 38;
        let items = list(&input["resources"]);
        let height = (110 / items.len().max(1) as i32).clamp(22, 27);
        for (i, item) in items.iter().take(5).enumerate() {
            let top = y + i as i32 * height;
            let icon = string(&item["icon"]);
            let name = string(&item["name"]);
            let value = string(&item["value"]);
            f.s.icon([28, top + (height - 14) / 2, 14, 14], icon, f.muted);
            let label_width = f.s.measure(name, 12, "").min(84) + 1;
            f.text([58, top, label_width, height], name, 12, f.muted, "");
            let left = 58 + label_width + 8;
            let rect = [left, top, w - 19 - left, height];
            let style = if matches!(icon, "memory" | "disk") {
                Reading::Capacity
            } else {
                Reading::Detail
            };
            reading(f, rect, value, style);
        }
        y += 110 + 10;
    } else {
        y += 42;
    }
    row(
        f,
        y,
        f.lang(
            "Active processes",
            "活跃进程",
            "実行中のプロセス",
            "활성 프로세스",
        ),
        "window",
        if processes {
            "quick:standard"
        } else {
            "quick:processes"
        },
        processes,
    );
    if processes {
        let rows = list(&input["processes"]);
        if rows.is_empty() {
            let label = if input["measuring"] == true {
                f.lang("Measuring…", "测量中…", "計測中…", "측정 중…")
            } else {
                f.lang(
                    "No data yet",
                    "暂无数据",
                    "データがまだありません",
                    "아직 데이터가 없습니다",
                )
            };
            f.text([20, y + 40, w - 40, 90], label, 12, f.muted, "center");
        }
        for (i, p) in rows.iter().take(3).enumerate() {
            let top = y + 38 + i as i32 * 32;
            let bounds = [14, top, w - 28, 30];
            let name = string(&p["name"]);
            let cpu = p["cpu"]
                .as_f64()
                .map_or_else(|| "—".into(), |x| format!("{x:.1}%"));
            highlight(f, bounds);
            f.s.icon([28, top + 8, 14, 14], "window", f.muted);
            f.text([58, top, w - 152, 30], name, 12, f.ink, "");
            reading(f, [w - 89, top, 70, 30], &cpu, Reading::Detail);
            if let Some(pid) = p["pid"].as_u64() {
                f.hit(bounds, &format!("process:{pid}"), &format!("{name} {cpu}"));
            }
        }
    }
    row(
        f,
        f.h - 47,
        f.lang(
            "Open dashboard",
            "打开仪表盘",
            "ダッシュボードを開く",
            "대시보드 열기",
        ),
        "dashboard",
        "page:overview",
        false,
    );
}

pub(super) fn activity(f: &mut Frame<'_>, input: &Value) {
    let w = f.w;
    let power = input["powerLabel"].as_str().unwrap_or(f.lang(
        "System power",
        "系统功耗",
        "消費電力",
        "시스템 전력",
    ));
    let mut text = std::mem::take(&mut f.scratch.text);
    for (i, (key, label, tint, action)) in [
        ("cpu", "CPU", f.accent, "metric:cpu"),
        ("gpu", "GPU", f.blue, "metric:gpu"),
        ("power", power, f.amber, "metric:power"),
    ]
    .into_iter()
    .enumerate()
    {
        let y = 55 + 48 * i as i32;
        let bounds = [14, y, w - 28, 46];
        highlight(f, bounds);
        let value = input[key].as_f64();
        let series = list(&input["lines"][key]);
        let maximum = if key == "power" {
            let peak = series
                .iter()
                .filter(|p| p[0].as_f64().is_some_and(|age| (0.0..=60.0).contains(&age)))
                .filter_map(|p| p[1].as_f64())
                .fold(value.unwrap_or_default(), f64::max);
            (peak / 10.0).ceil().max(1.0) * 10.0
        } else {
            if let Some(pct) = value {
                f.s.ring([19, y + 7, 32, 32], pct, tint);
            }
            100.0
        };
        label.clone_into(&mut text);
        text.push(' ');
        let start = text.len();
        if let Some(value) = value {
            write!(text, "{value:.1}").unwrap();
            text.push_str(if key == "power" { " W" } else { "%" });
        } else {
            text.push('—');
        }
        f.s.icon([27, y + 15, 16, 16], key, tint);
        f.text([58, y, w - 236, 46], label, 13, f.ink, "bold");
        f.plot(
            [w - 176, y + 9, 83, 28],
            series,
            (60., 0.),
            maximum,
            tint,
            false,
        );
        reading(f, [w - 91, y, 72, 46], &text[start..], Reading::Activity);
        f.hit(bounds, action, &text);
    }
    f.scratch.text = text;
}

/// The status item's secondary click opens these controls on the same
/// surface as Quick View. Match the settings editor's IDs and commands.
fn metric_options(f: &mut Frame<'_>, input: &Value) {
    let order = list(&input["order"]);
    let choices = list(&input["choices"]);
    let row_height = (f.h - 113) / choices.len().max(1) as i32;
    for (i, choice) in choices.iter().enumerate() {
        let y = 53 + i as i32 * row_height;
        let id = string(&choice["id"]);
        let title = string(&choice["name"]);
        let value = string(&choice["value"]);
        let selected = order.contains(&choice["id"]);
        let enabled = !selected || order.len() > 1;
        let rect = [14, y, f.w - 28, row_height];
        if enabled {
            highlight(f, rect);
            f.hit(rect, &format!("toggle:{id}"), &format!("{title} {value}"));
        }
        if selected {
            f.s.icon([23, y + (row_height - 14) / 2, 14, 14], "check", f.accent);
        }
        let value_width = f.s.measure(value, 12, "bold") + 2;
        f.text(
            [48, y, f.w - 78 - value_width, row_height],
            title,
            13,
            if enabled { f.ink } else { f.muted },
            if selected { "bold" } else { "" },
        );
        reading(
            f,
            [f.w - 22 - value_width, y, value_width, row_height],
            value,
            Reading::Choice(selected),
        );
    }
    f.button(
        [19, f.h - 45, 98, 30],
        f.lang("CPU only", "仅 CPU", "CPU のみ", "CPU만 표시"),
        "menuReset",
        false,
    );
    f.button(
        [127, f.h - 45, f.w - 146, 30],
        f.lang(
            "Customize menu bar…",
            "自定义菜单栏…",
            "メニューバーをカスタマイズ…",
            "메뉴 막대 사용자화…",
        ),
        "customize",
        true,
    );
}

enum Reading {
    Bar,
    Narrow,
    Activity,
    Detail,
    Capacity,
    Choice(bool),
}

fn number_unit(display: &str) -> (&str, &str, i32) {
    let end = display
        .rfind(|c: char| c.is_ascii_digit())
        .map_or(display.len(), |i| i + 1);
    let (number, suffix) = display.split_at(end);
    let unit = suffix.trim_start();
    let gap = match unit {
        "" => 0,
        "%" | "°C" => 1,
        _ => 2,
    };
    (number, unit, gap)
}

// Fit a whole row before painting. Keep the original string as one VoiceOver
// reading, even when the row contains two values with different units.
fn reading(f: &mut Frame<'_>, rect: Rect, display: &str, style: Reading) {
    let [x, y, w, h] = rect;
    let (size, unit_size, align) = match style {
        Reading::Bar => (14, 11, ""),
        Reading::Narrow => (14, 11, "center"),
        Reading::Activity => (16, 13, "right"),
        _ => (12, 10, "right"),
    };
    // Hosts separate paired readings with multiple spaces. Only capacity
    // uses a slash as a separator, as transfer rates include "/s".
    let pair = match style {
        Reading::Capacity => display.split_once('/'),
        Reading::Detail => display.trim().split_once("  "),
        _ => None,
    };
    let (left, right) = pair.unwrap_or((display, ""));
    let (number, unit, gap) = number_unit(left.trim());
    let (other, suffix, spacing) = number_unit(right.trim());
    let capacity = matches!(style, Reading::Capacity) && pair.is_some();
    let color = match style {
        Reading::Choice(true) => f.accent,
        Reading::Choice(false) => f.muted,
        _ => f.ink,
    };
    let primary = (color, "bold");
    let secondary = (f.muted, "");
    let first = if pair.is_some() && !number.contains(|c: char| c.is_ascii_digit()) {
        secondary
    } else {
        primary
    };
    for shrink in 0..=size - 10 {
        let digits = size - shrink;
        let small = (unit_size - shrink).max(9);
        let parts = [
            (number, 0, digits, first),
            (unit, gap, small, secondary),
            (if capacity { "/" } else { "" }, 5, digits, secondary),
            (
                other,
                if capacity { 5 } else { 10 },
                digits,
                if capacity { secondary } else { primary },
            ),
            (suffix, spacing, small, secondary),
        ];
        let mut total = 0;
        let widths = parts.map(|(text, pad, font, (_, weight))| {
            if text.is_empty() {
                return 0;
            }
            let width = f.s.measure(text, font, weight);
            total += pad + width;
            width
        });
        if total > w {
            continue;
        }
        let mut left = x + match align {
            "center" => (w - total) / 2,
            "right" => w - total,
            _ => 0,
        };
        for ((text, pad, font, (tint, weight)), width) in parts.into_iter().zip(widths) {
            if width == 0 {
                continue;
            }
            left += pad;
            let top = y + i32::from(font < digits);
            f.s.text([left, top, width, h], text, font, tint, weight);
            left += width;
        }
        f.readout(rect, display);
        return;
    }
    f.text(rect, display, 9, color, align);
}

fn bar_value(
    f: &mut Frame<'_>,
    bounds: Rect,
    horizontal: bool,
    (icon, badge, tint): (&str, &str, u32),
    percent: Option<f64>,
    display: &str,
) {
    let [x, y, w, h] = bounds;
    highlight(f, bounds);
    let (cx, cy) = if horizontal {
        (x + 15, y + h / 2)
    } else {
        (x + w / 2, y + if percent.is_some() { 17 } else { 20 })
    };
    if let Some(percent) = percent {
        f.s.ring([cx - 13, cy - 13, 26, 26], percent, tint);
    }
    if badge.is_empty() {
        f.s.icon([cx - 8, cy - 8, 16, 16], icon, tint);
    } else {
        // The localized hit label already includes the side or direction.
        f.s.icon([cx - 14, cy - 8, 16, 16], icon, tint);
        f.s.text([cx + 3, cy - 8, 12, 16], badge, 10, tint, "bold center");
    }
    let text_rect = if horizontal {
        // A bare glyph needs less space than a progress ring or a paired label.
        let inset = if percent.is_some() || !badge.is_empty() {
            34
        } else {
            26
        };
        [x + inset, y, w - inset - 7, h]
    } else {
        [x + 2, y + 30, w - 4, 20]
    };
    reading(
        f,
        text_rect,
        display,
        if horizontal {
            Reading::Bar
        } else {
            Reading::Narrow
        },
    );
}

fn custom_bar_value(f: &mut Frame<'_>, bounds: Rect, horizontal: bool, field: &Value) {
    let id = string(&field["id"]);
    let symbol = match id {
        "cpuPercent" => ("cpu", "", f.accent),
        "memoryPercent" => ("memory", "", f.blue),
        "gpuPercent" => ("gpu", "", f.blue),
        "powerWatts" => ("power", "", f.amber),
        "batteryPercent" => ("battery", "", f.accent),
        "download" => ("download", "", f.accent),
        "upload" => ("upload", "", f.blue),
        "diskRead" => ("disk", "R", f.blue),
        "diskWrite" => ("disk", "W", f.blue),
        "diskUsed" => ("disk", "", f.blue),
        "cpuTemperature" => ("temp", "", f.amber),
        "leftFan" => ("fan", "L", f.accent),
        "rightFan" => ("fan", "R", f.accent),
        "recentIssues" => ("warning", "", f.amber),
        _ => return,
    };
    let display = field["value"].as_str().unwrap_or("—");
    let percent = field["percent"]
        .as_f64()
        .filter(|n| (0.0..=100.0).contains(n));
    bar_value(f, bounds, horizontal, symbol, percent, display);
    let name = string(&field["name"]);
    let detail = field["detail"].as_str().unwrap_or(display);
    f.hit(
        bounds,
        &format!("barMetric:{id}"),
        &format!("{name} {detail}"),
    );
}

fn floating(f: &mut Frame<'_>, input: &Value, horizontal: bool, native: bool) {
    let (long, short) = if horizontal { (f.w, f.h) } else { (f.h, f.w) };
    let cell = |start, len| {
        if horizontal {
            [start, 4, len, short - 8]
        } else {
            [4, start, short - 8, len]
        }
    };
    let icon = |[x, y, w, h]: Rect| [x + (w - 16) / 2, y + (h - 16) / 2, 16, 16];
    let grip = cell(4, 26);
    highlight(f, grip);
    f.s.icon(icon(grip), "grip", f.muted);
    f.hit(
        grip,
        "drag",
        f.lang(
            "Move floating bar",
            "移动悬浮条",
            "フローティングバーを移動",
            "플로팅 바 이동",
        ),
    );
    let fields = list(&input["barFields"]);
    if input["barReadings"] == "custom" && (1..=6).contains(&fields.len()) {
        let length = (long - BAR_CONTROLS) / fields.len() as i32;
        for (i, field) in fields.iter().enumerate() {
            let bounds = cell(30 + i as i32 * length, length);
            custom_bar_value(f, bounds, horizontal, field);
        }
    } else {
        let keys = if input["barReadings"] == "resources" {
            ["cpu", "memory", "network"]
        } else {
            ["cpu", "gpu", "power"]
        };
        let length = (long - BAR_CONTROLS) / 3;
        for (i, key) in keys.into_iter().enumerate() {
            let bounds = cell(30 + i as i32 * length, length);
            let tint = [f.accent, f.blue, f.amber][i];
            let value = input[if key == "memory" {
                "memoryPercent"
            } else {
                key
            }]
            .as_f64();
            let percent = value.filter(|_| matches!(key, "cpu" | "gpu" | "memory"));
            let mark = if key == "network" { "down" } else { key };
            let display = match (key, value) {
                ("network", _) => input["download"].as_str().unwrap_or("—").to_string(),
                ("power", Some(n)) => format!("{n:.1} W"),
                (_, Some(n)) => format!("{n:.0}%"),
                _ => "—".into(),
            };
            bar_value(f, bounds, horizontal, (mark, "", tint), percent, &display);
            let label = match key {
                "cpu" => "CPU",
                "gpu" => "GPU",
                "memory" => f.lang("Memory", "内存", "メモリ", "메모리"),
                "network" => f.lang("Download", "下载", "受信", "다운로드"),
                _ => input["powerLabel"].as_str().unwrap_or(f.lang(
                    "System power",
                    "系统功耗",
                    "消費電力",
                    "시스템 전력",
                )),
            };
            let action = if native {
                format!("metric:{key}")
            } else {
                "page:quick".into()
            };
            f.hit(bounds, &action, &format!("{label} {display}"));
        }
    }
    let end = long - 68;
    let pin = cell(end + 7, 28);
    let close = cell(end + 35, 28);
    highlight(f, pin);
    highlight(f, close);
    if native {
        let auto = input["autoHide"] == true;
        f.s.icon(icon(pin), "pin", if auto { f.muted } else { f.accent });
        f.hit(
            pin,
            "pin",
            if auto {
                f.lang("Keep visible", "固定显示", "常に表示", "항상 표시")
            } else {
                f.lang(
                    "Auto-hide when docked",
                    "贴边自动隐藏",
                    "画面端で自動的に隠す",
                    "화면 가장자리에서 자동으로 숨기기",
                )
            },
        );
    } else {
        f.s.icon(
            icon(pin),
            if horizontal { "down" } else { "right" },
            f.muted,
        );
        f.hit(
            pin,
            "rotate",
            f.lang("Rotate", "切换方向", "向きを切り替える", "방향 전환"),
        );
    }
    f.s.icon(icon(close), "close", f.muted);
    f.hit(
        close,
        "close",
        f.lang(
            "Close floating bar",
            "关闭悬浮条",
            "フローティングバーを閉じる",
            "플로팅 바 닫기",
        ),
    );
}

// Only adjacent complementary fields can share a column. Never reorder the
// selection: moving a field away from its partner must unstack the pair.
fn paired(a: &str, b: &str) -> bool {
    matches!(
        (a, b),
        ("download", "upload")
            | ("upload", "download")
            | ("diskRead", "diskWrite")
            | ("diskWrite", "diskRead")
            | ("leftFan", "rightFan")
            | ("rightFan", "leftFan")
            | ("powerWatts", "cpuTemperature")
            | ("cpuTemperature", "powerWatts")
    )
}

fn inline<'a>(out: &'a mut String, field: &Value, key: &str, stacked: bool) -> &'a str {
    let mut value = string(&field[key]);
    let title = string(&field["title"]);
    out.clear();
    match string(&field["id"]) {
        "powerWatts" if stacked && value == "—" => value = "— W",
        "cpuTemperature" if stacked && value == "—" => value = "— °C",
        "powerWatts" | "cpuTemperature" if stacked => {}
        "leftFan" if stacked => out.push_str("L "),
        "rightFan" if stacked => out.push_str("R "),
        "download" | "upload" => out.push_str(title),
        _ => {
            out.push_str(title);
            out.push(' ');
        }
    }
    out.push_str(value);
    out
}

/// Return the measured width for the native item and settings preview.
/// The reserve string keeps columns steady across 0%, 9%, 10% and 100%.
pub(super) fn status(f: &mut Frame<'_>, fields: &Value, x: i32, y: i32, ink: u32) -> i32 {
    let fields = list(fields);
    let mut buf = std::mem::take(&mut f.scratch.text);
    let mut remaining = fields;
    let mut left = x;
    while let Some((field, rest)) = remaining.split_first() {
        if left > x {
            left += 6;
        }
        remaining = rest;
        let other = rest
            .first()
            .filter(|b| paired(string(&field["id"]), string(&b["id"])));
        let mut width = 0;
        if let Some(other) = other {
            remaining = &rest[1..];
            for (index, half) in [field, other].into_iter().enumerate() {
                let reserve =
                    f.s.measure(inline(&mut buf, half, "reserve", true), 10, "mono");
                let text = inline(&mut buf, half, "value", true);
                let w = f.s.measure(text, 10, "mono").max(reserve) + 1;
                f.text([left, y + index as i32 * 10, w, 10], text, 10, ink, "mono");
                width = width.max(w);
            }
        } else if fields.len() == 1
            || matches!(
                string(&field["id"]),
                "download" | "upload" | "diskRead" | "diskWrite"
            )
        {
            let reserve =
                f.s.measure(inline(&mut buf, field, "reserve", false), 12, "bold");
            let text = inline(&mut buf, field, "value", false);
            width = f.s.measure(text, 12, "bold").max(reserve) + 1;
            f.text([left, y, width, 20], text, 12, ink, "bold");
        } else {
            let title = string(&field["title"]);
            let value = string(&field["value"]);
            let reserve = string(&field["reserve"]);
            width =
                f.s.measure(title, 9, "")
                    .max(f.s.measure(value, 10, "mono bold"))
                    .max(f.s.measure(reserve, 10, "mono bold"))
                    + 1;
            f.text([left, y, width, 10], title, 9, ink, "center");
            f.text(
                [left, y + 10, width, 10],
                value,
                10,
                ink,
                "mono bold center",
            );
        }
        left += width;
    }
    f.scratch.text = buf;
    left - x
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn custom_bar_preserves_order_and_full_labels_on_each_axis() {
        let fields = [
            ("upload", "上传", "9.8M", "9.80 MB/s", None),
            ("gpuPercent", "GPU", "100%", "100.0%", Some(100)),
            ("diskUsed", "磁盘", "512GB", "512 GB", Some(51)),
            ("cpuPercent", "CPU", "12%", "12.3%", Some(12)),
            ("batteryPercent", "电池", "—", "—", None),
            ("memoryPercent", "内存", "81%", "81.0%", Some(81)),
            ("rightFan", "右风扇", "1200", "1200 rpm", None),
            ("leftFan", "左风扇", "1200", "1200 rpm", None),
            ("diskWrite", "写入", "99K", "99 KB/s", None),
            ("diskRead", "读取", "99K", "99 KB/s", None),
            ("download", "下载", "9.8M", "9.80 MB/s", None),
            ("cpuTemperature", "CPU 温度", "82°C", "82 °C", None),
            ("recentIssues", "近一小时异常", "0", "0", None),
            ("powerWatts", "系统功耗", "30.9 W", "30.9 W", None),
        ];
        let mut ui = Ui::default();
        for group in fields.chunks(6) {
            let values = group.iter().map(|(id, name, value, detail, percent)| {
                json!({"id":id,"name":name,"value":value,"detail":detail,"percent":percent})
            }).collect::<Vec<_>>();
            let count = values.len();
            for scale in 1..=2 {
                for page in ["bar", "narrow"] {
                    let bounds = crate::layout::floating_bar(page == "bar", count);
                    let input = json!({"page":page,"native":true,"zh":true,"dark":scale==2,
                        "barReadings":"custom","barFields":values});
                    assert!(ui.render(&input, bounds.width, bounds.height, scale, 0));
                    assert_eq!(ui.hits().len(), count + 3);
                    assert_eq!(ui.hits()[0].action, "drag");
                    assert_eq!(ui.hits()[count + 1].action, "pin");
                    assert_eq!(ui.hits()[count + 2].action, "close");
                    for (i, (id, name, value, detail, _)) in group.iter().enumerate() {
                        let hit = &ui.hits()[1 + i];
                        let rect = if page == "bar" {
                            [30 + 80 * i as i32, 4, 80, 46]
                        } else {
                            [4, 30 + 56 * i as i32, 52, 56]
                        };
                        assert_eq!(hit.rect, rect);
                        assert_eq!(hit.label, format!("{name} {detail}"));
                        assert_eq!(ui.readouts()[i].label, *value);
                        let [x, y, w, h] = rect;
                        assert_eq!(
                            ui.event("click", x + w / 2, y + h / 2, "", 0),
                            format!("barMetric:{id}")
                        );
                    }
                }
            }
        }
    }

    #[test]
    fn custom_bar_marks_distinguish_equal_values_without_color() {
        let mut ui = Ui::default();
        for scale in 1..=2 {
            let mut mask = |id: &str, percent: Option<i32>| {
                let input = json!({"page":"bar","native":true,"barReadings":"custom",
                    "barFields":[{"id":id,"value":"0","percent":percent}]});
                assert!(ui.render(&input, 178, 54, scale, 0));
                ui.pixels()
                    .chunks_exact(4)
                    .map(|p| p[3])
                    .collect::<Vec<_>>()
            };
            for (a, b) in [
                ("upload", "download"),
                ("diskRead", "diskWrite"),
                ("leftFan", "rightFan"),
            ] {
                assert!(mask(a, None) != mask(b, None), "{a} and {b}");
            }
            assert!(mask("batteryPercent", None) != mask("batteryPercent", Some(0)));
            assert!(mask("batteryPercent", Some(0)) != mask("batteryPercent", Some(100)));
        }
    }

    #[test]
    fn floating_presets_and_edge_controls_ignore_custom_fields() {
        let mut ui = Ui::default();
        let mut data = json!({"page":"bar","native":true,"barReadings":"resources",
            "barFields":[{"id":"diskRead","value":"99K"}]});
        assert!(ui.render(&data, 338, 54, 1, 0));
        assert_eq!(ui.hits()[2].action, "metric:memory");
        assert_eq!(ui.hits()[3].action, "metric:network");
        data["native"] = false.into();
        assert!(ui.render(&data, 338, 54, 1, 1));
        assert_eq!(ui.hits()[1].action, "page:quick");
        assert_eq!(ui.hits()[4].action, "rotate");
        data["barReadings"] = "custom".into();
        assert!(ui.render(&data, 178, 54, 1, 2));
        assert_eq!(ui.hits()[1].action, "barMetric:diskRead");
        assert_eq!(ui.hits()[2].action, "rotate");
        data["native"] = true.into();
        data["tucked"] = true.into();
        assert!(ui.render(&data, 62, 8, 1, 2));
        assert_eq!(ui.hits().len(), 1);
        assert_eq!(ui.hits()[0].action, "reveal");
    }

    #[test]
    fn full_menu_and_status_fit_both_scales() {
        let ids = [
            "cpuPercent",
            "memoryPercent",
            "gpuPercent",
            "powerWatts",
            "batteryPercent",
            "download",
            "upload",
            "diskRead",
            "diskWrite",
            "diskUsed",
            "cpuTemperature",
            "leftFan",
            "rightFan",
            "recentIssues",
        ];
        let mut ui = Ui::default();
        for (language, title) in [
            ("en", "Anomalies in the last hour"),
            ("zh", "近一小时异常"),
            ("ja", "過去 1 時間の異常"),
            ("ko", "최근 1시간 동안의 이상 현상"),
        ] {
            let fields = ids
                .iter()
                .map(|id| {
                    json!({
                        "id":id, "name":title, "title":"CPU", "value":"100%", "reserve":"100%"
                    })
                })
                .collect::<Vec<_>>();
            for scale in 1..=2 {
                let menu = json!({"page":"quick","native":true,"language":language,"dark":scale==1,
                    "quick":"metrics","choices":fields,"order":ids});
                assert!(ui.render(&menu, 336, 492, scale, 0));
                for id in ids {
                    let cmd = format!("toggle:{id}");
                    let hit = ui.hits().iter().find(|hit| hit.action == cmd).unwrap();
                    let [x, y, w, h] = hit.rect;
                    assert!(x >= 0 && y >= 48 && x + w <= 336 && y + h <= 492 - 55);
                    assert_eq!(ui.event("click", x + w / 2, y + h / 2, "", 0), cmd);
                }
                // The host can start at the last known width even on a switch
                // from a single CPU field to all fourteen fields.
                let status = json!({"page":"status","status":fields});
                assert!(ui.render(&status, 48, 20, scale, 1));
                let width = ui.status_width;
                assert!(width > 48);
                assert!(ui.render(&status, width, 20, scale, 2));
                assert_eq!(width, ui.status_width);
                assert_eq!(ui.pixels().len(), (width * 20 * scale * scale * 4) as usize);
            }
        }
    }
}
