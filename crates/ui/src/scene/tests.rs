use super::*;
use serde_json::json;

// Fixed local input with no dependence on live processes or wall-clock time.
fn fixture(page: &str) -> Value {
    let series = |n: i32, step: i32, base: f64, factor: f64| {
        (0..=n)
            .rev()
            .map(|age| {
                let x = age as f64 * factor;
                let y = base
                    + 7. * x.sin()
                    + 4. * (x * 1.8).cos()
                    + (age * 103 % 7) as f64
                    + 30. * (x * 0.45).cos().powi(18);
                json!([age * step, y, false])
            })
            .collect::<Vec<_>>()
    };
    let processes = (0..12)
        .map(|i| {
            let name = ["Xcode", "Safari", "WindowServer", "终端", "Finder"]
                .get(i)
                .copied()
                .unwrap_or("Worker");
            json!({"name":name,"pid":2450+i,"cpu":78.8/(i+1)as f64,"gpu":i,"bytes":(i+1)*65000000,
            "memory":format!("{} MB",(i+1)*65),"energy":12.4/(i+1)as f64,"threads":18+i})
        })
        .collect::<Vec<_>>();
    let duration = if page == "overview" { 300 } else { 60 };
    let mut data = json!({
        "page":page,"native":true,"zh":true,"clock":52320,"device":"MacBook Pro",
        "details":"Apple M3 Max      64 GB      macOS",
        "cpu":54.0,"gpu":44.0,"power":59.,"lines":{
            "cpu":series(duration,1,20.,0.29),"gpu":series(duration,1,10.,0.5),"power":series(duration,1,25.,0.21)
        },
        "resources":[
            {"name":"内存","icon":"memory","value":"32.50 GB / 64.00 GB","ratio":0.51,"metric":2},
            {"name":"磁盘","icon":"disk","value":"614 GB / 994.66 GB","ratio":0.62},
            {"name":"网络","icon":"network","down":"↓ 9.88 MB/s","up":"↑ 1.01 MB/s","value":"↓ 9.88 MB/s  ↑ 1.01 MB/s"},
            {"name":"电池","icon":"battery","value":"已接电源    86%"},
            {"name":"传感器","icon":"temp","value":"58.7 °C    0 rpm"}
        ],
        "processes":processes,"summary":[["CPU","Apple M3 Max"]],"sensors":[["CPU","58.7 °C"]],
        "metrics":["CPU","GPU","内存","内存压力","交换内存","系统功耗","温度","下载","上传","磁盘读取","磁盘写入"],
        "metricIcons":["cpu","gpu","memory","memory","memory","power","temp","down","up","disk","disk"],
        "metric":0,"history":series(240,10,20.,0.23),"unit":"%",
        "events":[{"metric":0,"id":"e1","name":"CPU 占用偏高","time":"14:16:31 – 14:17:10","value":"67.2%","detail":"Xcode    65.4%","start":929,"end":890},
                  {"metric":5,"id":"e2","name":"系统功耗","time":"14:09:32 – 14:09:48","value":"57.9 W"}],
        "status":[{"id":"cpuPercent","title":"CPU","value":"54%","reserve":"100%"},
                  {"id":"download","title":"↓","value":"9.88M","reserve":"999K"},
                  {"id":"upload","title":"↑","value":"1.01M","reserve":"999K"}],
        "model":"MacBook Pro","quick":"resources"
    });
    let options = json!({
        "appearance":"system","material":"glass","menuLabel":"CPU、下载、上传","theme":"Default",
        "floating":true,"autoHide":true,"side":"right","readings":"custom","barOrder":["cpuPercent","gpuPercent","powerWatts"],
        "order":["cpuPercent","download","upload"], "choices":[{"id":"cpuPercent","name":"CPU"},{"id":"download","name":"下载"},{"id":"upload","name":"上传"}]
    });
    data.as_object_mut()
        .unwrap()
        .extend(options.as_object().unwrap().clone());
    data
}

fn center(ui: &Ui, action: &str) -> (i32, i32) {
    let hit = ui
        .hits()
        .iter()
        .find(|h| h.action == action)
        .unwrap_or_else(|| panic!("No target for {action}"));
    let [x, y, w, h] = hit.rect;
    let (mx, my) = (x + w / 2, y + h / 2);
    assert_eq!(ui.hit(mx, my).unwrap().action, action);
    (mx, my)
}
fn click(ui: &mut Ui, action: &str) -> String {
    let (x, y) = center(ui, action);
    ui.event("click", x, y, "", 0)
}
fn paint(ui: &mut Ui, input: &Value, now: u64) {
    assert!(ui.render(input, 1000, 720, 1, now));
    assert_eq!(ui.pixels().len(), 1000 * 720 * 4);
}

