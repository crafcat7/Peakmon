use super::*;

fn sidebar(f: &mut Frame<'_>, v: &Value, l: &Layout, selected: usize, fps: bool) -> u32 {
    let names = list(&v["metrics"]);
    let [x, y, w, h] = l.sidebar.bounds();
    let groups = [
        f.lang("System activity", "系统活动", "システム状況", "시스템 활동"),
        f.lang("Memory", "内存", "メモリ", "메모리"),
        f.lang("Storage", "存储", "ストレージ", "저장 공간"),
        f.lang("Network", "网络", "ネットワーク", "네트워크"),
        f.lang(
            "Power & thermal",
            "功耗与散热",
            "電力と温度",
            "전력 및 온도",
        ),
    ];
    // Hosts expose different sets and orders. Retain the source index in every
    // action, including when compact windows omit the group headings.
    let mut entries: Vec<_> = (0..=names.len())
        .map(|i| {
            let key = if i == names.len() {
                "window"
            } else {
                v["metricIcons"][i].as_str().unwrap_or("cpu")
            };
            let group = match key {
                "memory" => 1,
                "disk" => 2,
                "down" | "up" | "network" => 3,
                "power" | "temp" => 4,
                _ => 0,
            };
            (group, i, key)
        })
        .collect();
    entries.sort_by_key(|e| e.0);
    let sections = entries.chunk_by(|a, b| a.0 == b.0).count() as i32;
    let count = entries.len() as i32;
    let heading = if h >= count * 26 + sections * 23 {
        23
    } else {
        0
    };
    let row = ((h - sections * heading) / count).clamp(21, 33);
    let mut top = y;
    let mut previous = None;
    let mut tint = f.accent;
    for (group, i, key) in entries {
        if heading > 0 && previous != Some(group) {
            f.text(
                [x + 8, top, w - 12, heading],
                groups[group],
                11,
                f.muted,
                "bold",
            );
            top += heading;
            previous = Some(group);
        }
        let is_fps = i == names.len();
        let title = if is_fps {
            f.lang(
                "Desktop FPS",
                "桌面帧率",
                "デスクトップ FPS",
                "데스크탑 FPS",
            )
        } else {
            string(&names[i])
        };
        let active = if fps {
            is_fps
        } else {
            !is_fps && i == selected
        };
        let r = [x, top, w, row - 2];
        let c = match key {
            "gpu" | "up" | "disk" => f.blue,
            "power" | "temp" => f.amber,
            _ => f.accent,
        };
        if active {
            tint = c;
            f.s.fill(r, 8, c, if f.dark { 46 } else { 28 })
        } else if f.hover(r) {
            f.s.fill(r, 8, f.ink, 11)
        }
        f.s.icon(
            [x + 9, top + (row - 16) / 2, 14, 14],
            key,
            if active { c } else { f.muted },
        );
        f.text(
            [x + 31, top, w - 34, row - 2],
            title,
            12,
            if active { f.ink } else { f.muted },
            if active { "bold" } else { "" },
        );
        if is_fps && v["recording"] == true {
            f.s.fill([x + w - 12, top + row / 2 - 3, 6, 6], 3, f.amber, 255)
        }
        f.hit(
            r,
            &if is_fps {
                "page:fps".into()
            } else {
                format!("metric:{i}")
            },
            title,
        );
        top += row;
    }
    tint
}

