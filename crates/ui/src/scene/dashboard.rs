use super::*;
use std::cmp::Ordering;

pub(super) fn draw(f: &mut Frame<'_>, v: &Value, l: &Layout) {
    let [x, y, w, h] = l.activity.bounds();
    let seconds = DASHBOARD_SECONDS;
    f.text(
        [x, y, w, 32],
        f.lang("System activity", "系统活动", "システム状況", "시스템 활동"),
        16,
        f.ink,
        "bold",
    );
    let power = v["powerLabel"].as_str().unwrap_or(f.lang(
        "System power",
        "系统功耗",
        "消費電力",
        "시스템 전력",
    ));
    let dx = if w >= 550 {
        116
    } else {
        // Leave room for longer translated host labels such as CPUパッケージ.
        (f.s.measure(power, 12, "bold") + 26).clamp(103, 116)
    };
    let rh = (h - 54) / 3;
    let rows = [
        ("cpu", "CPU", f.accent),
        ("gpu", "GPU", f.blue),
        ("power", power, f.amber),
    ];
    let cursor =
        f.st.mouse
            .filter(|&(a, b)| contains([x + dx, y + 40, w - dx, rh * 3], a, b));
    let mut readout = std::mem::take(&mut f.scratch.text);
    for (i, (key, title, tint)) in rows.into_iter().enumerate() {
        let top = y + 40 + rh * i as i32;
        let r = [x + dx, top, w - dx, rh - 10];
        let data = list(&v["lines"][key]);
        let maximum = if i == 2 {
            data.iter()
                .filter_map(|p| p[4].as_f64().or_else(|| p[1].as_f64()))
                .fold(1., f64::max)
                * 1.08
        } else {
            100.
        };
        f.plot(r, data, (seconds as f64, 0.), maximum, tint, false);
        let val = if let Some((mx, _)) = cursor {
            f.s.fill([mx, top, 1, r[3]], 0, f.ink, 75);
            nearest(
                data,
                (seconds as f64 * (1. - (mx - r[0]) as f64 / r[2] as f64), 0.),
                v["gap"].as_f64().unwrap_or(1.6) * 0.5,
            )
        } else {
            v[key].as_f64()
        };
        readout.clear();
        if let Some(n) = val {
            write!(readout, "{n:.1}").unwrap();
        } else {
            readout.push('—');
        }
        let mid = top + r[3] / 2;
        f.s.icon([x, mid - 24, 15, 15], key, tint);
        f.text([x + 21, mid - 29, dx - 22, 24], title, 12, tint, "bold");
        let size = if readout.len() > 5 { 21 } else { 26 };
        f.text([x, mid - 5, dx - 12, 34], &readout, size, f.ink, "bold");
        if val.is_some() {
            let offset = f.s.measure(&readout, size, "bold");
            f.text(
                [x + offset + 3, mid + 5, 18, 20],
                if i == 2 { "W" } else { "%" },
                13,
                f.muted,
                "",
            );
        }
        let target = [x, top, dx, r[3]];
        if i == 0 && v["summary"].is_array() {
            f.hit(target, "overlay:cpu", title)
        } else if let Some(n) = v["activityMetrics"][i].as_u64() {
            readout.clear();
            write!(readout, "metric:{n}").unwrap();
            f.hit(target, &readout, title)
        }
    }
    f.scratch.text = readout;
    f.axis(
        [x + dx, y + h - 19, w - dx, 21],
        v["clock"].as_i64().unwrap_or(0),
        seconds as i64,
    );
    resources(f, v, l.resources.bounds());
    table(f, v, l.processes.bounds(), l.resources.width);
    if matches!(f.st.overlay.as_str(), "cpu" | "sensors") {
        let cpu = f.st.overlay == "cpu";
        let data = list(&v[if cpu { "summary" } else { "sensors" }]);
        let rows = if cpu {
            data.len()
        } else {
            data.len().div_ceil(2)
        } as i32;
        let width = if cpu { 400 } else { 670 };
        let [x, y, w, _] = f.dialog(
            width,
            rows * 32 + 110,
            if cpu {
                f.lang("CPU summary", "CPU 概览", "CPU の概要", "CPU 요약")
            } else {
                f.lang(
                    "Sensor details",
                    "传感器详情",
                    "センサーの詳細",
                    "센서 세부 정보",
                )
            },
        );
        let col = if cpu { w } else { w / 2 - 8 };
        for (i, row) in data.iter().enumerate() {
            let x = x + (i as i32 / rows) * (col + 16);
            let y = y + (i as i32 % rows) * 32;
            f.text([x, y, col - 115, 32], string(&row[0]), 13, f.muted, "");
            f.text(
                [x + col - 116, y, 116, 32],
                string(&row[1]),
                13,
                f.ink,
                "right bold",
            );
        }
        f.text(
            [x, y + rows * 32 + 4, w, 22],
            string(&v[if cpu { "cpuNote" } else { "sensorNote" }]),
            11,
            f.muted,
            "",
        );
    }
}