#[test]
fn tabs_use_point_space_for_pointer_keyboard_and_interruptible_motion() {
    let mut ui = Ui::default();
    let mut data = fixture("overview");
    paint(&mut ui, &data, 0);
    let (x, y) = center(&ui, "page:history");
    assert_eq!(ui.event("click", x, y, "", 0), "page:history");
    assert_eq!(ui.event("focus", x, y, "", 0), "");
    assert_eq!(ui.event("key", 0, 0, "Enter", 0), "page:history");
    assert_eq!(ui.event("key", 0, 0, "Tab", 0), "");
    assert_eq!(ui.event("key", 0, 0, "Enter", 0), "page:settings");
    data["page"] = json!("history");
    paint(&mut ui, &data, 10);
    assert!(ui.animating(11));
    let from = ui.state.origin;
    let to = ui.state.tab;
    data["page"] = json!("settings");
    paint(&mut ui, &data, 50);
    assert!(ui.state.origin[0] > from[0] && ui.state.origin[0] < to[0]);
    assert!(ui.animating(309));
    assert!(!ui.animating(310));
    data["reduceMotion"] = json!(true);
    data["page"] = json!("overview");
    assert!(ui.render(&data, 1000, 720, 2, 320));
    assert!(!ui.animating(320));
    assert_eq!((x, y), center(&ui, "page:history"));
    assert_eq!(ui.pixels().len(), 2000 * 1440 * 4);
}

#[test]
fn native_material_exposes_only_the_navigation_and_honors_reduced_transparency() {
    let mut ui = Ui::default();
    let mut data = fixture("overview");
    paint(&mut ui, &data, 0);
    let [left, top, w, h] = ui.material.unwrap();
    let mut translucent = 0;
    for (i, p) in ui.pixels().chunks_exact(4).enumerate() {
        if p[3] != 255 {
            assert!(contains(
                [left, top, w, h],
                i as i32 % 1000,
                i as i32 / 1000
            ));
            translucent += 1;
        }
    }
    assert!(translucent > 500);
    data["opaque"] = json!(true);
    paint(&mut ui, &data, 0);
    assert!(ui.material.is_none());
    assert!(ui.pixels().chunks_exact(4).all(|p| p[3] == 255));
}

#[test]
fn search_keeps_marked_text_separate_and_scrolls_only_matching_processes() {
    let mut ui = Ui::default();
    let data = fixture("overview");
    paint(&mut ui, &data, 0);
    let first = ui.pixels().to_vec();
    ui.event("scroll", 0, 100, "", 0);
    paint(&mut ui, &data, 0);
    assert_ne!(first, ui.pixels());
    assert_eq!(click(&mut ui, "search"), "");
    assert!(ui.searching());
    ui.event("marked", 0, 0, "zhong", 0);
    assert_eq!(ui.query(), "");
    ui.event("input", 0, 0, "终端", 0);
    paint(&mut ui, &data, 1);
    assert_eq!(ui.query(), "终端");
    assert_eq!((ui.state.offset, ui.state.limit), (0, 0));
    ui.event("key", 0, 0, "SelectAll", 0);
    ui.event("input", 0, 0, "2453", 0);
    assert_eq!(ui.query(), "2453");
    paint(&mut ui, &data, 1);
    assert!(ui.readouts().iter().any(|r| r.label == "终端"));
    assert!(!ui.readouts().iter().any(|r| r.label == "Worker"));
    ui.event("key", 0, 0, "Backspace", 0);
    assert_eq!(ui.query(), "245");
    assert_eq!(click(&mut ui, "clear"), "");
    assert_eq!(ui.query(), "");
    assert_eq!(click(&mut ui, "sort:name"), "");
    paint(&mut ui, &data, 2);
    assert!(!ui.searching());
    let ascending = ui.pixels().to_vec();
    assert_eq!(click(&mut ui, "sort:name"), "");
    paint(&mut ui, &data, 3);
    assert_ne!(ascending, ui.pixels());
    assert_eq!(click(&mut ui, "table:disk"), "table:disk");
}

#[test]
fn fitted_history_keeps_the_same_pixels_and_hover_value_after_a_gap() {
    let mut data = fixture("history");
    data["history"] = json!([
        [60., 78., true, 65., 82.],
        [30., 41., false],
        [0., 30., true]
    ]);
    let detail = Layout::new(1000, 720, true, true).detail;
    let mut ui = Ui::default();
    ui.event("hover", detail.x + 68, detail.y + 134, "", 0);
    paint(&mut ui, &data, 0);
    assert!(
        ui.readouts()
            .iter()
            .any(|r| r.label == "14:31:00    78.00%")
    );
    let pixels = ui.pixels().to_vec();
    let labels = ui.readouts().to_vec();
    data["clock"] = json!(52337);
    for row in data["history"].as_array_mut().unwrap() {
        row[0] = json!(row[0].as_f64().unwrap() + 17.);
    }
    paint(&mut ui, &data, 1);
    assert!(ui.pixels() == pixels);
    assert_eq!(ui.readouts(), labels);
}

#[test]
fn history_fit_filter_and_fps_are_independent_of_capture_start() {
    let mut ui = Ui::default();
    let mut data = fixture("history");
    paint(&mut ui, &data, 0);
    assert_eq!(click(&mut ui, "hours:6"), "hours:6");
    let fit = ui.pixels().to_vec();
    assert_eq!(click(&mut ui, "fit"), "");
    paint(&mut ui, &data, 1);
    assert_ne!(fit, ui.pixels());
    assert_eq!(click(&mut ui, "event:0:e1"), "metric:0");
    assert_eq!(click(&mut ui, "filter"), "");
    paint(&mut ui, &data, 2);
    assert!(ui.hits().iter().all(|hit| hit.action != "event:5:e2"));
    assert_eq!(click(&mut ui, "page:fps"), "page:fps");
    data["page"] = json!("fps");
    paint(&mut ui, &data, 3);
    assert_eq!(click(&mut ui, "observe"), "observe");
    assert!(
        ui.hits()
            .iter()
            .all(|hit| !hit.action.starts_with("hours:"))
    );
}

