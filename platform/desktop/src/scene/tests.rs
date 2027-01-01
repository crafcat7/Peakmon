use super::*;

fn paint(app: &Desktop, scene: &mut Scene, scale: i32) -> Vec<u8> {
    let (w, h) = app.size();
    scene.update(app);
    let mut bitmap = vec![0; (w * h * scale * scale * 4) as usize];
    assert!(scene.write(w, h, scale, &mut bitmap));
    assert!(!scene.ui.hits().is_empty(), "{:?}", app.page);
    assert!(bitmap.chunks_exact(4).any(|p| p != &bitmap[..4]));
    bitmap
}

fn click(scene: &mut Scene, app: &Desktop, name: &str) -> Option<Action> {
    let [x, y, w, h] = scene
        .ui
        .hits()
        .iter()
        .find(|h| h.action == name)
        .unwrap_or_else(|| panic!("missing {name} in {:?}", scene.ui.hits()))
        .rect;
    scene.event(app, "click", x + w / 2, y + h / 2, "")
}

fn sample() -> Desktop {
    let mut app = Desktop {
        page: Page::Overview,
        now: 10000,
        values: [
            Some(67.),
            Some(39.),
            Some(1.),
            Some(0.05),
            None,
            Some(18.),
            None,
        ],
        memory_bytes: (4 << 30, 8 << 30),
        rows: vec![
            ("z".into(), 1, 12., 2 << 30, None),
            ("a".into(), 2, 3., 4 << 30, Some(4)),
        ],
        ..Default::default()
    };
    app.record(10000, app.values);
    app
}

#[test]
fn all_pages_blit_the_mirui_frame_at_both_densities() {
    let mut app = sample();
    let mut s = Scene::default();
    for page in [
        Page::Quick,
        Page::Overview,
        Page::History,
        Page::Fps,
        Page::Settings,
        Page::Bar,
        Page::Narrow,
    ] {
        app.dispatch(Action::Open(page));
        for scale in [1, 2] {
            app.dark = scale == 2;
            app.language = if app.dark {
                Language::Chinese
            } else {
                Language::English
            };
            let bitmap = paint(&app, &mut s, scale);
            for (rgba, dst) in
                s.ui.pixels()
                    .chunks_exact(4)
                    .zip(bitmap.chunks_exact(4))
                    .step_by(311)
            {
                assert_eq!(rgba[3], 255, "{page:?} at {scale}x");
                assert_eq!(
                    dst,
                    u32::from_be_bytes([255, rgba[0], rgba[1], rgba[2]]).to_ne_bytes()
                );
            }
        }
    }
}

#[test]
fn overview_uses_latest_history_keeps_buckets_weights_and_gaps() {
    let mut app = sample();
    app.range_s = 21600;
    app.now = 11500;
    app.record(10400, [Some(23.); 7]);
    app.record(11500, [Some(90.); 7]);
    let overview = app.input();
    assert_eq!(app.activity_seconds(), 300);
    assert_eq!(overview["lines"]["cpu"][0][1], 23.);
    assert_eq!(overview["lines"]["power"][0][1], 23.);
    assert!(overview["gpu"].is_null());
    assert_eq!(overview["resources"][0]["ratio"], 0.5);
    assert_eq!(overview["resources"][1]["ratio"], Value::Null);
    assert_eq!(overview["resources"][2]["up"], "↑ 50.0 KB/s");
    app.page = Page::History;
    let history = app.input();
    assert_eq!(history["hours"], 6);
    assert_eq!(
        history["stats"],
        json!(["90.0%", "60.0%", "23.0%", "90.0%"])
    );
    assert_eq!(history["history"][0], json!([0., 60., false, 23., 90., 3]));
    app.page = Page::Quick;
    app.discontinuity();
    app.now = 16000;
    app.record(16000, app.values);
    let quick = app.input();
    assert_eq!(app.activity_seconds(), 60);
    assert_eq!(quick["lines"]["cpu"][2][2], true);
    assert_eq!(quick["lines"]["power"][2][2], true);
    assert!(quick.get("resources").is_none() && quick.get("processes").is_none());
    app.quick = Quick::Menu;
    assert!(app.input().get("lines").is_none());
    app.quick = Quick::Processes;
    app.rows
        .extend((3..9).map(|pid| ("test".into(), pid, 0., 0, None)));
    let rows = app.input()["processes"].take();
    assert_eq!(rows.as_array().unwrap().len(), 3);
    assert_eq!(rows[0], json!({"name": "z", "pid": 1, "cpu": 12.}));
    // An unrefreshed sensor window expires against the display clock.
    app.now += 60_001;
    assert_eq!(app.input()["lines"]["power"], json!([]));
}

