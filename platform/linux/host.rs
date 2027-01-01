//! GTK 4 main thread and StatusNotifierItem. Tray callbacks post actions only.
//! The narrow C surface keeps cross-target checks independent of a host GTK SDK.
use crate::{feed::Feed, scene::*};
use ksni::blocking::TrayMethods;
use peakmon_ui::Language;
use std::{
    cell::{Cell, RefCell},
    ffi::{CStr, CString, c_char, c_void},
    ptr::null_mut,
    sync::mpsc::{Sender, channel},
};
type Ptr = *mut c_void;
#[link(name = "gtk-4")]
unsafe extern "C" {
    fn gtk_init_check() -> i32;
    fn gtk_window_new() -> Ptr;
    fn gtk_native_get_surface(native: Ptr) -> Ptr;
    fn gtk_event_controller_get_current_event_device(controller: Ptr) -> Ptr;
    fn gtk_event_controller_get_current_event_time(controller: Ptr) -> u32;
    fn gdk_toplevel_begin_move(
        surface: Ptr,
        device: Ptr,
        button: i32,
        x: f64,
        y: f64,
        timestamp: u32,
    );
    fn gtk_window_set_title(w: Ptr, s: *const c_char);
    fn gtk_window_set_icon_name(w: Ptr, name: *const c_char);
    fn gtk_widget_get_display(w: Ptr) -> Ptr;
    fn gtk_icon_theme_get_for_display(display: Ptr) -> Ptr;
    fn gtk_icon_theme_add_search_path(theme: Ptr, path: *const c_char);
    fn gtk_window_set_child(w: Ptr, c: Ptr);
    fn gtk_window_set_resizable(w: Ptr, b: i32);
    fn gtk_window_set_decorated(w: Ptr, b: i32);
    fn gtk_window_set_default_size(w: Ptr, x: i32, y: i32);
    fn gtk_file_chooser_native_new(
        title: *const c_char,
        parent: Ptr,
        action: i32,
        accept: *const c_char,
        cancel: *const c_char,
    ) -> Ptr;
    fn gtk_file_chooser_get_file(chooser: Ptr) -> Ptr;
    fn gtk_native_dialog_show(dialog: Ptr);
    fn gtk_native_dialog_destroy(dialog: Ptr);
    fn gtk_window_present(w: Ptr);
    fn gtk_window_destroy(w: Ptr);
    fn gtk_widget_set_visible(w: Ptr, b: i32);
    fn gtk_widget_queue_draw(w: Ptr);
    fn gtk_widget_get_scale_factor(w: Ptr) -> i32;
    fn gtk_widget_set_size_request(w: Ptr, x: i32, y: i32);
    fn gtk_drawing_area_new() -> Ptr;
    fn gtk_drawing_area_set_draw_func(
        w: Ptr,
        draw: unsafe extern "C" fn(Ptr, Ptr, i32, i32, Ptr),
        data: Ptr,
        destroy: Ptr,
    );
    fn gtk_gesture_click_new() -> Ptr;
    fn gtk_event_controller_key_new() -> Ptr;
    fn gtk_event_controller_motion_new() -> Ptr;
    fn gtk_event_controller_scroll_new(flags: u32) -> Ptr;
    fn gtk_im_multicontext_new() -> Ptr;
    fn gtk_im_context_set_client_widget(im: Ptr, widget: Ptr);
    fn gtk_im_context_focus_in(im: Ptr);
    fn gtk_im_context_focus_out(im: Ptr);
    fn gtk_im_context_reset(im: Ptr);
    fn gtk_event_controller_key_set_im_context(controller: Ptr, im: Ptr);
    fn gtk_im_context_get_preedit_string(
        im: Ptr,
        text: *mut *mut c_char,
        attrs: *mut Ptr,
        cursor: *mut i32,
    );
    fn gdk_keyval_to_unicode(keyval: u32) -> u32;
    fn gtk_widget_add_controller(w: Ptr, c: Ptr);
}
#[link(name = "gobject-2.0")]
unsafe extern "C" {
    fn g_signal_connect_data(
        instance: Ptr,
        name: *const c_char,
        handler: *const (),
        data: Ptr,
        destroy: Ptr,
        flags: u32,
    ) -> usize;
    fn g_object_unref(obj: Ptr);
}
#[link(name = "gio-2.0")]
unsafe extern "C" {
    fn g_app_info_launch_default_for_uri(uri: *const c_char, context: Ptr, error: Ptr) -> i32;
    fn g_dbus_proxy_new_for_bus_sync(
        bus: i32,
        flags: u32,
        info: Ptr,
        name: *const c_char,
        path: *const c_char,
        interface: *const c_char,
        cancel: Ptr,
        error: Ptr,
    ) -> Ptr;
    fn g_dbus_proxy_get_cached_property(proxy: Ptr, property: *const c_char) -> Ptr;
    fn g_file_get_path(file: Ptr) -> *mut c_char;
}
#[link(name = "glib-2.0")]
unsafe extern "C" {
    fn g_set_prgname(name: *const c_char);
    fn g_free(ptr: Ptr);
    fn g_variant_get_boolean(value: Ptr) -> i32;
    fn g_variant_is_of_type(value: Ptr, ty: *const c_char) -> i32;
    fn g_variant_unref(value: Ptr);
    fn g_main_context_iteration(ctx: Ptr, block: i32) -> i32;
    fn g_main_context_wakeup(ctx: Ptr);
    fn g_timeout_add(ms: u32, tick: extern "C" fn(Ptr) -> i32, data: Ptr) -> u32;
    fn g_source_remove(id: u32) -> i32;
}
#[link(name = "cairo")]
unsafe extern "C" {
    fn cairo_image_surface_create(format: i32, width: i32, height: i32) -> Ptr;
    fn cairo_image_surface_get_data(surface: Ptr) -> *mut u8;
    fn cairo_image_surface_get_stride(surface: Ptr) -> i32;
    fn cairo_surface_flush(surface: Ptr);
    fn cairo_surface_mark_dirty(surface: Ptr);
    fn cairo_surface_set_device_scale(surface: Ptr, x: f64, y: f64);
    fn cairo_surface_destroy(surface: Ptr);
    fn cairo_set_source_surface(cr: Ptr, surface: Ptr, x: f64, y: f64);
    fn cairo_paint(cr: Ptr);
}