/// Set PEAKMON_CAPTURES to an output directory. The fixture contains no
/// personal data. Composite transparent backing on paper for PPM viewers.
#[test]
#[ignore = "manual review of simulated data at 2x"]
fn capture_pages() {
    let root = std::path::PathBuf::from(
        std::env::var_os("PEAKMON_CAPTURES").expect("set PEAKMON_CAPTURES"),
    );
    std::fs::create_dir_all(&root).unwrap();
    for (page, w, h) in [
        ("overview", 1000, 720),
        ("history", 1000, 720),
        ("settings", 1000, 720),
        ("quick", 336, 468),
        ("bar", 350, 56),
        ("narrow", 62, 280),
    ] {
        let mut ui = Ui::default();
        let mut data = fixture(page);
        if std::env::var_os("PEAKMON_CAPTURE_DARK").is_some() {
            data["dark"] = true.into();
        }
        let paper = if data["dark"] == true {
            [28, 29, 28]
        } else {
            [250, 249, 245]
        };
        assert!(ui.render(&data, w, h, 2, 0));
        let mut ppm = format!("P6\n{} {}\n255\n", 2 * w, 2 * h).into_bytes();
        ppm.reserve(ui.pixels().len() / 4 * 3);
        for p in ui.pixels().chunks_exact(4) {
            let a = u16::from(p[3]);
            for i in 0..3 {
                ppm.push(((u16::from(p[i]) * a + paper[i] * (255 - a) + 127) / 255) as u8);
            }
        }
        std::fs::write(root.join(format!("{page}.ppm")), ppm).unwrap();
    }
}

#[test]
fn dashboard_is_fixed_at_five_minutes_without_range_controls() {
    let mut ui = Ui::default();
    let mut data = fixture("overview");
    paint(&mut ui, &data, 0);
    assert!(
        !ui.hits()
            .iter()
            .any(|hit| hit.action.starts_with("minutes:"))
    );
    let ticks: Vec<_> = ui
        .readouts()
        .iter()
        .map(|r| r.label.as_str())
        .filter(|label| label.contains(':'))
        .collect();
    assert_eq!(
        ticks,
        ["14:27:00", "14:28:15", "14:29:30", "14:30:45", "14:32:00"]
    );
    // Older hosts cannot change the visible period via their snapshot.
    let fixed = ui.pixels().to_vec();
    for minutes in [1, 15] {
        data["minutes"] = minutes.into();
        paint(&mut ui, &data, minutes);
        assert!(fixed == ui.pixels());
    }
}

#[test]
fn resource_readings_share_columns_with_search_and_keep_meters_clickable() {
    let mut data = fixture("overview");
    data["language"] = json!("ja");
    data["resources"][2] = json!({
        "name":"ネットワーク", "icon":"network", "down":"↓ 99.9 MB/s", "up":"↑ 12.4 MB/s"
    });
    let mut ui = Ui::default();
    for (w, h, scale) in [
        (790, 558, 1),
        (790, 558, 2),
        (1000, 720, 1),
        (1920, 1080, 1),
    ] {
        assert!(ui.render(&data, w, h, scale, 0));
        let target = |id| ui.hits().iter().find(|r| r.action == id).unwrap().rect;
        let [x, y, width, height] = target("metric:2");
        let [sx, sy, sw, _] = target("search");
        assert_eq!((x, width), (sx, sw));
        assert!(y + height < sy);
        assert_eq!(ui.hit(x + 1, y + 37).unwrap().action, "metric:2");
        for rate in ["↓ 99.9 MB/s", "↑ 12.4 MB/s"] {
            let rect = ui.readouts().iter().find(|r| r.label == rate).unwrap().rect;
            assert!(rect[2] >= ui.s.measure(rate, 10, "bold"));
            assert!(rect[0] + rect[2] <= x + width);
        }
    }
}

#[test]
fn quick_resources_align_with_activity_and_expose_complete_capacity() {
    let mut ui = Ui::default();
    let mut data = fixture("quick");
    for scale in [1, 2] {
        if scale == 2 {
            data["resources"].as_array_mut().unwrap().remove(3); // No battery on desktops.
        }
        assert!(ui.render(&data, 336, 468, scale, 0));
        let readout = |label| {
            ui.readouts()
                .iter()
                .find(|r| r.label == label)
                .unwrap()
                .rect
        };
        let right = |[x, _, w, _]: Rect| x + w;
        assert_eq!(readout("CPU")[0], readout("内存")[0]);
        assert_eq!(
            right(readout("54.0%")),
            right(readout("32.50 GB / 64.00 GB"))
        );
        let [_, top, _, height] = readout("58.7 °C    0 rpm");
        let next = ui
            .hits()
            .iter()
            .find(|r| r.action == "quick:processes")
            .unwrap();
        assert!(top + height < next.rect[1]);
    }
}