pub(super) fn nearest(data: &[Value], (age, offset): (f64, f64), tolerance: f64) -> Option<f64> {
    data.iter()
        .filter_map(|p| Some(((p[0].as_f64()? - offset - age).abs(), p[1].as_f64()?)))
        .min_by(|a, b| a.0.total_cmp(&b.0))
        .filter(|p| p.0 <= tolerance)
        .map(|p| p.1)
}

fn resources(f: &mut Frame<'_>, v: &Value, [x, y, w, h]: Rect) {
    f.text(
        [x, y, w - 98, 32],
        f.lang("Resources", "资源概览", "リソース", "리소스"),
        16,
        f.ink,
        "bold",
    );
    let title = f.lang("View history", "查看历史", "履歴を見る", "기록 보기");
    f.text([x + w - 102, y, 86, 32], title, 12, f.muted, "right");
    f.s.icon([x + w - 11, y + 10, 11, 12], "right", f.muted);
    f.hit([x + w - 105, y, 105, 32], "page:history", title);
    let rows = list(&v["resources"]);
    // Memory and disk share a group. Leave a larger break before the
    // compact readings and distribute spare height across all the gaps.
    const ROW: i32 = 26;
    const METER: i32 = ROW + 3 + 10;
    let spacing = |icon: &str| match icon {
        "memory" => (8, METER),
        "disk" => (18, METER),
        "network" => (32, ROW),
        _ => (8, ROW),
    };
    let needed = rows
        .iter()
        .map(|row| {
            let (gap, height) = spacing(string(&row["icon"]));
            gap + height
        })
        .sum::<i32>();
    let extra = (h - 32 - needed).max(0) / (rows.len() as i32 + 1);
    let mut top = y + 32;
    for row in rows {
        let icon = string(&row["icon"]);
        let (gap, height) = spacing(icon);
        top += extra + gap;
        let r = [x, top, w, height];
        let name = string(&row["name"]);
        let value = string(&row["value"]);
        if row["highlight"] == true {
            f.s.fill([x - 5, top - 3, w + 10, height + 6], 8, f.accent, 26)
        }
        f.s.icon([x, top + 6, 15, 15], icon, f.muted);
        let text_width = f.s.measure(name, 12, "") + 1;
        f.text([x + 22, top, text_width, ROW], name, 12, f.ink, "");
        let label_width = 22 + text_width + 8;
        let value_rect = [x + label_width, top, w - label_width, ROW];
        if let (Some(d), Some(u)) = (row["down"].as_str(), row["up"].as_str()) {
            // The arrow, gap and rounding of each run matter on narrow windows.
            let size = (11..=13)
                .rev()
                .find(|&size| {
                    f.s.measure(d, size, "bold") + f.s.measure(u, size, "bold") + 10
                        <= value_rect[2]
                })
                .unwrap_or(10);
            let up = f.s.measure(u, size, "bold") + 2;
            f.text([x + w - up, top, up, ROW], u, size, f.blue, "bold right");
            f.text(
                [x + label_width, top, w - label_width - up - 7, ROW],
                d,
                size,
                f.accent,
                "bold right",
            );
        } else {
            let size = if f.s.measure(value, 13, "bold") > value_rect[2] {
                11
            } else {
                13
            };
            if height == METER {
                f.capacity_text(value_rect, value, size);
            } else {
                f.text(value_rect, value, size, f.ink, "bold right");
            }
        }
        if height == METER {
            let ratio = row["ratio"].as_f64();
            let bar = [x, top + ROW + 3, w, 10];
            let pixels = scratch_pixels(
                &mut f.scratch.pixels,
                (w * 10 * 4 * f.scale * f.scale) as usize,
            );
            let cap = crate::capacity::Capacity {
                ratio,
                segments: 40,
                tint: if icon == "disk" { f.blue } else { f.accent },
                track: f.track,
            };
            if cap
                .draw(
                    pixels,
                    (w * f.scale) as u32,
                    (10 * f.scale) as u32,
                    f.scale as u32,
                )
                .is_some()
            {
                f.s.blit(bar, pixels)
            }
        }
        if icon == "temp" && v["sensors"].is_array() {
            f.hit(r, "overlay:sensors", name)
        } else if let Some(n) = row["metric"].as_u64() {
            f.hit(r, &format!("metric:{n}"), name)
        }
        top += height;
    }
}

