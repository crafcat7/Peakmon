//! Win32 notification icon and per-monitor DPI-aware views.
//! Dispatch state changes in the message loop, outside re-entrant WndProc calls.
use crate::{feed::Feed, scene::*};
use peakmon_ui::Language;
use std::sync::atomic::{AtomicU32, Ordering};
use std::{cell::RefCell, ptr::null_mut};
use windows_sys::{
    Win32::{
        Foundation::*,
        Graphics::Gdi::*,
        System::LibraryLoader::GetModuleHandleW,
        UI::{
            Controls::{Dialogs::*, WM_MOUSELEAVE},
            HiDpi::*,
            Input::KeyboardAndMouse::{GetKeyState, TME_LEAVE, TRACKMOUSEEVENT, TrackMouseEvent},
            Shell::*,
            WindowsAndMessaging::*,
        },
    },
    core::w,
};
static PAINTS: AtomicU32 = AtomicU32::new(0);
static TASKBAR: AtomicU32 = AtomicU32::new(0);
const RESTORE: u32 = WM_APP + 3;
const TRAY: u32 = WM_APP + 1;
const COMMAND: u32 = WM_APP + 2;
const STYLE: u32 = WS_OVERLAPPED | WS_CAPTION | WS_SYSMENU | WS_MINIMIZEBOX;
thread_local! {
    static SCENE: RefCell<Scene> = RefCell::default();
    static BITMAP: RefCell<Vec<u8>> = const { RefCell::new(Vec::new()) };
}

pub fn open_release(url: &str) -> bool {
    let uri: Vec<u16> = url.encode_utf16().chain([0]).collect();
    // SAFETY: uri is a NUL-terminated UTF-16 HTTPS URL, alive throughout the call.
    let status = unsafe {
        ShellExecuteW(
            null_mut(),
            w!("open"),
            uri.as_ptr(),
            null_mut(),
            null_mut(),
            SW_SHOWNORMAL,
        )
    };
    status as isize > 32
}

fn scale(window: HWND) -> f64 {
    unsafe { GetDpiForWindow(window).max(96) as f64 / 96. }
}
fn top_down_bitmap(w: i32, h: i32) -> BITMAPINFO {
    BITMAPINFO {
        bmiHeader: BITMAPINFOHEADER {
            biSize: size_of::<BITMAPINFOHEADER>() as u32,
            biWidth: w,
            biHeight: -h,
            biPlanes: 1,
            biBitCount: 32,
            biCompression: BI_RGB,
            ..Default::default()
        },
        ..Default::default()
    }
}

// GDI presents one top-down frame. Do not select fonts, pens or brushes here.
const ANIMATE: usize = 2;
fn paint(window: HWND) {
    let ratio = scale(window);
    let factor = ratio.ceil().min(2.) as i32;
    unsafe {
        let mut meta = PAINTSTRUCT::default();
        let dc = BeginPaint(window, &mut meta);
        let mut bounds = RECT::default();
        GetClientRect(window, &mut bounds);
        let logical = |x: i32| (x as f64 / ratio).round() as i32;
        let (width, height) = (logical(bounds.right), logical(bounds.bottom));
        let (w, h) = (width * factor, height * factor);
        if w > 0 && h > 0 && i64::from(w) * i64::from(h) <= 32 * 1024 * 1024 {
            BITMAP.with_borrow_mut(|pixels| {
                pixels.resize((w * h * 4) as usize, 0);
                if !SCENE.with_borrow_mut(|scene| scene.write(width, height, factor, pixels)) {
                    return;
                }
                if ratio != f64::from(factor) {
                    SetStretchBltMode(dc, HALFTONE);
                    SetBrushOrgEx(dc, 0, 0, null_mut());
                }
                if StretchDIBits(
                    dc,
                    0,
                    0,
                    bounds.right,
                    bounds.bottom,
                    0,
                    0,
                    w,
                    h,
                    pixels.as_ptr().cast(),
                    &top_down_bitmap(w, h),
                    DIB_RGB_COLORS,
                    SRCCOPY,
                ) > 0
                {
                    PAINTS.fetch_add(1, Ordering::Relaxed);
                }
            });
        }
        EndPaint(window, &meta);
        if SCENE.with_borrow(Scene::animating) {
            SetTimer(window, ANIMATE, 16, None);
        }
    }
}