#[test]
fn quick_readings_keep_numbers_and_units_together_with_distinct_ink() {
    let mut data = fixture("quick");
    data["solid"] = json!(true);
    data["palette"] = json!({"canvas":"ffffff", "ink":"000000", "secondary":"0000ff"});
    let mut ui = Ui::default();
    for scale in [1, 2] {
        assert!(ui.render(&data, 336, 468, scale, 0));
        for label in [
            "54.0%",
            "59.0 W",
            "32.50 GB / 64.00 GB",
            "↓ 9.88 MB/s  ↑ 1.01 MB/s",
            "58.7 °C    0 rpm",
        ] {
            let mut matches = ui.readouts().iter().filter(|r| r.label == label);
            let [x, y, w, h] = matches.next().unwrap().rect;
            assert!(matches.next().is_none());
            let mut number = false;
            let mut unit = false;
            for row in y * scale..(y + h) * scale {
                let start = ((row * 336 + x) * scale * 4) as usize;
                let end = start + (w * scale * 4) as usize;
                for pixel in ui.pixels()[start..end].chunks_exact(4) {
                    number |= pixel[2] < 160;
                    unit |= pixel[2] > pixel[0];
                }
            }
            assert!(number && unit, "{label} at {scale}x");
        }
    }
}

#[test]
fn history_statistics_use_equal_columns_even_without_an_average() {
    let mut ui = Ui::default();
    let mut data = fixture("history");
    for stepped in [true, false] {
        data["stepped"] = json!(stepped);
        paint(&mut ui, &data, 0);
        let labels = ["最新值", "平均值", "最低值", "峰值"];
        let columns: Vec<_> = ui
            .readouts()
            .iter()
            .filter(|r| labels.contains(&r.label.as_str()))
            .collect();
        assert_eq!(columns.len(), if stepped { 3 } else { 4 });
        for pair in columns.windows(2) {
            let [x, y, w, h] = pair[0].rect;
            assert_eq!(pair[1].rect, [x + w + 18, y, w, h]);
        }
    }
}

#[test]
fn settings_language_buttons_stay_put_and_all_controls_fit() {
    for native in [true, false] {
        let mut ui = Ui::default();
        let mut data = fixture("settings");
        data["native"] = native.into();
        data["message"] = "Invalid theme".into();
        data["appVersion"] = "2.3.1-alpha".into();
        data["appBuild"] = "42".into();
        let mut previous = None;
        for (code, label, check) in [
            ("zh", "语言", "检查更新"),
            ("en", "Language", "Check for updates"),
            ("ja", "言語", "アップデートを確認"),
            ("ko", "언어", "업데이트 확인"),
        ] {
            data["language"] = code.into();
            assert!(ui.render(&data, 790, 558, 1, 0));
            let language = ui.readouts().iter().find(|r| r.label == label).unwrap();
            let caption = "Peakmon 2.3.1 Alpha";
            let footer = ui.readouts().iter().find(|r| r.label == caption).unwrap();
            let link = ui
                .hits()
                .iter()
                .find(|h| h.action == "update:check")
                .unwrap();
            assert_eq!(link.label, check);
            let theme = ui
                .hits()
                .iter()
                .find(|h| h.action == "overlay:themes")
                .unwrap();
            assert_eq!(footer.rect[0], language.rect[0]);
            assert_eq!(link.rect[0] + link.rect[2], theme.rect[0] + theme.rect[2]);
            assert!(footer.rect[0] + footer.rect[2] <= link.rect[0]);
            let error = ui
                .readouts()
                .iter()
                .find(|r| r.label == "Invalid theme")
                .unwrap();
            assert!(error.rect[1] + error.rect[3] <= footer.rect[1]);
            assert!(
                ui.hits()
                    .iter()
                    .filter(|r| r.action != "update:check")
                    .all(|r| r.rect[1] + r.rect[3] <= footer.rect[1])
            );
            for hit in ui.hits().iter().chain(ui.readouts()) {
                let [x, y, w, h] = hit.rect;
                assert!(
                    x >= 0 && y >= 0 && x + w <= 790 && y + h <= 558,
                    "{}",
                    hit.label
                );
            }
            let buttons =
                ["language:zh", "language:en", "language:ja", "language:ko"].map(|action| {
                    let point = center(&ui, action);
                    assert_eq!(click(&mut ui, action), action);
                    point
                });
            assert_eq!(*previous.get_or_insert(buttons), buttons);
            assert_eq!(click(&mut ui, "overlay:bar"), "readings:custom");
            assert!(ui.render(&data, 790, 558, 1, 0));
            assert!(!ui.readouts().iter().any(|r| r.label == caption));
            assert_eq!(click(&mut ui, "dismiss"), "");
        }
    }
}