#[test]
fn each_history_metric_and_fps_is_reachable() {
    let mut app = sample();
    app.page = Page::History;
    let mut s = Scene::default();
    for metric in 0..7 {
        paint(&app, &mut s, 1);
        let a = s.click_action(&app, Action::Compare(metric)).unwrap();
        app.dispatch(a);
        let input = app.input();
        assert_eq!(input["metric"], metric);
        assert_eq!(input["history"][0][1], json!(app.values[metric]));
    }
    let a = s.click_action(&app, Action::Open(Page::Fps)).unwrap();
    app.dispatch(a);
    assert!(app.observation.start.is_none());
    app.observation.start = Some(1000);
    app.observation.samples = vec![(1000, 30.), (2000, 45.), (9000, 75.)];
    assert_eq!(
        app.input()["fps"],
        json!([[9., 30., true], [8., 45., false], [1., 75., true]])
    );
    app.observation.start = None;
    assert_eq!(app.input()["fps"][2][0], 0.);
    assert_eq!(app.back(), Action::Open(Page::History));
}

#[test]
fn shared_sort_search_keyboard_and_scroll_use_last_hit_geometry() {
    let mut app = sample();
    let mut s = Scene::default();
    let first = paint(&app, &mut s, 1);
    let names = |scene: &Scene| {
        scene
            .ui
            .readouts()
            .iter()
            .filter(|r| matches!(r.label.as_str(), "z" | "a"))
            .map(|r| r.label.clone())
            .collect::<Vec<_>>()
    };
    assert_eq!(names(&s), ["z", "a"]);
    assert_eq!(click(&mut s, &app, "sort:bytes"), None);
    let second = paint(&app, &mut s, 1);
    assert_eq!(names(&s), ["a", "z"]);
    let [_, y, _, height] =
        s.ui.hits()
            .iter()
            .find(|h| h.action == "sort:name")
            .unwrap()
            .rect;
    let rows = ((y + height) * app.size().0 * 4) as usize;
    assert!(first[rows..] != second[rows..]);
    assert_eq!(click(&mut s, &app, "sort:bytes"), None);
    let third = paint(&app, &mut s, 1);
    // Ascending memory restores the order, but the highlighted column differs.
    assert_eq!(names(&s), ["z", "a"]);
    assert!(first[rows..] != third[rows..]);
    assert_eq!(click(&mut s, &app, "sort:cpu"), None);
    let restored = paint(&app, &mut s, 1);
    assert!(first[rows..] == restored[rows..]);
    click(&mut s, &app, "search");
    assert!(s.ui.searching());
    assert_eq!(s.event(&app, "input", 0, 0, "q"), None);
    assert_eq!(s.ui.query(), "q");
    s.event(&app, "key", 0, 0, "SelectAll");
    s.event(&app, "input", 0, 0, "中文");
    assert_eq!(s.ui.query(), "中文");
    s.event(&app, "key", 0, 0, "Escape");
    assert!(s.ui.searching());
    assert!(s.ui.query().is_empty());
    s.event(&app, "key", 0, 0, "Escape");
    assert!(!s.ui.searching());
    assert!(s.ui.query().is_empty());
    assert_eq!(s.event(&app, "input", 0, 0, "q"), Some(Action::Quit));
    app.rows
        .extend((3..50).map(|i| (i.to_string(), i, i as f32, i as u64, None)));
    let before = paint(&app, &mut s, 1);
    s.event(&app, "scroll", 0, 3, "");
    assert!(before[rows..] != paint(&app, &mut s, 1)[rows..]);
}