fn table(f: &mut Frame<'_>, v: &Value, [x, y, w, h]: Rect, search_width: i32) {
    let disk = v["diskTable"] == true;
    let title = f.lang(
        "Active processes",
        "活跃进程",
        "実行中のプロセス",
        "활성 프로세스",
    );
    let title_width = f.s.measure(title, 16, "bold");
    f.text([x, y, title_width, 32], title, 16, f.ink, "bold");
    if v["native"] == true {
        f.segments(
            [x + title_width + 13, y, 153, 32],
            &[
                (f.lang("Overview", "概览", "概要", "개요"), "table:overview"),
                (f.lang("Disk", "磁盘", "ディスク", "디스크"), "table:disk"),
            ],
            if disk { "table:disk" } else { "table:overview" },
        );
    }
    let sx = x + w - search_width;
    let r = [sx, y, search_width, 32];
    if f.st.search {
        f.s.fill([sx - 2, y - 2, search_width + 4, 36], 10, f.accent, 150)
    }
    f.s.fill(r, 8, f.track, 255);
    f.s.icon([sx + 10, y + 9, 14, 14], "search", f.muted);
    f.hit(
        r,
        "search",
        f.lang(
            "Search processes",
            "搜索进程",
            "プロセスを検索",
            "프로세스 검색",
        ),
    );
    let (before, after) = f.st.query.split_at(f.st.caret);
    let mut buf = std::mem::take(&mut f.scratch.text);
    buf.clear();
    buf.push_str(before);
    buf.push_str(&f.st.marked);
    buf.push_str(after);
    let query = buf.as_str();
    let empty = query.is_empty();
    let shown = if empty {
        f.lang(
            "Search by name or PID",
            "搜索进程名称或 PID",
            "プロセス名または PID で検索",
            "프로세스 이름 또는 PID로 검색",
        )
    } else {
        query
    };
    let mut first = 0;
    let caret = f.st.caret + f.st.marked.len();
    let mut len = f.s.measure(&query[..caret], 12, "");
    while len > search_width - 60 && first < caret {
        let c = query[first..].chars().next().unwrap();
        first += c.len_utf8();
        len -= f.s.measure(c.encode_utf8(&mut [0; 4]), 12, "");
    }
    let shown = &shown[first..];
    if f.st.select_all {
        f.s.fill([sx + 31, y + 6, search_width - 60, 20], 2, f.accent, 64)
    }
    f.text(
        [sx + 32, y, search_width - 58, 32],
        shown,
        12,
        if empty { f.muted } else { f.ink },
        "",
    );
    if f.st.search && !f.st.select_all {
        f.s.fill([sx + 32 + len, y + 8, 1, 16], 0, f.accent, 255)
    }
    if !empty {
        f.s.icon([x + w - 21, y + 10, 12, 12], "close", f.muted);
        f.hit(
            [x + w - 26, y, 26, 32],
            "clear",
            f.lang("Clear", "清除", "クリア", "지우기"),
        )
    }
    let name = (
        "name",
        f.lang("Process name", "进程名称", "プロセス名", "프로세스 이름"),
        0,
    );
    let pid = ("pid", "PID", 70);
    let cpu = ("cpu", "CPU", 88);
    let memory = ("bytes", f.lang("Memory", "内存", "メモリ", "메모리"), 107);
    let threads = (
        "threads",
        f.lang("Threads", "线程", "スレッド", "스레드"),
        75,
    );
    let cols: &mut [_] = if disk {
        &mut [
            name,
            pid,
            (
                "read",
                f.lang("Bytes read", "读取总量", "読み込み量", "읽은 바이트"),
                119,
            ),
            (
                "written",
                f.lang("Bytes written", "写入总量", "書き込み量", "쓴 바이트"),
                119,
            ),
            (
                "readRate",
                f.lang("Read rate", "读取速率", "読み込み速度", "읽기 속도"),
                115,
            ),
            (
                "writeRate",
                f.lang("Write rate", "写入速率", "書き込み速度", "쓰기 속도"),
                115,
            ),
        ]
    } else if v["native"] == true {
        &mut [
            name,
            pid,
            cpu,
            ("gpu", "GPU", 79),
            (
                "energy",
                f.lang("Energy impact", "能耗影响", "エネルギー影響", "에너지 영향"),
                115,
            ),
            memory,
            threads,
        ]
    } else {
        &mut [name, pid, cpu, memory, threads]
    };
    cols[0].2 = w - cols.iter().map(|p| p.2).sum::<i32>();
    if f.st.sort.is_empty() {
        f.st.sort = if disk { "written" } else { "cpu" }.into();
        f.st.ascending = false
    }
    let mut cx = x;
    for &(key, title, width) in cols.iter() {
        let active = f.st.sort == key;
        let label = if active {
            title.clone_into(&mut buf);
            buf.push_str(if f.st.ascending { " ↑" } else { " ↓" });
            &buf
        } else {
            title
        };
        let r = [cx, y + 36, width, 28];
        f.text(
            r,
            label,
            11,
            if active { f.ink } else { f.muted },
            if key == "name" { "bold" } else { "bold right" },
        );
        buf.clear();
        buf.push_str("sort:");
        buf.push_str(key);
        f.hit(r, &buf, title);
        cx += width;
    }
    let filter = f.st.query.to_lowercase();
    let processes = list(&v["processes"]);
    let mut rows = std::mem::take(&mut f.scratch.rows);
    rows.clear();
    rows.extend(0..processes.len());
    if !filter.is_empty() {
        let pid = filter.bytes().all(|c| c.is_ascii_digit());
        rows.retain(|&i| {
            let p = &processes[i];
            let name = string(&p["name"]);
            let matches = if name.is_ascii() {
                name.as_bytes()
                    .windows(filter.len())
                    .any(|s| s.eq_ignore_ascii_case(filter.as_bytes()))
            } else {
                name.to_lowercase().contains(&filter)
            };
            if matches || (!pid && p["pid"].is_u64()) {
                return matches;
            }
            buf.clear();
            write!(buf, "{}", p["pid"]).unwrap();
            buf.contains(&filter)
        });
    }
    let count = ((h - 60) / 35).max(1) as usize;
    f.st.limit = rows.len().saturating_sub(count);
    f.st.offset = f.st.offset.min(f.st.limit);
    if rows.is_empty() {
        f.text(
            [x, y + 65, w, 35],
            if filter.is_empty() {
                f.lang("No data", "暂无数据", "データなし", "데이터 없음")
            } else {
                f.lang(
                    "No matching processes",
                    "没有匹配的进程",
                    "一致するプロセスはありません",
                    "일치하는 프로세스가 없습니다",
                )
            },
            13,
            f.muted,
            "center",
        )
    }
    if rows.len() > count {
        let bh = h - 63;
        let thumb = (bh * count as i32 / rows.len() as i32).max(10);
        f.s.fill([x + w + 9, y + 63, 3, bh], 1, f.track, 255);
        f.s.fill(
            [
                x + w + 9,
                y + 63 + (bh - thumb) * f.st.offset as i32 / f.st.limit as i32,
                3,
                thumb,
            ],
            1,
            f.muted,
            132,
        )
    }
    let key = f.st.sort.as_str();
    let compare = |&a: &usize, &b: &usize| {
        let (a, b) = (&processes[a], &processes[b]);
        let order = if key == "name" {
            string(&a[key]).cmp(string(&b[key]))
        } else {
            match (a[key].as_f64(), b[key].as_f64()) {
                (Some(a), Some(b)) => a.total_cmp(&b),
                (None, Some(_)) => return Ordering::Greater,
                (Some(_), None) => return Ordering::Less,
                _ => Ordering::Equal,
            }
        };
        (if f.st.ascending {
            order
        } else {
            order.reverse()
        })
        .then_with(|| a["pid"].as_u64().cmp(&b["pid"].as_u64()))
    };
    let visible = sorted_window(&mut rows, f.st.offset, count, compare);
    for (i, &index) in visible.iter().enumerate() {
        let row = &processes[index];
        let top = y + 63 + i as i32 * 35;
        if f.hover([x, top, w, 35]) {
            f.s.fill([x - 4, top, w + 8, 35], 5, f.ink, 14)
        }
        let mut left = x + cols[0].2;
        f.s.icon([x, top + 10, 15, 15], "window", f.muted);
        f.text(
            [x + 25, top, cols[0].2 - 28, 35],
            string(&row["name"]),
            13,
            f.ink,
            "",
        );
        for &(key, _, width) in &cols[1..] {
            let active = key == f.st.sort;
            let label = cell(&mut buf, row, key);
            f.text(
                [left + 3, top, width - 3, 35],
                label,
                12,
                if !active && matches!(key, "pid" | "threads") {
                    f.muted
                } else {
                    f.ink
                },
                if active {
                    "bold mono right"
                } else {
                    "mono right"
                },
            );
            left += width;
        }
    }
    f.scratch.text = buf;
    f.scratch.rows = rows;
}