#[test]
fn settings_update_results_do_not_move_the_footer() {
    let mut ui = Ui::default();
    let mut data = fixture("settings");
    data["appVersion"] = "2.3.1-alpha".into();
    for (language, current, failed) in [
        ("zh", "暂无新版本", "检查失败"),
        ("en", "No updates available", "Check failed"),
        ("ja", "更新はありません", "確認できませんでした"),
        ("ko", "최신 버전입니다", "확인 실패"),
    ] {
        data["language"] = language.into();
        let mut anchors = None;
        for (state, result) in [
            ("idle", None),
            ("current", Some(current)),
            ("failed", Some(failed)),
            ("available", None),
        ] {
            data["updateState"] = state.into();
            assert!(ui.render(&data, 790, 558, 1, 0));
            let reading = |label: &str| {
                ui.readouts()
                    .iter()
                    .find(|r| r.label == label)
                    .unwrap()
                    .rect
            };
            let version = reading("Peakmon 2.3.1 Alpha");
            let action = ui
                .hits()
                .iter()
                .find(|r| r.action.starts_with("update:"))
                .unwrap()
                .rect;
            let ends = (version, action);
            assert_eq!(*anchors.get_or_insert(ends), ends, "{language} {state}");
            let baseline = action[1] + action[3] / 2;
            assert!((version[1]..version[1] + version[3]).contains(&baseline));
            if let Some(label) = result {
                let [x, y, w, h] = reading(label);
                assert!(version[0] + version[2] <= x && x + w <= action[0]);
                assert!((y..y + h).contains(&baseline));
            }
        }
    }
}

#[test]
fn settings_offer_manual_checks_only_with_a_version() {
    let mut ui = Ui::default();
    let mut data = fixture("settings");
    data["appVersion"] = "2.1.0".into();
    assert!(ui.render(&data, 1000, 720, 1, 0));
    assert!(ui.readouts().iter().any(|r| r.label == "Peakmon 2.1.0"));
    assert_eq!(click(&mut ui, "update:check"), "update:check");
    data["updateState"] = "checking".into();
    assert!(ui.render(&data, 1000, 720, 1, 0));
    assert!(!ui.hits().iter().any(|h| h.action.starts_with("update:")));
    for (state, action) in [
        ("failed", "update:check"),
        ("current", "update:check"),
        ("available", "update:open"),
    ] {
        data["updateState"] = state.into();
        assert!(ui.render(&data, 1000, 720, 1, 0));
        assert_eq!(click(&mut ui, action), action);
    }

    data["appVersion"] = Value::Null;
    data["appBuild"] = "42".into();
    assert!(ui.render(&data, 1000, 720, 1, 0));
    assert!(!ui.hits().iter().any(|h| h.action.starts_with("update:")));
    assert!(
        !ui.readouts()
            .iter()
            .any(|r| r.label.starts_with("Peakmon "))
    );
}

#[test]
fn theme_picker_marks_the_active_pack_by_index_and_previews_by_id() {
    let mut ui = Ui::default();
    let mut data = fixture("settings");
    data["themes"] = json!(["Paper", "Paper"]);
    data["themeIndex"] = 1.into();
    data["theme"] = "Paper".into();
    data["themeSwatches"] = json!([
        ["#103948", "#999999", "#222222"],
        ["#ffddee", "#221100", "#a2000a"]
    ]);
    paint(&mut ui, &data, 0);
    assert_eq!(click(&mut ui, "overlay:themes"), "");
    paint(&mut ui, &data, 1);
    assert_eq!(
        ui.hits()
            .iter()
            .map(|h| h.action.as_str())
            .collect::<Vec<_>>(),
        ["dismiss", "reset", "theme:0", "theme:1", "import"]
    );
    let action = |name: &str| ui.hits().iter().find(|h| h.action == name).unwrap();
    assert_eq!(action("reset").label, "Default");
    assert_eq!(action("theme:0").label, "Paper");
    assert_eq!(action("theme:1").label, "当前主题 · Paper");
    assert_eq!(click(&mut ui, "theme:0"), "theme:0");
    data["preview"] = "Paper".into();
    for (installed, replace) in [(false, false), (true, false), (true, true)] {
        data["previewInstalled"] = installed.into();
        data["replace"] = replace.into();
        paint(&mut ui, &data, 2);
        assert_eq!(
            ui.hits().iter().any(|h| h.action == "remove"),
            installed && !replace
        );
    }
}

#[test]
fn settings_modal_captures_hits_and_returns_to_keyboard_navigation() {
    let mut ui = Ui::default();
    let mut data = fixture("settings");
    for (width, height) in [(790, 558), (1000, 720)] {
        assert!(ui.render(&data, width, height, 1, 0));
        for action in [
            "material:solid",
            "appearance:dark",
            "autoHide",
            "side:left",
            "readings:resources",
        ] {
            let (x, y) = center(&ui, action);
            assert!((0..width).contains(&x) && (0..height).contains(&y));
            assert_eq!(click(&mut ui, action), action);
        }
    }
    assert_eq!(click(&mut ui, "overlay:menu"), "");
    paint(&mut ui, &data, 1);
    assert!(ui.hits().iter().all(|h| !h.action.starts_with("page:")));
    assert_eq!(click(&mut ui, "move:1:up"), "move:1:up");
    assert_eq!(click(&mut ui, "toggle:upload"), "toggle:upload");
    assert_eq!(ui.event("key", 0, 0, "Escape", 0), "");
    paint(&mut ui, &data, 2);
    assert_eq!(click(&mut ui, "overlay:themes"), "");
    paint(&mut ui, &data, 3);
    assert_eq!(click(&mut ui, "import"), "import");
    data["native"] = false.into();
    paint(&mut ui, &data, 4);
    assert_eq!(click(&mut ui, "page:narrow"), "page:narrow");
}