#[test]
fn bar_rotation_quick_mode_and_dashboard_keep_the_same_samples() {
    let mut app = sample();
    app.page = Page::Bar;
    let mut s = Scene::default();
    for (name, expected) in [
        ("rotate", Action::Open(Page::Narrow)),
        ("barMetric:cpuPercent", Action::Open(Page::Quick)),
        ("quick:processes", Action::Expand(Quick::Processes)),
        ("quick:resources", Action::Expand(Quick::Resources)),
        ("quick:menu", Action::Expand(Quick::Menu)),
        ("quick:standard", Action::Expand(Quick::Standard)),
        ("metric:cpu", Action::Open(Page::Overview)),
    ] {
        paint(&app, &mut s, 1);
        let a = click(&mut s, &app, name).unwrap();
        assert_eq!(a, expected);
        app.dispatch(a);
        assert_eq!(app.series[0].window(app.now, 60).len(), 1);
    }
    assert_eq!(app.activity_seconds(), 300);
}

#[test]
fn bar_editor_and_both_orientations_follow_the_same_selection() {
    let mut app = sample();
    let mut scene = Scene::default();
    app.page = Page::Settings;
    assert_eq!(app.input()["readings"], "custom");
    assert_eq!(app.input()["choices"].as_array().unwrap().len(), 7);
    assert_eq!(
        app.input()["barOrder"],
        json!(["cpuPercent", "memoryPercent", "download"])
    );
    for command in [
        "overlay:bar",
        "barToggle:upload",
        "barMove:3:up",
        "barToggle:gpuPercent",
        "barToggle:powerWatts",
        "dismiss",
        "page:bar",
    ] {
        paint(&app, &mut scene, 1);
        if let Some(action) = click(&mut scene, &app, command) {
            app.dispatch(action);
        }
    }
    assert_eq!(app.size(), (578, 54));
    let fields = app.input()["barFields"].clone();
    assert_eq!(fields[0]["percent"], 67.);
    assert_eq!(fields[1]["value"], "39%");
    assert_eq!(fields[2]["id"], "upload");
    assert_eq!(fields[2]["value"], "50K");
    assert_eq!(fields[3]["detail"], "1.0 MB/s");
    assert_eq!(fields[4]["value"], "—");
    assert_eq!(fields[5]["value"], "18.0 W");
    paint(&app, &mut scene, 1);
    app.dispatch(click(&mut scene, &app, "rotate").unwrap());
    assert_eq!(app.size(), (60, 434));
    assert_eq!(app.input()["barFields"], fields);
    paint(&app, &mut scene, 2);
    app.dispatch(click(&mut scene, &app, "barMetric:upload").unwrap());
    assert_eq!(app.page, Page::Quick);
    app.dispatch(app.back());
    assert_eq!(app.page, Page::Narrow);
}

#[test]
fn bar_rejects_unknown_or_out_of_bounds_edits_and_resets_to_defaults() {
    let mut app = sample();
    app.bar = BarOrder::restore("bad,download,download");
    assert_eq!(app.action("barToggle:bad"), None);
    assert_eq!(app.action("barMetric:powerWatts"), None);
    assert_eq!(app.action("barMove:0:up"), None);
    app.dispatch(Action::BarToggle(2));
    assert_eq!(app.bar.ids(), ["download"]);
    app.values[6] = Some(73.8);
    app.page = Page::Narrow;
    for index in [6, 0, 1, 4, 5, 3] {
        app.dispatch(Action::BarToggle(index));
    }
    assert_eq!(app.bar.ids().len(), 6);
    assert_eq!(app.input()["barFields"][1]["value"], "74°C");
    app.dispatch(app.action("barReset").unwrap());
    assert_eq!(app.bar.ids(), ["cpuPercent", "memoryPercent", "download"]);
}