unsafe extern "system" fn procedure(hwnd: HWND, msg: u32, w: WPARAM, l: LPARAM) -> LRESULT {
    unsafe {
        match msg {
            m if m != 0 && m == TASKBAR.load(Ordering::Relaxed) => {
                PostMessageW(hwnd, RESTORE, 0, 0);
            }
            WM_PAINT => paint(hwnd),
            WM_ERASEBKGND => return 1,
            WM_CLOSE => {
                PostMessageW(hwnd, COMMAND, 0, 0);
            }
            TRAY => match l as u32 {
                WM_LBUTTONUP => {
                    PostMessageW(hwnd, COMMAND, 1, 0);
                }
                WM_RBUTTONUP => {
                    PostMessageW(hwnd, COMMAND, 2, 0);
                }
                _ => {}
            },
            WM_DPICHANGED => {
                let r = &*(l as *const RECT);
                SetWindowPos(
                    hwnd,
                    null_mut(),
                    r.left,
                    r.top,
                    r.right - r.left,
                    r.bottom - r.top,
                    SWP_NOZORDER | SWP_NOACTIVATE,
                );
                InvalidateRect(hwnd, std::ptr::null(), 0);
            }
            WM_DESTROY => PostQuitMessage(0),
            _ => return DefWindowProcW(hwnd, msg, w, l),
        }
    }
    0
}
fn notify(hwnd: HWND, action: u32, app: &Desktop) -> bool {
    let mut info = NOTIFYICONDATAW {
        cbSize: std::mem::size_of::<NOTIFYICONDATAW>() as u32,
        hWnd: hwnd,
        uID: 1,
        uCallbackMessage: TRAY,
        uFlags: NIF_MESSAGE | NIF_ICON | NIF_TIP,
        ..Default::default()
    };
    for (dst, src) in info.szTip[..127]
        .iter_mut()
        .zip(app.tooltip().encode_utf16())
    {
        *dst = src
    }
    let mut and = [0u8; 128];
    let pixels = app.icon();
    // CreateIcon expects one transparency bit per pixel, most significant first.
    for (mask, group) in and.iter_mut().zip(pixels.chunks_exact(8)) {
        *mask = group
            .iter()
            .fold(0, |bits, &p| (bits << 1) | u8::from(p == 0));
    }
    unsafe {
        let icon = CreateIcon(
            null_mut(),
            32,
            32,
            1,
            32,
            and.as_ptr(),
            pixels.as_ptr().cast(),
        );
        info.hIcon = if icon.is_null() {
            LoadIconW(null_mut(), IDI_APPLICATION)
        } else {
            icon
        };
        let ok = Shell_NotifyIconW(action, &info) != 0;
        if !icon.is_null() {
            DestroyIcon(icon);
        }
        ok
    }
}
fn choose(hwnd: HWND) -> Option<std::path::PathBuf> {
    use std::os::windows::ffi::OsStringExt;
    let mut buf = vec![0u16; 32768];
    let mut dialog = OPENFILENAMEW {
        lStructSize: size_of::<OPENFILENAMEW>() as u32,
        hwndOwner: hwnd,
        lpstrFile: buf.as_mut_ptr(),
        nMaxFile: buf.len() as u32,
        lpstrFilter: w!("Peakmon (*.peaktheme.json)\0*.peaktheme.json\0"),
        Flags: OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR | OFN_EXPLORER,
        ..Default::default()
    };
    if unsafe { GetOpenFileNameW(&mut dialog) } == 0 {
        return None;
    }
    let n = buf.iter().position(|c| *c == 0)?;
    Some(std::ffi::OsString::from_wide(&buf[..n]).into())
}
pub fn system_language() -> Language {
    use windows_sys::Win32::{
        Globalization::GetUserDefaultUILanguage,
        System::SystemServices::{LANG_CHINESE, LANG_JAPANESE, LANG_KOREAN},
    };
    // The low ten bits of a LANGID identify the primary language.
    match u32::from(unsafe { GetUserDefaultUILanguage() }) & 0x3ff {
        LANG_CHINESE => Language::Chinese,
        LANG_JAPANESE => Language::Japanese,
        LANG_KOREAN => Language::Korean,
        _ => Language::English,
    }
}