#[test]
fn floating_bar_editor_has_its_own_order_and_enforces_selection_limits() {
    let mut data = fixture("settings");
    data["choices"] = Value::Array(
        [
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
        ]
        .into_iter()
        .map(|id| json!({"id":id, "name":id}))
        .collect(),
    );
    for zh in [true, false] {
        for dark in [true, false] {
            let mut ui = Ui::default();
            data["zh"] = zh.into();
            data["dark"] = dark.into();
            data["readings"] = "resources".into();
            data["barOrder"] = json!(["gpuPercent"]);
            let draw = |ui: &mut Ui, data: &Value| assert!(ui.render(data, 790, 558, 1, 0));
            draw(&mut ui, &data);
            assert_eq!(click(&mut ui, "overlay:bar"), "readings:custom");
            data["readings"] = "custom".into();
            draw(&mut ui, &data);
            assert!(ui.readouts().iter().any(|r| r.label.contains("1–6")));
            assert!(ui.hits().iter().all(|h| {
                let [x, y, w, hgt] = h.rect;
                x >= 0
                    && y >= 0
                    && x + w <= 790
                    && y + hgt <= 558
                    && (h.action.starts_with("bar") || h.action == "dismiss")
            }));
            assert!(!ui.hits().iter().any(|h| h.action == "barToggle:gpuPercent"));
            assert_eq!(
                click(&mut ui, "barToggle:recentIssues"),
                "barToggle:recentIssues"
            );

            data["barOrder"] = json!([
                "gpuPercent",
                "recentIssues",
                "download",
                "upload",
                "leftFan",
                "rightFan"
            ]);
            draw(&mut ui, &data);
            assert_eq!(
                ui.hits()
                    .iter()
                    .filter(|h| h.action.starts_with("barToggle:"))
                    .count(),
                6
            );
            assert!(!ui.hits().iter().any(|h| h.action == "barToggle:cpuPercent"));
            assert_eq!(click(&mut ui, "barMove:5:up"), "barMove:5:up");
            assert_eq!(
                click(&mut ui, "barToggle:gpuPercent"),
                "barToggle:gpuPercent"
            );
            assert_eq!(click(&mut ui, "barReset"), "barReset");
            let done = ui.hits().last().unwrap();
            assert_eq!(done.label, if zh { "完成" } else { "Done" });
            let [x, y, w, h] = done.rect;
            assert_eq!(ui.event("click", x + w / 2, y + h / 2, "", 0), "");
            draw(&mut ui, &data);
            assert_eq!(click(&mut ui, "overlay:bar"), "readings:custom");
            draw(&mut ui, &data);
            assert_eq!(ui.event("key", 0, 0, "Escape", 0), "");
            draw(&mut ui, &data);
            assert_eq!(click(&mut ui, "overlay:menu"), "");
            draw(&mut ui, &data);
            assert_eq!(click(&mut ui, "toggle:gpuPercent"), "toggle:gpuPercent");
            assert_eq!(click(&mut ui, "menuReset"), "menuReset");
        }
    }
}

#[test]
fn keyboard_can_accept_saved_bar_readings_or_follow_an_item_during_edits() {
    let mut data = fixture("settings");
    data["barOrder"] = json!(["upload", "download", "cpuPercent"]);
    let mut ui = Ui::default();
    paint(&mut ui, &data, 0);
    let (x, y) = center(&ui, "overlay:bar");
    let key = |ui: &mut Ui, key: &str| ui.event("key", 0, 0, key, 0);
    ui.event("focus", x, y, "", 0);
    assert_eq!(key(&mut ui, "Enter"), "readings:custom");
    data["readings"] = "custom".into();
    paint(&mut ui, &data, 1);
    assert_eq!(key(&mut ui, "ShiftTab"), "");
    assert_eq!(key(&mut ui, "Enter"), "");
    assert!(ui.state.overlay.is_empty());
    paint(&mut ui, &data, 2);
    assert_eq!(click(&mut ui, "overlay:bar"), "readings:custom");
    paint(&mut ui, &data, 3);
    // Close button, first selected reading, then its down arrow.
    for _ in 0..3 {
        key(&mut ui, "Tab");
    }
    assert_eq!(key(&mut ui, "Enter"), "barMove:0:down");
    data["barOrder"] = json!(["download", "upload", "cpuPercent"]);
    paint(&mut ui, &data, 4);
    assert_eq!(key(&mut ui, "Enter"), "barMove:1:down");
    data["barOrder"] = json!(["download", "cpuPercent", "upload"]);
    paint(&mut ui, &data, 5);
    assert_eq!(key(&mut ui, "Enter"), "barToggle:upload");
    data["barOrder"] = json!(["download", "cpuPercent"]);
    paint(&mut ui, &data, 6);
    assert_eq!(key(&mut ui, "Enter"), "barToggle:upload");
}