#[test]
fn dashboard_and_quick_use_fixed_windows_independent_of_history() {
    let mut app = sample();
    app.now = 400_000;
    for age in [301, 300, 61, 60, 0] {
        app.record(app.now - age * 1000, [Some(10.); 7]);
    }
    let mut scene = Scene::default();
    for hours in [6, 24, 1] {
        app.dispatch(Action::Open(Page::History));
        paint(&app, &mut scene, 1);
        let range = click(&mut scene, &app, &format!("hours:{hours}")).unwrap();
        app.dispatch(range);
        assert_eq!(app.input()["hours"], hours);
        for (page, ages) in [
            (Page::Quick, &[60., 0.][..]),
            (Page::Overview, &[300., 61., 60., 0.][..]),
        ] {
            app.dispatch(Action::Open(page));
            paint(&app, &mut scene, 1);
            assert!(scene.input.get("minutes").is_none());
            assert!(scene.input.get("time").is_none());
            assert!(
                scene
                    .ui
                    .hits()
                    .iter()
                    .all(|h| !h.action.starts_with("minutes:"))
            );
            for cmd in ["minutes:1", "minutes:5", "minutes:15", "hours:1"] {
                assert_eq!(app.action(cmd), None);
            }
            for series in ["cpu", "gpu", "power"] {
                let actual: Vec<_> = scene.input["lines"][series]
                    .as_array()
                    .unwrap()
                    .iter()
                    .map(|point| point[0].as_f64().unwrap())
                    .collect();
                assert_eq!(actual, ages);
            }
        }
    }
}

#[test]
fn preview_does_not_change_live_palette_or_tray_until_apply() {
    let mut app = sample();
    let old = app.icon();
    let pack = peakmon_theme::parse(include_bytes!(
        "../../../../tests/contract/paper.peaktheme.json"
    ))
    .unwrap();
    app.preview = Some(pack.clone());
    app.page = Page::Settings;
    assert_eq!(app.input()["theme"], "Default");
    assert!(app.input()["themeIndex"].is_null());
    assert_eq!(app.input()["previewInstalled"], false);
    assert_eq!(app.icon(), old);
    assert_eq!(
        app.input()["previewPalette"][0]["canvas"],
        pack.light.canvas
    );
    app.dispatch(Action::Apply);
    assert_eq!(app.input()["theme"], pack.name);
    assert_eq!(app.input()["themeIndex"], 0);
    assert_eq!(
        app.input()["themeSwatches"][0],
        json!([pack.light.accent, pack.dark.accent, pack.dark.canvas])
    );
    assert_ne!(app.icon(), old);
    assert_eq!(app.input()["palette"]["accent"], pack.light.accent);
    app.dispatch(Action::Select(0));
    assert_eq!(app.input()["previewInstalled"], true);
    app.dispatch(Action::Cancel);
    app.dispatch(Action::Reset);
    assert!(app.active().is_none());
    assert_eq!(app.packs.len(), 1);
    assert_eq!(app.icon(), old);
    assert_eq!(app.series[0].window(app.now, 60).len(), 1);
}

#[test]
fn desktop_smoke_route_uses_painted_controls() {
    let mut smoke = crate::session::Smoke::default();
    let mut app = sample();
    app.page = Page::Quick;
    let mut s = Scene::default();
    for i in 1..=11 {
        app.now += 1000;
        app.record(app.now, app.values);
        paint(&app, &mut s, 1);
        let action = smoke.advance(&app, &mut s, i, app.size()).unwrap();
        if i == 11 {
            assert_eq!(action, Action::Quit)
        }
        app.dispatch(action);
    }
}

#[test]
fn manual_update_actions_follow_the_worker_result() {
    use crate::updates::Update;
    let mut app = sample();
    let mut scene = Scene::default();
    app.dispatch(Action::Open(Page::Settings));
    assert_eq!(app.input()["updateState"], "idle");
    paint(&app, &mut scene, 1);
    assert_eq!(
        click(&mut scene, &app, "update:check"),
        Some(Action::CheckUpdate)
    );

    let (send, recv) = std::sync::mpsc::channel();
    app.update = Update::Checking(recv);
    app.dispatch(Action::CheckUpdate); // A second click must keep the existing worker.
    app.tick();
    assert_eq!(app.input()["updateState"], "checking");
    send.send(Update::Available("v2.0.0-beta".into())).unwrap();
    app.tick();
    assert_eq!(app.input()["updateState"], "available");
    paint(&app, &mut scene, 1);
    assert_eq!(
        click(&mut scene, &app, "update:open"),
        Some(Action::OpenUpdate)
    );

    let (send, recv) = std::sync::mpsc::channel();
    app.update = Update::Checking(recv);
    drop(send);
    app.tick();
    assert_eq!(app.input()["updateState"], "failed");
    paint(&app, &mut scene, 1);
    assert_eq!(
        click(&mut scene, &app, "update:check"),
        Some(Action::CheckUpdate)
    );
}