/// Partition around the viewport before sorting. The scroll thumb and limit
/// still use the full filtered row count. PID breaks ties in the comparator.
fn sorted_window<T>(
    rows: &mut [T],
    offset: usize,
    count: usize,
    compare: impl Fn(&T, &T) -> Ordering,
) -> &mut [T] {
    let rows = if offset > 0 {
        rows.select_nth_unstable_by(offset - 1, &compare).2
    } else {
        rows
    };
    let visible = if count < rows.len() {
        rows.select_nth_unstable_by(count, &compare).0
    } else {
        rows
    };
    visible.sort_unstable_by(compare);
    visible
}

// Borrow host labels where available. Format only visible values. Memory
// uses binary units and disk uses decimal units.
fn cell<'a>(buf: &'a mut String, row: &'a Value, key: &str) -> &'a str {
    buf.clear();
    if matches!(key, "pid" | "threads") {
        let Some(n) = row[key].as_i64() else {
            return "—";
        };
        write!(buf, "{n}").unwrap();
        return buf;
    }
    let display = match key {
        "bytes" => row["memory"].as_str(),
        "cpu" | "gpu" | "energy" => None,
        _ => row["display"][key].as_str(),
    };
    if let Some(text) = display {
        return text;
    }
    let Some(mut n) = row[key].as_f64() else {
        return "—";
    };
    if matches!(key, "cpu" | "gpu" | "energy") {
        write!(buf, "{n:.1}").unwrap();
        if key != "energy" {
            buf.push('%');
        }
        return buf;
    }
    let disk = key != "bytes";
    let rate = key.ends_with("Rate");
    let mut unit = "B";
    let divisor = if disk { 1000. } else { 1024. };
    for next in ["KB", "MB", "GB", "TB", "PB"] {
        // Promote rounded disk totals at the same precision used for display.
        let threshold = if disk && !rate {
            match unit {
                "KB" => 999.5,
                "MB" => 999.95,
                "GB" | "TB" => 999.995,
                _ => divisor,
            }
        } else {
            divisor
        };
        if n < threshold {
            break;
        }
        n /= divisor;
        unit = next;
    }
    let precision = if disk && !rate {
        match unit {
            "B" | "KB" => 0,
            "MB" => 1,
            _ => 2,
        }
    } else if n < 10. {
        2
    } else if n < 100. {
        1
    } else {
        0
    };
    write!(
        buf,
        "{n:.precision$} {unit}{}",
        if rate { "/s" } else { "" }
    )
    .unwrap();
    buf
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn localized_navigation_and_host_power_label_fit_a_compact_window() {
        let mut ui = Ui::default();
        for (language, dashboard, power) in [
            ("ja", "ダッシュボード", "CPUパッケージ"),
            ("ko", "대시보드", "CPU 패키지"),
        ] {
            let input =
                serde_json::json!({"page":"overview","language":language,"powerLabel":power});
            for scale in [1, 2] {
                assert!(ui.render(&input, 790, 558, scale, 0));
                for (label, size) in [(dashboard, 13), (power, 12)] {
                    let width = ui
                        .readouts()
                        .iter()
                        .find(|r| r.label == label)
                        .unwrap()
                        .rect[2];
                    assert!(ui.s.measure(label, size, "bold") <= width, "{label}");
                }
            }
        }
    }

    #[test]
    fn visible_rows_match_a_full_sort_at_each_scroll_position() {
        for n in [0, 1, 4, 5, 19, 750] {
            let rows: Vec<_> = (0..n).map(|pid| ((pid * 61) % 7, pid)).collect();
            let cmp =
                |a: &(usize, usize), b: &(usize, usize)| b.0.cmp(&a.0).then_with(|| a.1.cmp(&b.1));
            let mut sorted = rows.clone();
            sorted.sort_unstable_by(cmp);
            for start in 0..=rows.len().saturating_sub(4) {
                let mut work = rows.clone();
                let window = sorted_window(&mut work, start, 4, cmp);
                assert_eq!(window, &sorted[start..(start + 4).min(n)]);
            }
        }
    }
}