#[test]
fn status_width_is_stable_and_pairs_only_adjacent_transfers() {
    let mut ui = Ui::default();
    let mut data = fixture("status");
    assert!(ui.render(&data, 250, 20, 2, 0));
    let width = ui.status_width;
    assert!((1..250).contains(&width));
    let initial = ui.pixels().to_vec();
    assert!(initial.chunks_exact(4).any(|p| p[3] > 128));
    // The native template can use premultiplied alpha without a conversion.
    assert!(initial.chunks_exact(4).all(|p| p[..3] == [0, 0, 0]));
    data["status"][0]["value"] = "100%".into();
    assert!(ui.render(&data, 250, 20, 2, 1));
    assert_eq!(width, ui.status_width);
    assert_ne!(initial, ui.pixels());
    data["status"].as_array_mut().unwrap().swap(0, 1);
    assert!(ui.render(&data, 250, 20, 2, 2));
    assert!(ui.status_width > width);
}

#[test]
fn quick_header_keeps_device_text_separate_from_navigation() {
    let mut data = fixture("quick");
    let model = "MacBook Pro (16-inch, Apple Silicon)";
    data["model"] = json!(model);
    data["decoration"] = json!({"mark":[65535]});
    data["language"] = json!("en");
    let mut ui = Ui::default();
    for (page, height, action, label) in [
        ("resources", 468, "quick:menu", "More actions"),
        ("menu", 384, "quick:standard", "Back to quick view"),
        ("metrics", 492, "quick:menu", "Back to menu"),
    ] {
        data["quick"] = json!(page);
        assert!(ui.render(&data, 336, height, 2, 0));
        let [x, _, w, _] = ui
            .readouts()
            .iter()
            .find(|h| h.label == "Peakmon")
            .unwrap()
            .rect;
        let [left, y, width, height] = ui
            .readouts()
            .iter()
            .find(|h| h.label == model)
            .unwrap()
            .rect;
        assert!(x + w < left && left + width <= ui.hits()[0].rect[0]);
        assert!(ui.hit(left + width / 2, y + height / 2).is_none());
        assert_eq!(ui.hits()[0].label, label);
        assert_eq!(center(&ui, action), (275, 25));
        assert_eq!(center(&ui, "close"), (307, 25));
        assert_eq!(click(&mut ui, action), action);
        assert_eq!(ui.event("key", 0, 0, "Tab", 0), "");
        assert_eq!(ui.event("key", 0, 0, "Enter", 0), action);
    }
}

#[test]
fn quick_menu_separates_quit_from_the_visible_actions() {
    let mut data = fixture("quick");
    data["quick"] = json!("menu");
    for native in [false, true] {
        for reset in [false, true] {
            let mut ui = Ui::default();
            data["native"] = json!(native);
            data["canReset"] = json!(reset);
            assert!(ui.render(&data, 336, 384, 2, 0));
            let actions = &ui.hits()[2..];
            let (quit, rows) = actions.split_last().unwrap();
            assert_eq!(quit.action, "quit");
            assert_eq!(rows.iter().any(|r| r.action == "quick:metrics"), native);
            assert_eq!(rows.iter().any(|r| r.action == "reset"), reset);
            let stride = rows[1].rect[1] - rows[0].rect[1];
            for pair in rows.windows(2) {
                assert_eq!(pair[1].rect[1] - pair[0].rect[1], stride);
                assert!(stride >= pair[0].rect[3]);
            }
            assert!(quit.rect[1] - rows.last().unwrap().rect[1] > stride);
            assert_eq!(click(&mut ui, "quit"), "quit");
        }
    }
}

#[test]
fn quick_to_dashboard_and_floating_bar_actions_are_independent() {
    let mut ui = Ui::default();
    let mut data = fixture("quick");
    for (section, height) in [("standard", 360), ("resources", 468), ("processes", 460)] {
        data["quick"] = json!(section);
        assert!(ui.render(&data, 336, height, 1, 0));
        // CPU follows the header directly. The dashboard link stays anchored to the bottom.
        assert_eq!(center(&ui, "metric:cpu").1, 78);
        assert_eq!(center(&ui, "page:overview").1, height - 28);
        for action in ["metric:cpu", "metric:gpu", "metric:power", "page:overview"] {
            assert_eq!(click(&mut ui, action), action);
        }
        if section == "processes" {
            assert_eq!(click(&mut ui, "process:2452"), "process:2452");
        }
        assert!(ui.pixels().chunks_exact(4).any(|p| p[3] > 0 && p[3] < 255));
    }
    for (page, w, h) in [("bar", 350, 56), ("narrow", 62, 280)] {
        let mut data = fixture(page);
        assert!(ui.render(&data, w, h, 1, 0));
        for action in [
            "drag",
            "metric:cpu",
            "metric:gpu",
            "metric:power",
            "pin",
            "close",
        ] {
            assert_eq!(click(&mut ui, action), action);
        }
        data["tucked"] = true.into();
        assert!(ui.render(&data, w, h, 1, 0));
        assert_eq!(ui.hits().len(), 1);
        assert_eq!(click(&mut ui, "reveal"), "reveal");
    }
}