fn menu(hwnd: HWND, language: Language) -> Option<Action> {
    unsafe {
        let menu = CreatePopupMenu();
        if menu.is_null() {
            return Some(Action::Open(Page::Overview));
        }
        let [quick, dashboard, settings, bar, quit] = tray_menu(language);
        let items = [dashboard, quick, bar, settings, quit];
        for (i, &(label, _)) in items.iter().enumerate() {
            let label: Vec<u16> = label.encode_utf16().chain([0]).collect();
            AppendMenuW(menu, MF_STRING, i + 1, label.as_ptr());
        }
        let mut p = POINT::default();
        GetCursorPos(&mut p);
        SetForegroundWindow(hwnd);
        let id = TrackPopupMenu(
            menu,
            TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON,
            p.x,
            p.y,
            0,
            hwnd,
            null_mut(),
        );
        PostMessageW(hwnd, WM_NULL, 0, 0);
        DestroyMenu(menu);
        items.get((id as usize).wrapping_sub(1)).map(|item| item.1)
    }
}
fn present(hwnd: HWND, app: &Desktop) {
    let page = app.page;
    unsafe {
        if page == Page::Hidden {
            ShowWindow(hwnd, SW_HIDE);
            BITMAP.set(Vec::new());
            return;
        }
        let (w, h) = app.size();
        let overlay = page.overlay();
        let style = if overlay { WS_POPUP } else { STYLE };
        let mut p = POINT::default();
        GetCursorPos(&mut p);
        let mut icon = RECT::default();
        let id = NOTIFYICONIDENTIFIER {
            cbSize: size_of::<NOTIFYICONIDENTIFIER>() as u32,
            hWnd: hwnd,
            uID: 1,
            ..Default::default()
        };
        if overlay && Shell_NotifyIconGetRect(&id, &mut icon) >= 0 {
            p.x = (icon.left + icon.right) / 2;
            p.y = (icon.top + icon.bottom) / 2;
        }
        let monitor = MonitorFromPoint(p, MONITOR_DEFAULTTONEAREST);
        let mut info = MONITORINFO {
            cbSize: std::mem::size_of::<MONITORINFO>() as u32,
            ..Default::default()
        };
        GetMonitorInfoW(monitor, &mut info);
        let area = info.rcWork;
        SetWindowLongPtrW(hwnd, GWL_STYLE, style as isize);
        // Move into the target monitor first so GetDpiForWindow follows the tray.
        SetWindowPos(
            hwnd,
            null_mut(),
            p.x,
            p.y,
            0,
            0,
            SWP_NOSIZE | SWP_NOACTIVATE | SWP_NOZORDER,
        );
        let scale = scale(hwnd);
        let mut r = RECT {
            right: (w as f64 * scale) as i32,
            bottom: (h as f64 * scale) as i32,
            ..Default::default()
        };
        AdjustWindowRectExForDpi(&mut r, style, 0, 0, GetDpiForWindow(hwnd));
        let (w, h) = (r.right - r.left, r.bottom - r.top);
        let (x, y) = if overlay {
            (
                (p.x - w / 2).min(area.right - w - 6).max(area.left + 6),
                (p.y - h - 8).min(area.bottom - h - 6).max(area.top + 6),
            )
        } else {
            (
                (area.left + area.right - w) / 2,
                (area.top + area.bottom - h) / 2,
            )
        };
        SetWindowPos(
            hwnd,
            if overlay {
                HWND_TOPMOST
            } else {
                HWND_NOTOPMOST
            },
            x,
            y,
            w,
            h,
            SWP_FRAMECHANGED | SWP_SHOWWINDOW,
        );
        ShowWindow(hwnd, SW_RESTORE);
        SetForegroundWindow(hwnd);
    }
}
pub fn run(mut app: Desktop) -> Result<(), String> {
    let mut feed = Feed::default();
    let mut smoke = crate::session::Smoke::default();
    let mut result = Ok(());
    feed.poll(&mut app);
    unsafe {
        SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
        let instance = GetModuleHandleW(std::ptr::null());
        let class = WNDCLASSW {
            hInstance: instance,
            // Resource 1 is the static application icon. The notification icon stays live.
            hIcon: LoadIconW(instance, std::ptr::without_provenance(1)),
            lpfnWndProc: Some(procedure),
            lpszClassName: w!("Peakmon2Host"),
            hCursor: LoadCursorW(null_mut(), IDC_ARROW),
            ..Default::default()
        };
        if RegisterClassW(&class) == 0 {
            return Err("Could not register Peakmon window".into());
        }
        let hwnd = CreateWindowExW(
            0,
            class.lpszClassName,
            w!("Peakmon"),
            STYLE,
            CW_USEDEFAULT,
            CW_USEDEFAULT,
            336,
            332,
            null_mut(),
            null_mut(),
            instance,
            std::ptr::null(),
        );
        if hwnd.is_null() {
            return Err("Could not create Peakmon window".into());
        }
        TASKBAR.store(
            RegisterWindowMessageW(w!("TaskbarCreated")),
            Ordering::Relaxed,
        );
        let mut tray = notify(hwnd, NIM_ADD, &app);
        let mut testing_restore = app.smoke && tray;
        if testing_restore {
            // Exercise the actual TaskbarCreated path, without closing Explorer.
            notify(hwnd, NIM_DELETE, &app);
            tray = false;
            PostMessageW(hwnd, TASKBAR.load(Ordering::Relaxed), 0, 0);
        }
        if !tray && app.page == Page::Hidden {
            app.page = Page::Overview
        }
        SCENE.with_borrow_mut(|scene| scene.update(&app));
        present(hwnd, &app);
        let timer = SetTimer(hwnd, 1, 1000, None);
        if timer == 0 {
            notify(hwnd, NIM_DELETE, &app);
            DestroyWindow(hwnd);
            return Err("Windows could not create the sampling timer".into());
        }
        let mut msg = MSG::default();
        let mut surrogate: Option<u16> = None;
        while GetMessageW(&mut msg, null_mut(), 0, 0) > 0 {
            let event = |kind: &str, x, y, text: &str| {
                SCENE.with_borrow_mut(|s| s.event(&app, kind, x, y, text))
            };
            let mut refresh = false;
            let command = match msg.message {
                WM_TIMER if msg.wParam == ANIMATE => {
                    KillTimer(hwnd, ANIMATE);
                    None
                }
                WM_TIMER if msg.wParam == timer => {
                    if testing_restore {
                        result = Err("No TaskbarCreated notification".into());
                        break;
                    }
                    refresh = true;
                    feed.poll(&mut app);
                    tray = notify(hwnd, if tray { NIM_MODIFY } else { NIM_ADD }, &app);
                    if app.smoke {
                        let mut bounds = RECT::default();
                        GetClientRect(hwnd, &mut bounds);
                        let unit = |x: i32| (x as f64 / scale(hwnd)).round() as i32;
                        let size = (unit(bounds.right), unit(bounds.bottom));
                        match SCENE.with_borrow_mut(|scene| {
                            smoke.advance(&app, scene, PAINTS.load(Ordering::Relaxed) as u64, size)
                        }) {
                            Ok(a) => Some(a),
                            Err(e) => {
                                result = Err(e);
                                break;
                            }
                        }
                    } else {
                        None
                    }
                }
                WM_KEYDOWN => {
                    let key = match msg.wParam {
                        27 => "Escape",
                        13 => "Enter",
                        8 => "Backspace",
                        9 if GetKeyState(16) < 0 => "ShiftTab",
                        9 => "Tab",
                        37 => "ArrowLeft",
                        38 => "ArrowUp",
                        39 => "ArrowRight",
                        40 => "ArrowDown",
                        46 => "Delete",
                        36 => "Home",
                        35 => "End",
                        65 if GetKeyState(17) < 0 => "SelectAll",
                        _ => {
                            TranslateMessage(&msg);
                            DispatchMessageW(&msg);
                            continue;
                        }
                    };
                    event("key", 0, 0, key)
                }
                WM_CHAR => {
                    let unit = msg.wParam as u16;
                    if (0xd800..=0xdbff).contains(&unit) {
                        surrogate = Some(unit);
                        continue;
                    }
                    let Some(Ok(ch)) =
                        char::decode_utf16(surrogate.take().into_iter().chain([unit])).next()
                    else {
                        continue;
                    };
                    if ch.is_control() {
                        continue;
                    }
                    event("input", 0, 0, ch.encode_utf8(&mut [0; 4]))
                }
                WM_MOUSEWHEEL => {
                    let units = (msg.wParam >> 16) as i16;
                    event("scroll", 0, -i32::from(units.signum()) * 3, "")
                }
                WM_MOUSELEAVE => event("leave", 0, 0, ""),
                COMMAND if msg.wParam == 2 => menu(hwnd, app.language),
                COMMAND if msg.wParam == 1 => Some(app.toggle_quick()),
                COMMAND => Some(Action::Open(Page::Hidden)),
                WM_LBUTTONDOWN => {
                    let dpi = scale(hwnd);
                    let pos = |v: isize| (f64::from(v as i16) / dpi) as i32;
                    if SCENE.with_borrow(|s| s.draggable(pos(msg.lParam), pos(msg.lParam >> 16))) {
                        let xy = i32::from(msg.pt.x as u16) | ((msg.pt.y as u16 as i32) << 16);
                        SendMessageW(hwnd, WM_NCLBUTTONDOWN, HTCAPTION as usize, xy as isize);
                    } else {
                        DispatchMessageW(&msg);
                    }
                    continue;
                }
                WM_MOUSEMOVE | WM_LBUTTONUP => {
                    let kind = if msg.message == WM_LBUTTONUP {
                        "click"
                    } else {
                        let mut track = TRACKMOUSEEVENT {
                            cbSize: size_of::<TRACKMOUSEEVENT>() as u32,
                            dwFlags: TME_LEAVE,
                            hwndTrack: hwnd,
                            dwHoverTime: 0,
                        };
                        TrackMouseEvent(&mut track);
                        "hover"
                    };
                    let r = scale(hwnd);
                    let pos = |x: isize| (f64::from(x as i16) / r) as i32;
                    event(kind, pos(msg.lParam), pos(msg.lParam >> 16), "")
                }
                RESTORE => {
                    tray = notify(hwnd, NIM_ADD, &app);
                    if testing_restore && !tray {
                        result = Err("Could not recreate tray icon".into());
                        break;
                    }
                    testing_restore = false;
                    None
                }
                _ => {
                    TranslateMessage(&msg);
                    DispatchMessageW(&msg);
                    continue;
                }
            };
            if command == Some(Action::Quit) {
                break;
            }
            let previous = app.page;
            let previous_size = app.size();
            if command == Some(Action::Import) {
                if let Some(path) = choose(hwnd) {
                    app.load_preview(&path);
                }
            } else if let Some(a) = command {
                app.dispatch(a);
                if matches!(a, Action::SetLanguage(_)) && tray {
                    tray = notify(hwnd, NIM_MODIFY, &app);
                }
            }
            if !tray && app.page == Page::Hidden {
                if previous == Page::Overview {
                    break;
                }
                app.page = Page::Overview;
            }
            if refresh || command.is_some() {
                SCENE.with_borrow_mut(|scene| scene.update(&app));
            }
            if std::mem::take(&mut app.reactivate)
                || previous_size != app.size()
                || (previous != app.page && (previous.overlay() || app.page.overlay()))
            {
                present(hwnd, &app)
            }
            if app.page != Page::Hidden {
                InvalidateRect(hwnd, std::ptr::null(), 0);
            }
        }
        KillTimer(hwnd, ANIMATE);
        KillTimer(hwnd, timer);
        notify(hwnd, NIM_DELETE, &app);
        DestroyWindow(hwnd);
    }
    result
}
