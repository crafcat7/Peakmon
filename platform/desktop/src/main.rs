#![cfg_attr(all(test, not(any(windows, target_os = "linux"))), allow(dead_code))]
#![cfg_attr(all(windows, not(debug_assertions)), windows_subsystem = "windows")]
#[cfg(windows)]
#[path = "../../windows/cpu.rs"]
mod cpu;
#[cfg(any(target_os = "linux", all(test, not(windows))))]
#[path = "../../linux/cpu.rs"]
#[allow(dead_code)]
mod cpu;
#[cfg(any(windows, target_os = "linux"))]
mod feed;
#[cfg(windows)]
#[path = "../../windows/host.rs"]
mod host;
#[cfg(target_os = "linux")]
#[path = "../../linux/host.rs"]
mod host;
#[cfg(any(windows, target_os = "linux", test))]
mod scene;
#[cfg(windows)]
#[path = "../../windows/sensors.rs"]
mod sensors;
#[cfg(any(target_os = "linux", all(test, not(windows))))]
#[path = "../../linux/sensors.rs"]
mod sensors;
#[cfg(any(windows, target_os = "linux", test))]
mod session;
#[cfg(any(windows, target_os = "linux", test))]
mod storage;
#[cfg(any(windows, target_os = "linux", test))]
mod updates;

#[cfg(any(windows, test))]
fn kernel_ticks(user: u64, kernel: u64, idle: u64) -> Option<peakmon_model::CpuTicks> {
    Some(peakmon_model::CpuTicks {
        user,
        system: kernel.checked_sub(idle)?,
        idle,
        nice: 0,
    })
}
#[test]
fn disjoint_windows_counters() {
    assert_eq!(kernel_ticks(100, 120, 90).unwrap().system, 30);
    assert!(kernel_ticks(100, 89, 90).is_none());
}
#[cfg(not(any(windows, target_os = "linux")))]
fn main() {
    println!("On macOS use tools/menubar.");
}

#[cfg(any(windows, target_os = "linux"))]
fn main() -> Result<(), String> {
    use peakmon_ui::Language;
    use scene::Page;
    use std::io::Read;
    let mut app = scene::Desktop {
        language: host::system_language(),
        ..Default::default()
    };
    let mut safe = false;
    let mut transient = None;
    let mut preview = None;
    let mut dark = false;
    let mut language = None;
    let mut once = false;
    let mut args = std::env::args_os().skip(1);
    while let Some(arg) = args.next() {
        match arg.to_str() {
            Some("--once") => once = true,
            Some("--dashboard") => app.page = Page::Overview,
            Some("--show") => app.page = Page::Quick,
            Some("--bar") => app.page = Page::Bar,
            Some("--dark") => dark = true,
            Some("--safe-theme") => safe = true,
            Some("--smoke") => {
                app.smoke = true;
                app.page = Page::Quick
            }
            Some("--preview") => preview = Some(args.next().ok_or("missing preview path")?),
            Some("--zh") => language = Some(Language::Chinese),
            Some("--en") => language = Some(Language::English),
            Some("--ja") => language = Some(Language::Japanese),
            Some("--ko") => language = Some(Language::Korean),
            Some("--theme") => {
                let path = args.next().ok_or("missing theme path")?;
                let mut bytes = Vec::new();
                std::fs::File::open(path)
                    .and_then(|file| {
                        file.take(peakmon_theme::LIMIT as u64 + 1)
                            .read_to_end(&mut bytes)
                    })
                    .map_err(|e| e.to_string())?;
                transient = Some(
                    peakmon_theme::parse(&bytes).map_err(|e| format!("Invalid theme: {e:?}"))?,
                );
            }
            _ => {
                return Err(
                    "Expected --once, --dashboard, --show, --bar, --dark, --zh, --en, --ja, --ko, --smoke, --safe-theme, --preview PATH or --theme PATH"
                        .to_string(),
                );
            }
        }
    }
    if once {
        if let Some(language) = language {
            app.language = language;
        }
        let mut feed = feed::Feed::default();
        feed.poll(&mut app);
        std::thread::sleep(std::time::Duration::from_secs(1));
        feed.poll(&mut app);
        println!("{}", app.tooltip());
        if app.series[0].window(app.now, 60).len() == 0 {
            return Err("CPU unavailable".into());
        }
        return Ok(());
    }
    if app.smoke && std::env::var_os("PEAKMON_DATA_DIR").is_none() {
        return Err("--smoke requires a disposable PEAKMON_DATA_DIR".into());
    }
    if !app.initialize()? {
        return if app.smoke {
            Err("profile in use".into())
        } else {
            Ok(())
        };
    }
    app.dark |= dark;
    if let Some(language) = language {
        app.language = language;
    }
    if safe {
        app.dispatch(scene::Action::Reset);
    } else if let Some(pack) = transient {
        app.selected = Some(pack.id.clone());
        app.packs.retain(|p| p.id != pack.id);
        app.packs.push(pack);
    }
    if let Some(path) = preview {
        app.load_preview(std::path::Path::new(&path));
    }
    host::run(app)
}