pub fn open_release(url: &str) -> bool {
    let Ok(uri) = CString::new(url) else {
        return false;
    };
    // SAFETY: uri is valid for the call and both optional arguments can be null.
    unsafe { g_app_info_launch_default_for_uri(uri.as_ptr(), null_mut(), null_mut()) != 0 }
}

enum Message {
    Tick,
    Toggle,
    Command(Action),
    Input(&'static str, i32, i32, String),
    Redraw,
    Chosen(Option<std::path::PathBuf>),
    Tray(bool),
    Close,
}
pub fn system_language() -> Language {
    let locale = ["LC_ALL", "LC_MESSAGES", "LANG"]
        .into_iter()
        .filter_map(|name| std::env::var(name).ok())
        .find(|value| !value.is_empty())
        .unwrap_or_default();
    Language::from_code(&locale)
}

struct Tray {
    send: Sender<Message>,
    tip: String,
    icon: [u32; 1024],
    language: Language,
}
impl Tray {
    fn post(&self, msg: Message) {
        let _ = self.send.send(msg);
        unsafe { g_main_context_wakeup(null_mut()) }
    }
}
impl ksni::Tray for Tray {
    fn id(&self) -> String {
        "peakmon2".into()
    }
    fn title(&self) -> String {
        self.tip.clone()
    }
    fn icon_pixmap(&self) -> Vec<ksni::Icon> {
        vec![ksni::Icon {
            width: 32,
            height: 32,
            data: self.icon.iter().flat_map(|c| c.to_be_bytes()).collect(),
        }]
    }
    fn tool_tip(&self) -> ksni::ToolTip {
        ksni::ToolTip {
            title: self.tip.clone(),
            ..Default::default()
        }
    }
    fn activate(&mut self, _: i32, _: i32) {
        self.post(Message::Toggle)
    }
    fn watcher_offline(&self, _: ksni::OfflineReason) -> bool {
        self.post(Message::Tray(false));
        true
    }
    fn watcher_online(&self) {
        self.post(Message::Tray(true))
    }
    fn menu(&self) -> Vec<ksni::MenuItem<Self>> {
        use ksni::menu::StandardItem;
        tray_menu(self.language)
            .into_iter()
            .map(|(label, a)| {
                StandardItem {
                    label: label.into(),
                    activate: Box::new(move |tray: &mut Tray| tray.post(Message::Command(a))),
                    ..Default::default()
                }
                .into()
            })
            .collect()
    }
}
// GTK callbacks borrow the channel and scene on the main thread until window destruction.
struct Context {
    send: Sender<Message>,
    scene: RefCell<Scene>,
    window: Ptr,
    animation: Cell<u32>,
    paints: Cell<(u64, i32, i32)>,
}
fn post(data: Ptr, msg: Message) {
    let context = unsafe { &*data.cast::<Context>() };
    let _ = context.send.send(msg);
}
extern "C" fn tick(data: Ptr) -> i32 {
    post(data, Message::Tick);
    1
}
extern "C" fn press(gesture: Ptr, _: i32, x: f64, y: f64, data: Ptr) {
    let context = unsafe { &*data.cast::<Context>() };
    if context.scene.borrow().draggable(x as i32, y as i32) {
        unsafe {
            let surface = gtk_native_get_surface(context.window);
            let device = gtk_event_controller_get_current_event_device(gesture);
            if !surface.is_null() && !device.is_null() {
                gdk_toplevel_begin_move(
                    surface,
                    device,
                    1,
                    x,
                    y,
                    gtk_event_controller_get_current_event_time(gesture),
                );
            }
        }
        return;
    }
    post(
        data,
        Message::Input("click", x as i32, y as i32, String::new()),
    )
}
extern "C" fn motion(_: Ptr, x: f64, y: f64, data: Ptr) {
    post(
        data,
        Message::Input("hover", x as i32, y as i32, String::new()),
    )
}
extern "C" fn leave(_: Ptr, data: Ptr) {
    post(data, Message::Input("leave", 0, 0, String::new()))
}
extern "C" fn scroll(_: Ptr, _: f64, dy: f64, data: Ptr) -> i32 {
    if dy != 0. {
        post(
            data,
            Message::Input(
                "scroll",
                0,
                (dy * 3.).round().clamp(-20., 20.) as i32,
                String::new(),
            ),
        )
    }
    1
}
extern "C" fn animate(data: Ptr) -> i32 {
    unsafe { &*data.cast::<Context>() }.animation.set(0);
    post(data, Message::Redraw);
    0
}
extern "C" fn commit(_: Ptr, text: *const c_char, data: Ptr) {
    if !text.is_null() {
        let text = unsafe { CStr::from_ptr(text) }
            .to_string_lossy()
            .into_owned();
        post(data, Message::Input("input", 0, 0, text));
    }
}
extern "C" fn preedit(im: Ptr, data: Ptr) {
    unsafe {
        let mut text = null_mut();
        gtk_im_context_get_preedit_string(im, &mut text, null_mut(), null_mut());
        if !text.is_null() {
            post(
                data,
                Message::Input(
                    "marked",
                    0,
                    0,
                    CStr::from_ptr(text).to_string_lossy().into_owned(),
                ),
            );
            g_free(text.cast());
        }
    }
}
extern "C" fn close(_: Ptr, data: Ptr) -> i32 {
    post(data, Message::Close);
    1
}
extern "C" fn key(_: Ptr, k: u32, _: u32, mods: u32, data: Ptr) -> i32 {
    let key = match k {
        0xff1b => "Escape",
        0xff0d | 0xff8d => "Enter",
        0xff08 => "Backspace",
        0xff09 => "Tab",
        0xfe20 => "ShiftTab",
        0xff53 => "ArrowRight",
        0xff54 => "ArrowDown",
        0xff51 => "ArrowLeft",
        0xff52 => "ArrowUp",
        0xffff => "Delete",
        0xff50 => "Home",
        0xff57 => "End",
        0x61 if mods & 4 != 0 => "SelectAll",
        _ => {
            if mods & (4 | 8) != 0 {
                return 0;
            }
            let Some(ch) =
                char::from_u32(unsafe { gdk_keyval_to_unicode(k) }).filter(|c| !c.is_control())
            else {
                return 0;
            };
            post(data, Message::Input("input", 0, 0, ch.to_string()));
            return 1;
        }
    };
    post(data, Message::Input("key", 0, 0, key.to_owned()));
    1
}
extern "C" fn chosen(dialog: Ptr, response: i32, data: Ptr) {
    use std::{ffi::OsStr, os::unix::ffi::OsStrExt, path::PathBuf};
    let mut path = None;
    unsafe {
        if response == -3 {
            let file = gtk_file_chooser_get_file(dialog);
            if !file.is_null() {
                let c = g_file_get_path(file);
                if !c.is_null() {
                    path = Some(PathBuf::from(OsStr::from_bytes(
                        CStr::from_ptr(c).to_bytes(),
                    )));
                    g_free(c.cast())
                }
                g_object_unref(file);
            }
        }
    }
    post(data, Message::Chosen(path));
}
// GTK may retain the source after this callback. Render into Cairo-owned
// storage and release just our reference after handing the image to Cairo.
unsafe extern "C" fn draw(widget: Ptr, cr: Ptr, width: i32, height: i32, data: Ptr) {
    const CAIRO_FORMAT_RGB24: i32 = 1;
    unsafe {
        let ctx = &*data.cast::<Context>();
        let factor = gtk_widget_get_scale_factor(widget).clamp(1, 2);
        let (w, h) = (width * factor, height * factor);
        if w <= 0 || h <= 0 || i64::from(w) * i64::from(h) > 32 * 1024 * 1024 {
            return;
        }
        let surface = cairo_image_surface_create(CAIRO_FORMAT_RGB24, w, h);
        cairo_surface_flush(surface);
        let ptr = cairo_image_surface_get_data(surface);
        if !ptr.is_null()
            && cairo_image_surface_get_stride(surface) == w * 4
            && ctx.scene.borrow_mut().write(
                width,
                height,
                factor,
                std::slice::from_raw_parts_mut(ptr, (w * h * 4) as usize),
            )
        {
            cairo_surface_mark_dirty(surface);
            cairo_surface_set_device_scale(surface, factor.into(), factor.into());
            cairo_set_source_surface(cr, surface, 0., 0.);
            cairo_paint(cr);
            ctx.paints.set((ctx.paints.get().0 + 1, width, height));
            if ctx.animation.get() == 0 && ctx.scene.borrow().animating() {
                ctx.animation.set(g_timeout_add(16, animate, data));
            }
        }
        cairo_surface_destroy(surface);
    }
}
// The watcher can be running without an actual tray host. GIO maintains its
// property cache from owner and PropertiesChanged signals on the GTK thread.
struct Watcher(Ptr);
impl Watcher {
    fn new() -> Self {
        Self(unsafe {
            g_dbus_proxy_new_for_bus_sync(
                2,
                4,
                null_mut(),
                c"org.kde.StatusNotifierWatcher".as_ptr(),
                c"/StatusNotifierWatcher".as_ptr(),
                c"org.kde.StatusNotifierWatcher".as_ptr(),
                null_mut(),
                null_mut(),
            )
        })
    }
    fn has_host(&self) -> bool {
        if self.0.is_null() {
            return false;
        }
        unsafe {
            let prop = g_dbus_proxy_get_cached_property(
                self.0,
                c"IsStatusNotifierHostRegistered".as_ptr(),
            );
            if prop.is_null() {
                return false;
            }
            let ok =
                g_variant_is_of_type(prop, c"b".as_ptr()) != 0 && g_variant_get_boolean(prop) != 0;
            g_variant_unref(prop);
            ok
        }
    }
}
impl Drop for Watcher {
    fn drop(&mut self) {
        if !self.0.is_null() {
            unsafe { g_object_unref(self.0) }
        }
    }
}
pub fn run(mut app: Desktop) -> Result<(), String> {
    // Match the desktop file even when the binary is launched via a symlink.
    let app_id = c"peakmon-desktop";
    unsafe { g_set_prgname(app_id.as_ptr()) }
    if unsafe { gtk_init_check() } == 0 {
        return Err("GTK could not open a display. Use --once for a headless reading.".into());
    }
    let (send, rx) = channel();
    let mut feed = Feed::default();
    feed.poll(&mut app);
    let tray = Tray {
        send: send.clone(),
        tip: app.tooltip(),
        icon: app.icon(),
        language: app.language,
    }
    .assume_sni_available(true)
    .spawn()
    .ok();
    let watcher = Watcher::new();
    let mut registered = tray.is_some();
    let mut online = registered && watcher.has_host();
    let trace = std::env::var_os("PEAKMON_WINDOW_CHECK").is_some();
    let mut smoke = crate::session::Smoke::default();
    let mut result = Ok(());
    if !online && app.page == Page::Hidden {
        app.page = Page::Overview
    }
    let win = unsafe { gtk_window_new() };
    let mut context = Box::new(Context {
        window: win,
        send,
        scene: RefCell::default(),
        animation: Cell::new(0),
        paints: Default::default(),
    });
    let data = (&raw mut *context).cast();
    // An unpacked release has its own share/ tree. Installed copies use GTK's
    // normal theme search paths, and the standalone binary needs no assets.
    let packaged_icons = std::env::current_exe()
        .ok()
        .map(|exe| exe.with_file_name("share").join("icons"))
        .filter(|dir| {
            dir.join("hicolor/scalable/apps/peakmon-desktop.svg")
                .is_file()
        })
        .and_then(|dir| CString::new(dir.as_os_str().as_encoded_bytes()).ok());
    // Pointers stay on this thread. The timer is removed before dropping context.
    unsafe {
        let area = gtk_drawing_area_new();
        gtk_window_set_title(win, c"Peakmon".as_ptr());
        if let Some(dir) = packaged_icons {
            let theme = gtk_icon_theme_get_for_display(gtk_widget_get_display(win));
            gtk_icon_theme_add_search_path(theme, dir.as_ptr());
        }
        gtk_window_set_icon_name(win, app_id.as_ptr());
        gtk_window_set_resizable(win, 0);
        gtk_window_set_child(win, area);
        gtk_drawing_area_set_draw_func(area, draw, data, null_mut());
        let gesture = gtk_gesture_click_new();
        let keyboard = gtk_event_controller_key_new();
        let mouse = gtk_event_controller_motion_new();
        let wheel = gtk_event_controller_scroll_new(1); // GTK_EVENT_CONTROLLER_SCROLL_VERTICAL
        let im = gtk_im_multicontext_new();
        gtk_im_context_set_client_widget(im, area);
        let mut typing = false;
        g_signal_connect_data(
            im,
            c"commit".as_ptr(),
            commit as *const (),
            data,
            null_mut(),
            0,
        );
        g_signal_connect_data(
            im,
            c"preedit-changed".as_ptr(),
            preedit as *const (),
            data,
            null_mut(),
            0,
        );
        g_signal_connect_data(
            mouse,
            c"motion".as_ptr(),
            motion as *const (),
            data,
            null_mut(),
            0,
        );
        g_signal_connect_data(
            mouse,
            c"leave".as_ptr(),
            leave as *const (),
            data,
            null_mut(),
            0,
        );
        g_signal_connect_data(
            wheel,
            c"scroll".as_ptr(),
            scroll as *const (),
            data,
            null_mut(),
            0,
        );
        gtk_widget_add_controller(area, mouse);
        gtk_widget_add_controller(area, wheel);
        g_signal_connect_data(
            gesture,
            c"pressed".as_ptr(),
            press as *const (),
            data,
            null_mut(),
            0,
        );
        g_signal_connect_data(
            keyboard,
            c"key-pressed".as_ptr(),
            key as *const (),
            data,
            null_mut(),
            0,
        );
        g_signal_connect_data(
            win,
            c"close-request".as_ptr(),
            close as *const (),
            data,
            null_mut(),
            0,
        );
        gtk_widget_add_controller(area, gesture);
        gtk_widget_add_controller(win, keyboard);
        let timer = g_timeout_add(1000, tick, data);
        let mut present = true;
        let mut chooser: Ptr = null_mut();
        'events: loop {
            let mut redraw = present;
            let mut refresh = present;
            while let Ok(message) = rx.try_recv() {
                let action = match message {
                    Message::Toggle => Some(app.toggle_quick()),
                    Message::Redraw => {
                        redraw = true;
                        None
                    }
                    Message::Input(kind, x, y, text) => {
                        redraw = true;
                        context.scene.borrow_mut().event(&app, kind, x, y, &text)
                    }
                    Message::Chosen(path) => {
                        if !chooser.is_null() {
                            gtk_native_dialog_destroy(chooser);
                            g_object_unref(chooser);
                            chooser = null_mut();
                        }
                        if let Some(path) = path {
                            app.load_preview(&path);
                            present = true;
                            redraw = true;
                        }
                        None
                    }
                    Message::Command(a) => Some(a),
                    Message::Tray(b) => {
                        registered = b;
                        online = b && watcher.has_host();
                        if trace {
                            eprintln!("SNI watcher {b}")
                        }
                        if !b && app.page == Page::Hidden {
                            Some(Action::Open(Page::Overview))
                        } else {
                            None
                        }
                    }
                    Message::Close
                        if matches!(app.page, Page::Quick | Page::Bar | Page::Narrow) =>
                    {
                        Some(app.back())
                    }
                    Message::Close => Some(if online {
                        Action::Open(Page::Hidden)
                    } else if app.page == Page::Overview {
                        Action::Quit
                    } else {
                        Action::Open(Page::Overview)
                    }),
                    Message::Tick => {
                        refresh = true;
                        feed.poll(&mut app);
                        redraw = true;
                        present |= std::mem::take(&mut app.reactivate);
                        if let Some(ref handle) = tray {
                            let tip = app.tooltip();
                            let icon = app.icon();
                            if handle
                                .update(move |t| {
                                    t.tip = tip;
                                    t.icon = icon;
                                })
                                .is_none()
                            {
                                registered = false
                            }
                        }
                        online = registered && watcher.has_host();
                        if trace {
                            eprintln!("SNI host {online}")
                        }
                        if app.smoke {
                            let (paints, w, h) = context.paints.get();
                            match smoke.advance(
                                &app,
                                &mut context.scene.borrow_mut(),
                                paints,
                                (w, h),
                            ) {
                                Ok(a) => Some(a),
                                Err(message) => {
                                    result = Err(message);
                                    break 'events;
                                }
                            }
                        } else if !online && app.page == Page::Hidden {
                            Some(Action::Open(Page::Overview))
                        } else {
                            None
                        }
                    }
                };
                if let Some(a) = action {
                    if a == Action::Quit {
                        break 'events;
                    }
                    if a == Action::Import {
                        if chooser.is_null() {
                            chooser = gtk_file_chooser_native_new(
                                c"Peakmon · *.peaktheme.json".as_ptr(),
                                win,
                                0,
                                std::ptr::null(),
                                std::ptr::null(),
                            );
                            g_signal_connect_data(
                                chooser,
                                c"response".as_ptr(),
                                chosen as *const (),
                                data,
                                null_mut(),
                                0,
                            );
                            gtk_native_dialog_show(chooser);
                        }
                        continue;
                    }
                    let previous = app.size();
                    app.dispatch(a);
                    if let (Action::SetLanguage(language), Some(handle)) = (a, &tray) {
                        let tip = app.tooltip();
                        handle.update(move |t| {
                            t.language = language;
                            t.tip = tip;
                        });
                    }
                    refresh = true;
                    present |= previous != app.size();
                    if !online && app.page == Page::Hidden {
                        app.page = Page::Overview
                    }
                    present |= matches!(a, Action::Open(_));
                    redraw = true;
                }
            }
            if present {
                if trace {
                    eprintln!("View {:?}", app.page)
                }
                refresh = true;
                if app.page == Page::Hidden {
                    gtk_widget_set_visible(win, 0)
                } else {
                    let (w, h) = app.size();
                    gtk_window_set_decorated(win, i32::from(!app.page.overlay()));
                    gtk_widget_set_size_request(area, w, h);
                    gtk_window_set_default_size(win, w, h);
                    gtk_window_present(win);
                }
                present = false;
            }
            let editing = app.page == Page::Overview && context.scene.borrow().searching();
            if typing != editing {
                typing = editing;
                if typing {
                    gtk_event_controller_key_set_im_context(keyboard, im);
                    gtk_im_context_focus_in(im);
                } else {
                    gtk_im_context_reset(im);
                    gtk_im_context_focus_out(im);
                    gtk_event_controller_key_set_im_context(keyboard, null_mut());
                }
            }
            if refresh {
                context.scene.borrow_mut().update(&app);
            }
            if redraw && app.page != Page::Hidden {
                gtk_widget_queue_draw(area);
            }
            g_main_context_iteration(null_mut(), 1);
        }
        if !chooser.is_null() {
            gtk_native_dialog_destroy(chooser);
            g_object_unref(chooser);
        }
        g_source_remove(timer);
        if context.animation.get() != 0 {
            g_source_remove(context.animation.get());
        }
        gtk_event_controller_key_set_im_context(keyboard, null_mut());
        gtk_im_context_set_client_widget(im, null_mut());
        g_object_unref(im);
        gtk_window_destroy(win);
    }
    if let Some(handle) = tray {
        handle.shutdown().wait()
    }
    result
}