#[test]
fn query_caret_preserves_utf8_and_exposes_native_utf16_selection() {
    let mut ui = Ui::default();
    paint(&mut ui, &fixture("overview"), 0);
    click(&mut ui, "search");
    ui.event("input", 0, 0, "中🍎文", 0);
    ui.event("key", 0, 0, "ArrowLeft", 0);
    assert_eq!(ui.selection(), (3, 0));
    ui.event("key", 0, 0, "Backspace", 0);
    assert_eq!(ui.query(), "中文");
    ui.event("input", 0, 0, "间", 0);
    assert_eq!(ui.query(), "中间文");
    ui.event("key", 0, 0, "Home", 0);
    ui.event("key", 0, 0, "Delete", 0);
    assert_eq!(ui.query(), "间文");
    ui.event("key", 0, 0, "SelectAll", 0);
    assert_eq!(ui.selection(), (0, 2));
    ui.event("key", 0, 0, "Escape", 0);
    assert_eq!(ui.query(), "");
    assert!(ui.searching());
    ui.event("key", 0, 0, "Escape", 0);
    assert!(!ui.searching());
}

#[test]
fn dashboard_header_only_focuses_the_three_navigation_tabs() {
    for page in ["overview", "history", "fps", "settings"] {
        let mut ui = Ui::default();
        let data = fixture(page);
        paint(&mut ui, &data, 0);
        let actions: Vec<_> = ui
            .hits()
            .iter()
            .filter(|hit| hit.rect[1] < 55)
            .map(|hit| hit.action.as_str())
            .collect();
        assert_eq!(actions, ["page:overview", "page:history", "page:settings"]);
        assert_eq!(ui.event("key", 0, 0, "Tab", 0), "");
        assert_eq!(ui.event("key", 0, 0, "Enter", 0), "page:overview");
    }
}

#[test]
fn header_wordmark_preserves_the_page_and_glass_behind_the_strokes() {
    for (page, w, h, header) in [("overview", 790, 558, 60), ("quick", 336, 360, 47)] {
        let mut data = fixture(page);
        data["quick"] = json!("standard");
        let mut ui = Ui::default();
        for scale in [1, 2] {
            for dark in [false, true] {
                data["dark"] = json!(dark);
                assert!(ui.render(&data, w, h, scale, 0));
                let mark = ui.readouts().iter().find(|r| r.label == "Peakmon").unwrap();
                let [x, y, width, height] = mark.rect;
                assert_eq!((width, height), (36, 24));
                assert!(mark.action.is_empty() && y >= 8 && y + height <= header - 8);
                assert!(ui.hit(x + width / 2, y + height / 2).is_none());
                let pixel = |u, v| {
                    let offset = ((v * w * scale + u) * 4) as usize;
                    &ui.pixels()[offset..offset + 4]
                };
                let background = pixel((x + width + 1) * scale, y * scale);
                let mut clear = 0;
                let mut green = false;
                let mut blue = false;
                for v in y * scale..(y + height) * scale {
                    for u in x * scale..(x + width) * scale {
                        let p = pixel(u, v);
                        if p == background {
                            clear += 1;
                        } else if p[3] == 255 {
                            green |= p[1] > p[2];
                            blue |= p[2] > p[1];
                        }
                    }
                }
                assert!(green && blue && clear > width * height * scale * scale / 2);
            }
        }
    }
}

#[test]
fn live_bands_match_full_paints_and_retain_accessibility_order() {
    for (page, w, h, band) in [
        ("overview", 1000, 720, 108..720),
        ("quick", 336, 360, 49..206),
    ] {
        let mut data = fixture(page);
        data["quick"] = json!("standard");
        let processes = data["processes"].clone();
        let mut ui = Ui::default();
        for scale in [1, 2] {
            for i in 0..10 {
                data["clock"] = json!(52600 + i);
                data["cpu"] = json!(i * 11);
                data["resources"][0]["ratio"] = json!(i as f64 / 10.0);
                if i == 7 {
                    data["processes"].as_array_mut().unwrap().truncate(1);
                }
                if i == 8 {
                    data["processes"] = processes.clone();
                    data["powerLabel"] = json!(if scale == 1 { "" } else { "Power" });
                }
                data["processes"][0]["cpu"] = json!(i);
                data["lines"]["cpu"][54][1] = json!(i * 8);
                if i == 2 {
                    data["dark"] = json!(scale == 1);
                }
                if i == 4 {
                    data["model"] = json!(format!("Test {scale}"));
                }
                if i == 6 {
                    ui.event("leave", 0, 0, "", 0);
                }
                let mut fresh = Ui::default();
                assert!(ui.render(&data, w, h, scale, 0));
                assert!(fresh.render(&data, w, h, scale, 0));
                assert_eq!(
                    ui.presentation_rows().1,
                    if i % 2 == 1 { band.clone() } else { 0..h }
                );
                assert_eq!(
                    ui.pixels()
                        .iter()
                        .zip(fresh.pixels())
                        .position(|(a, b)| a != b),
                    None,
                    "{page} pixel mismatch on update {i}"
                );
                assert_eq!(ui.hits(), fresh.hits());
                assert_eq!(ui.readouts(), fresh.readouts());
                assert_eq!(ui.material, fresh.material);
            }
        }
    }
}