pub(super) fn draw(f: &mut Frame<'_>, v: &Value, l: &Layout) {
    let fps = v["page"] == "fps";
    let selected = v["metric"].as_u64().unwrap_or(0) as usize;
    let tint = sidebar(f, v, l, selected, fps);
    let [x, y, w, h] = l.detail.bounds();
    let hours = v["hours"].as_i64().unwrap_or(1);
    let title = if fps {
        f.lang(
            "Desktop presentation",
            "桌面帧率",
            "デスクトップのフレームレート",
            "데스크탑 프레임률",
        )
    } else {
        v["metrics"][selected].as_str().unwrap_or("CPU")
    };
    f.text([x, y, w - 204, 32], title, 19, f.ink, "bold");
    if fps {
        if v["fpsSupported"] != false {
            f.button(
                [x + w - 191, y, 191, 32],
                if v["recording"] == true {
                    f.lang("Stop recording", "停止记录", "記録を停止", "기록 중단")
                } else {
                    f.lang(
                        "Observe for 60 seconds",
                        "观察 60 秒",
                        "60 秒間計測",
                        "60초간 측정",
                    )
                },
                "observe",
                true,
            )
        }
    } else {
        f.segments(
            [x + w - 191, y, 191, 32],
            &[
                (f.lang("1 hr", "1 小时", "1 時間", "1시간"), "hours:1"),
                (f.lang("6 hr", "6 小时", "6 時間", "6시간"), "hours:6"),
                (f.lang("24 hr", "24 小时", "24 時間", "24시간"), "hours:24"),
            ],
            &format!("hours:{hours}"),
        );
    }
    let data = list(&v[if fps { "fps" } else { "history" }]);
    let unit = if fps { " FPS" } else { string(&v["unit"]) };
    let step = !fps && v["stepped"] == true;
    let mut count = 0.;
    let mut sum = 0.;
    let mut low = f64::INFINITY;
    let mut max = 0f64;
    for p in data {
        let value = p[1].as_f64();
        max = max.max(p[4].as_f64().or(value).unwrap_or_default());
        if let Some(n) = value {
            count += 1.;
            sum += n;
            low = low.min(p[3].as_f64().unwrap_or(n));
        }
    }
    let maximum = if step {
        2.
    } else if unit.trim() == "%" {
        100.
    } else if fps {
        60f64.max((max / 30.).ceil() * 30.)
    } else {
        (max * 1.08).ceil().max(1.)
    };
    let values = [
        data.last().and_then(|p| p[1].as_f64()).unwrap_or(0.),
        sum / count,
        low,
        max,
    ];
    let titles = [
        f.lang("Latest", "最新值", "最新値", "최신 값"),
        f.lang("Average", "平均值", "平均値", "평균"),
        f.lang("Minimum", "最低值", "最小値", "최솟값"),
        f.lang("Peak", "峰值", "最大値", "최댓값"),
    ];
    // Size all figures together so switching units keeps a single baseline.
    let indices: &[usize] = if step { &[0, 2, 3] } else { &[0, 1, 2, 3] };
    let stride = (w + 18) / indices.len() as i32;
    let col_width = stride - 18;
    let formatted = [0, 1, 2, 3].map(|i| {
        let n = values[i];
        if count == 0. {
            "—".into()
        } else if let Some(s) = v["stats"][i].as_str() {
            s.into()
        } else {
            format!("{n:.1}{unit}")
        }
    });
    let size = [22, 18, 16]
        .into_iter()
        .find(|&size| {
            indices
                .iter()
                .all(|&i| f.s.measure(&formatted[i], size, "bold") <= col_width)
        })
        .unwrap_or(14);
    for (column, &i) in indices.iter().enumerate() {
        let pos = x + column as i32 * stride;
        f.text([pos, y + 44, col_width, 21], titles[i], 12, f.muted, "");
        f.text(
            [pos, y + 65, col_width, 36],
            &formatted[i],
            size,
            if i == 0 { tint } else { f.ink },
            "bold",
        );
    }
    let available = if fps { 60. } else { (hours * 3600) as f64 };
    let end = v["clock"].as_i64().unwrap_or_default();
    let newest = data.last().and_then(|p| p[0].as_f64()).unwrap_or(0.);
    let oldest = data.first().and_then(|p| p[0].as_f64()).unwrap_or(0.);
    let fit = !fps && data.len() > 1 && oldest - newest < available * 0.85;
    let seconds = if fit && !f.st.full_range {
        (oldest - newest).max(60.)
    } else {
        available
    };
    let offset = if seconds < available {
        newest.clamp(0., available - seconds)
    } else {
        0.
    };
    let top = y + 133;
    // Give the selected reason and up to five processes space before paging.
    let ph = if fps {
        (h - 229).clamp(115, 350)
    } else {
        let reserve = if f.st.event.is_empty() {
            139
        } else {
            HEADER + ROW + 6 * LINE
        };
        (h - 168 - reserve).clamp(95, 242)
    };
    let r = [x + 68, top, w - 68, ph];
    if fit {
        let label = if f.st.full_range {
            f.lang(
                "Fit samples",
                "适应数据",
                "データに合わせる",
                "데이터에 맞추기",
            )
        } else {
            f.lang("Full range", "完整时段", "全期間を表示", "전체 기간 보기")
        };
        f.text(
            [x + w - 125, top - 28, 125, 23],
            label,
            12,
            f.accent,
            "right bold",
        );
        f.hit([x + w - 125, top - 28, 125, 23], "fit", label);
    }
    for i in 0..3 {
        let val = maximum * (2 - i) as f64 / 2.;
        let label = if step {
            string(&v["levels"][(2 - i) as usize]).into()
        } else if i == 0 {
            format!("{val:.0}{unit}")
        } else {
            val.to_string()
        };
        f.text(
            [x, top + i * (ph - 16) / 2, 61, 16],
            &label,
            10,
            f.muted,
            "right",
        );
    }
    if !fps && !f.st.event.is_empty() {
        if let Some(row) = list(&v["events"]).iter().find(|r| r["id"] == f.st.event) {
            let at = |age: f64| {
                r[0] + ((1. - (age - offset) / seconds).clamp(0., 1.) * r[2] as f64) as i32
            };
            if let Some((a, b)) = row["start"]
                .as_f64()
                .zip(row["end"].as_f64())
                .filter(|&(a, b)| a >= offset && b <= offset + seconds)
            {
                let left = at(a).min(r[0] + r[2] - 2);
                f.s.fill([left, top, (at(b) - left).max(2), ph], 1, f.amber, 38)
            }
        }
    }
    f.plot(r, data, (seconds, offset), maximum, tint, step);
    if data.is_empty() {
        let message = if v["unavailable"] == true && fps {
            f.lang(
                "Frame rate unavailable",
                "帧率采集不可用",
                "フレームレートを取得できません",
                "프레임률을 측정할 수 없습니다",
            )
        } else if fps {
            f.lang(
                "Ready to observe",
                "等待开始观察",
                "計測待ち",
                "측정 대기 중",
            )
        } else if v["loading"] == true {
            f.lang("Loading…", "正在读取…", "読み込み中…", "불러오는 중…")
        } else {
            f.lang(
                "No data in this range",
                "该时段暂无数据",
                "この期間のデータはありません",
                "이 기간에 기록된 데이터가 없습니다",
            )
        };
        f.text(r, message, 13, f.muted, "center");
    }
    if let Some((mx, _)) = f.st.mouse.filter(|(a, b)| contains(r, *a, *b)) {
        f.s.fill([mx, top, 1, ph], 0, f.muted, 165);
        let age = (1. - (mx - r[0]) as f64 / r[2] as f64) * seconds;
        let tolerance = if fps {
            1.5
        } else {
            v["tolerance"].as_f64().unwrap_or(2.)
        };
        let val = dashboard::nearest(data, (age, offset), tolerance).map_or_else(
            || "—".into(),
            |n| {
                if step {
                    string(&v["levels"][n as usize]).to_owned()
                } else {
                    format!("{n:.2}{unit}")
                }
            },
        );
        let t = (end - (age + offset) as i64).rem_euclid(86400);
        let time = if fps {
            format!("{:.1} s", 60. - age)
        } else {
            format!("{:02}:{:02}:{:02}", t / 3600, t / 60 % 60, t % 60)
        };
        f.text(
            [x, top - 27, w - 140, 23],
            &format!("{time}    {val}"),
            12,
            f.ink,
            "mono",
        );
    } else if fps {
        f.text([x, top - 27, w, 23], string(&v["source"]), 12, f.muted, "")
    }
    if fps {
        for i in 0..5 {
            f.text(
                [r[0] + (r[2] - 40) * i / 4, top + ph + 3, 40, 20],
                &format!("{} s", 15 * i),
                11,
                f.muted,
                "center mono",
            )
        }
        f.text(
            [x, top + ph + 38, w, 24],
            f.lang(
                "One display source · Application frame rates are separate.",
                "仅测量单个显示源的呈现帧率，与应用帧率分别统计。",
                "1 台のディスプレイの表示を計測します。アプリのフレームレートは別に集計します。",
                "디스플레이 한 대의 프레임률을 측정합니다. 앱 프레임률은 별도로 집계됩니다.",
            ),
            12,
            f.muted,
            "",
        );
        f.text(
            [x, top + ph + 62, w, 24],
            f.lang(
                "Only the latest observation is kept until you quit Peakmon.",
                "仅保留本次运行中最近一次观察记录。",
                "Peakmon を終了するまで、直近の計測結果のみ保持します。",
                "Peakmon을 종료할 때까지 가장 최근 측정 결과만 보관합니다.",
            ),
            12,
            f.muted,
            "",
        );
    } else {
        f.axis(
            [r[0], top + ph + 4, r[2], 20],
            end - offset as i64,
            seconds as i64,
        );
        events(f, v, [x, top + ph + 35, w, h - ph - 168], selected)
    }
}