#[test]
fn settings_handlers_cover_preferences_and_theme_lifecycle() {
    let mut app = sample();
    let mut scene = Scene::default();
    app.dispatch(Action::Open(Page::Settings));
    let settings = app.input();
    assert_eq!(settings["appVersion"], env!("CARGO_PKG_VERSION"));
    assert!(settings["appBuild"].is_null());
    let pack = peakmon_theme::parse(include_bytes!(
        "../../../../tests/contract/paper.peaktheme.json"
    ))
    .unwrap();
    app.packs.push(pack);
    for (name, wanted) in [
        ("appearance:light", None),
        ("appearance:dark", Some(Action::Dark)),
        ("language:ja", Some(Action::SetLanguage(Language::Japanese))),
        ("language:ko", Some(Action::SetLanguage(Language::Korean))),
        ("language:en", Some(Action::SetLanguage(Language::English))),
        ("language:zh", Some(Action::SetLanguage(Language::Chinese))),
        ("overlay:themes", None),
        ("theme:0", Some(Action::Select(0))),
        ("apply", Some(Action::Apply)),
        ("overlay:themes", None),
        ("theme:0", Some(Action::Select(0))),
        ("remove", Some(Action::Remove)),
    ] {
        paint(&app, &mut scene, 1);
        let action = click(&mut scene, &app, name);
        assert_eq!(action, wanted);
        if let Some(a) = action {
            app.dispatch(a);
        }
    }
    assert!(app.dark && app.language == Language::Chinese);
    assert!(app.selected.is_none() && app.packs.is_empty());
}

#[test]
fn language_updates_desktop_text_and_tray_together() {
    let mut app = sample();
    app.values[0] = Some(6.5);
    assert!(app.tooltip().contains("CPU 7%"));
    app.values[0] = None;
    assert!(app.tooltip().contains("CPU —"));
    app.values[0] = Some(0.);
    assert!(app.tooltip().contains("CPU 0%"));
    assert_eq!(app.action("language:unknown"), None);
    for (code, memory, tip, title) in [
        ("ja", "メモリ", "メモリ", "ダッシュボード"),
        ("ko", "메모리", "메모리", "대시보드"),
        ("zh", "内存", "内存", "仪表盘"),
        ("en", "Memory", "RAM", "Dashboard"),
    ] {
        app.dispatch(app.action(&format!("language:{code}")).unwrap());
        let overview = app.input();
        assert_eq!(overview["language"], code);
        assert_eq!(overview["resources"][0]["name"], memory);
        assert!(app.tooltip().contains(tip));
        assert!(tray_menu(app.language).contains(&(title, Action::Open(Page::Overview))));
        app.dispatch(Action::Open(Page::History));
        assert_eq!(app.input()["metrics"][1], memory);
        app.dispatch(Action::Open(Page::Overview));
    }
}

#[test]
fn tray_toggle_collapses_even_expanded_panels_and_releases_hidden_frames() {
    let mut app = sample();
    let mut scene = Scene::default();
    app.dispatch(app.toggle_quick());
    app.dispatch(Action::Expand(Quick::Processes));
    paint(&app, &mut scene, 2);
    assert_eq!(app.back(), Action::Expand(Quick::Standard));
    app.dispatch(app.toggle_quick());
    assert_eq!(app.page, Page::Hidden);
    scene.update(&app);
    assert!(scene.ui.pixels().is_empty() && scene.ui.hits().is_empty());
    app.dispatch(app.toggle_quick());
    assert_eq!(app.quick, Quick::Standard);
    paint(&app, &mut scene, 1);
}