const HEADER: i32 = 43;
const ROW: i32 = 29;
const LINE: i32 = 19;

fn events(f: &mut Frame<'_>, v: &Value, [x, y, w, h]: Rect, metric: usize) {
    let events = list(&v["events"]);
    let filtered = f.st.current_only;
    let rows = events.iter().filter(|e| !filtered || e["metric"] == metric);
    let n = if filtered {
        rows.clone().count()
    } else {
        events.len()
    };
    let active = if f.st.event.is_empty() {
        None
    } else {
        rows.clone().enumerate().find(|(i, e)| {
            e["id"]
                .as_str()
                .map_or_else(|| i.to_string() == f.st.event, |id| id == f.st.event)
        })
    };
    let heading = if active.is_some() {
        f.lang(
            "Event details",
            "事件详情",
            "イベントの詳細",
            "이벤트 세부 정보",
        )
    } else {
        f.lang("Anomalies", "异常事件", "異常イベント", "이상 현상")
    };
    f.text([x, y + 7, w - 314, 30], heading, 15, f.ink, "bold");
    let label = if f.st.current_only {
        f.lang("This metric", "当前指标", "この項目", "현재 항목")
    } else {
        f.lang("All metrics", "全部指标", "すべての項目", "모든 항목")
    };
    f.button([x + w - 115, y + 8, 115, 28], label, "filter", false);
    if n == 0 {
        f.text(
            [x, y + 44, w, 26],
            f.lang(
                "No anomalies in this range",
                "该时段无异常事件",
                "この期間に異常はありません",
                "이 기간에 감지된 이상 현상이 없습니다",
            ),
            13,
            f.muted,
            "",
        );
        return;
    }

    // Keep the selected row (and its collapse action) pinned. Route the same
    // scroll commands to detail lines while expanded and event rows otherwise.
    let start = y + HEADER;
    let (count, visible) = if let Some((_, e)) = active {
        (
            string(&e["detail"]).lines().count(),
            ((h - HEADER - ROW) / LINE).max(1) as usize,
        )
    } else {
        (n, ((h - HEADER) / ROW).max(1) as usize)
    };
    f.st.limit = count.saturating_sub(visible);
    f.st.offset = f.st.offset.min(f.st.limit);
    let offset = f.st.offset;
    if f.st.limit > 0 {
        f.text(
            [x + w - 313, y + 8, 112, 28],
            &format!("{}–{} / {count}", offset + 1, offset + visible),
            11,
            f.muted,
            "right mono",
        );
        for (i, dir, label, enabled) in [
            (
                0,
                "up",
                f.lang("Scroll up", "向上滚动", "上にスクロール", "위로 스크롤"),
                offset > 0,
            ),
            (
                1,
                "down",
                f.lang("Scroll down", "向下滚动", "下にスクロール", "아래로 스크롤"),
                offset < f.st.limit,
            ),
        ] {
            let left = x + w - 195 + i * 32;
            let area = [left, y + 8, 30, 28];
            if enabled {
                if f.hover(area) {
                    f.s.fill(area, 6, f.ink, 14);
                }
                f.hit(area, &format!("scroll:{dir}"), label);
            }
            f.s.icon(
                [left + 8, y + 15, 14, 14],
                dir,
                if enabled { f.accent } else { f.line },
            );
        }
    }
    let draw_row = |f: &mut Frame<'_>, i: usize, event: &Value, top: i32, expanded: bool| {
        let id = event["id"]
            .as_str()
            .map_or_else(|| i.to_string(), str::to_owned);
        let name = string(&event["name"]);
        let time = string(&event["time"]);
        let value = string(&event["value"]);
        let rect = [x, top, w, ROW - 1];
        if expanded || f.hover(rect) {
            f.s.fill(rect, 6, f.accent, 19)
        }
        f.text([x + 5, top, 165, 28], time, 11, f.muted, "mono");
        f.text([x + 174, top, w - 319, 28], name, 12, f.ink, "bold");
        f.text([x + w - 142, top, 117, 28], value, 12, f.ink, "right");
        f.s.icon(
            [x + w - 17, top + 8, 12, 12],
            if expanded { "down" } else { "right" },
            f.muted,
        );
        let index = event["metric"].as_u64().unwrap_or(metric as u64);
        let mut label = format!("{time}  {name}  {value}");
        if expanded {
            label.push_str(f.lang(
                " · Collapse details",
                " · 收起详情",
                " · 詳細を閉じる",
                " · 세부 정보 접기",
            ));
            for (line_index, line) in string(&event["detail"])
                .lines()
                .skip(offset)
                .take(visible)
                .enumerate()
            {
                label.push('\n');
                label.push_str(line);
                f.text(
                    [x + 7, top + ROW + line_index as i32 * LINE, w - 14, LINE],
                    line,
                    11,
                    f.muted,
                    "",
                );
            }
        }
        f.hit(rect, &format!("event:{index}:{id}"), &label);
    };
    if let Some((i, event)) = active {
        draw_row(f, i, event, start, true);
    } else {
        for (i, event) in rows.enumerate().skip(offset).take(visible) {
            draw_row(f, i, event, start + (i - offset) as i32 * ROW, false);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn hit<'a>(ui: &'a Ui, action: &str) -> &'a Hit {
        ui.hits().iter().find(|h| h.action == action).unwrap()
    }

    fn click(ui: &mut Ui, action: &str) -> String {
        let [x, y, w, h] = hit(ui, action).rect;
        ui.event("click", x + w / 2, y + h / 2, "", 0)
    }

    #[test]
    fn last_event_and_all_processes_are_reachable_in_a_minimum_window() {
        let mut ui = Ui::default();
        let rows: Vec<_> = (0..9)
            .map(|i| {
                json!({
                    "id": i.to_string(), "metric":0, "name":"CPU", "value":"98%",
                    "start":42, "end":15, "detail":"High CPU\nFirst\nSecond\nThird\nFourth\nLast"
                })
            })
            .collect();
        let v = json!({"page":"history","metrics":["CPU"],"metric":0,"unit":"%",
            "history":[[100,70,true],[30,98,false]],"events":rows});
        let paint = |ui: &mut Ui| assert!(ui.render(&v, 790, 558, 1, 0));
        paint(&mut ui);
        ui.event("scroll", 0, 100, "", 0);
        paint(&mut ui);
        let last = "event:0:8";
        assert_eq!(click(&mut ui, last), "metric:0");
        paint(&mut ui);
        let header = hit(&ui, last);
        assert!(header.label.ends_with("High CPU\nFirst\nSecond"));
        assert!(header.rect[1] + ROW + 3 * LINE <= 558 - 20);
        let top = header.rect[1];
        assert_eq!(click(&mut ui, "scroll:down"), "");
        paint(&mut ui);
        assert!(hit(&ui, last).label.ends_with("First\nSecond\nThird"));
        ui.event("scroll", 0, 100, "", 0);
        paint(&mut ui);
        assert_eq!(hit(&ui, last).rect[1], top);
        assert!(hit(&ui, last).label.ends_with("Third\nFourth\nLast"));
        assert_eq!(click(&mut ui, "fit"), "");
        paint(&mut ui);
        assert_eq!(hit(&ui, "fit").label, "Fit samples");
        assert!(hit(&ui, last).label.ends_with("Last"));
        assert!(ui.render(&v, 1000, 720, 2, 0));
        assert!(
            hit(&ui, last)
                .label
                .ends_with("High CPU\nFirst\nSecond\nThird\nFourth\nLast")
        );
        assert!(hit(&ui, last).rect[1] + ROW + 6 * LINE <= 720 - 20);
        assert_eq!(click(&mut ui, last), "");
        paint(&mut ui);
        assert_eq!(click(&mut ui, "event:0:0"), "metric:0");
    }

    #[test]
    fn group_headings_leave_room_for_every_metric_and_preserve_indices() {
        let mut ui = Ui::default();
        let mut input = json!({"page":"history","metrics":["CPU","RAM","GPU","Disk","Down","Up","Power","Temp","A","B","C","D","E","F"],
            "metricIcons":["cpu","memory","gpu","disk","down","up","power","temp","memory","memory","disk","temp","temp","temp"]});
        for (height, language, fps) in [
            (558, Language::English, "Desktop FPS"),
            (720, Language::Chinese, "桌面帧率"),
            (720, Language::Japanese, "デスクトップ FPS"),
            (558, Language::Korean, "데스크탑 FPS"),
        ] {
            input["language"] = json!(language.code());
            assert!(ui.render(&input, 790, height, 1, 0));
            let metrics: Vec<_> = ui
                .hits()
                .iter()
                .filter(|h| h.action.starts_with("metric:") || h.action == "page:fps")
                .collect();
            assert_eq!(metrics.len(), 15);
            assert_eq!(metrics[1].action, "metric:2");
            assert_eq!(metrics[2].action, "page:fps");
            assert_eq!(metrics[2].label, fps);
            assert_eq!(metrics[3].action, "metric:1");
            let top = Layout::for_language(790, height, true, language).sidebar.y;
            assert_eq!(metrics[0].rect[1] - top, if height == 558 { 0 } else { 23 });
            assert!(
                metrics
                    .windows(2)
                    .all(|p| p[0].rect[1] + p[0].rect[3] <= p[1].rect[1])
            );
            assert!(metrics[14].rect[1] + metrics[14].rect[3] <= height - 20);
            assert_eq!(click(&mut ui, "metric:1"), "metric:1");
        }
    }
}
