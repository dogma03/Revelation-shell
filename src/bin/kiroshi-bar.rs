// Standalone layer-shell preview. GTK and GDK objects stay on the GTK main thread.
use kiroshi_calc::{audio, layout, tags};
use std::{
    cell::RefCell,
    env,
    ffi::{c_char, c_void, CStr, CString},
    os::unix::net::UnixStream,
    ptr, thread,
    time::{Duration, SystemTime, UNIX_EPOCH},
};
type Ptr = *mut c_void;
#[link(name = "gtk-3")]
extern "C" {
    fn gtk_init_check(argc: Ptr, argv: Ptr) -> i32;
    fn gtk_main();
    fn gtk_window_new(kind: i32) -> Ptr;
    fn gtk_box_new(orientation: i32, spacing: i32) -> Ptr;
    fn gtk_box_pack_start(container: Ptr, child: Ptr, expand: i32, fill: i32, padding: u32);
    fn gtk_widget_set_halign(widget: Ptr, align: i32);
    fn gtk_event_controller_set_propagation_phase(controller: Ptr, phase: i32);
    fn gtk_event_controller_scroll_new(widget: Ptr, flags: u32) -> Ptr;
    fn gtk_button_new_with_label(text: *const c_char) -> Ptr;
    fn gtk_button_set_label(widget: Ptr, text: *const c_char);
    fn gtk_container_add(parent: Ptr, child: Ptr);
    fn gtk_widget_set_name(widget: Ptr, name: *const c_char);
    fn gtk_widget_set_size_request(widget: Ptr, width: i32, height: i32);
    fn gtk_widget_show_all(widget: Ptr);
    fn gtk_widget_destroy(widget: Ptr);
    fn gtk_widget_set_tooltip_text(widget: Ptr, text: *const c_char);
    fn gtk_container_foreach(container: Ptr, callback: extern "C" fn(Ptr, Ptr), data: Ptr);
    fn gtk_image_new_from_gicon(icon: Ptr, size: i32) -> Ptr;
    fn gtk_image_new_from_icon_name(icon: *const c_char, size: i32) -> Ptr;
    fn gtk_icon_theme_get_default() -> Ptr;
    fn gtk_icon_theme_has_icon(theme: Ptr, name: *const c_char) -> i32;
    fn gtk_label_new(text: *const c_char) -> Ptr;
    fn gtk_label_set_text(label: Ptr, text: *const c_char);
    fn gtk_css_provider_new() -> Ptr;
    fn gtk_css_provider_load_from_data(
        provider: Ptr,
        css: *const c_char,
        len: isize,
        error: Ptr,
    ) -> i32;
    fn gtk_style_context_add_provider_for_screen(screen: Ptr, provider: Ptr, priority: u32);
}
#[link(name = "gtk-layer-shell")]
extern "C" {
    fn gtk_layer_is_supported() -> i32;
    fn gtk_layer_init_for_window(window: Ptr);
    fn gtk_layer_set_layer(window: Ptr, layer: i32);
    fn gtk_layer_set_namespace(window: Ptr, name: *const c_char);
    fn gtk_layer_set_monitor(window: Ptr, monitor: Ptr);
    fn gtk_layer_set_anchor(window: Ptr, edge: i32, enabled: i32);
    fn gtk_layer_auto_exclusive_zone_enable(window: Ptr);
}
#[link(name = "gdk-3")]
extern "C" {
    fn gdk_display_get_default() -> Ptr;
    fn gdk_monitor_get_geometry(monitor: Ptr, rect: *mut [i32; 4]);
    fn gdk_screen_get_default() -> Ptr;
    fn gdk_display_get_n_monitors(display: Ptr) -> i32;
    fn gdk_display_get_monitor(display: Ptr, index: i32) -> Ptr;
}
#[link(name = "gobject-2.0")]
extern "C" {
    fn g_signal_connect_data(
        obj: Ptr,
        name: *const c_char,
        cb: *const c_void,
        data: Ptr,
        destroy: Ptr,
        flags: u32,
    ) -> usize;
    fn g_object_unref(obj: Ptr);
    fn g_object_set_data_full(
        obj: Ptr,
        key: *const c_char,
        data: Ptr,
        destroy: unsafe extern "C" fn(Ptr),
    );
}
#[link(name = "glib-2.0")]
extern "C" {
    fn g_idle_add(cb: extern "C" fn(Ptr) -> i32, data: Ptr) -> u32;
    fn g_timeout_add_seconds(seconds: u32, cb: extern "C" fn(Ptr) -> i32, data: Ptr) -> u32;
    fn g_date_time_new_now_local() -> Ptr;
    fn g_date_time_format(dt: Ptr, format: *const c_char) -> *mut c_char;
    fn g_date_time_unref(dt: Ptr);
    fn g_free(p: Ptr);
}
struct Bar {
    monitor: Ptr,
    window: Ptr,
    label: Ptr,
    volume: Ptr,
    tag_box: Ptr,
}
#[derive(Default)]
struct Desktop {
    bars: Vec<Bar>,
    volume: String,
    layout: String,
    clock: String,
    tags: Vec<tags::Monitor>,
}
thread_local! {static DESKTOP:RefCell<Desktop>=RefCell::default();}
extern "C" fn destroy_child(child: Ptr, _: Ptr) {
    unsafe {
        gtk_widget_destroy(child);
    }
}

unsafe fn application_image(app: &str) -> Ptr {
    let id = app.trim_end_matches(".desktop");
    for candidate in [id.to_owned(), id.to_lowercase()] {
        let Ok(desktop) = CString::new(format!("{candidate}.desktop")) else {
            continue;
        };
        let entry = g_desktop_app_info_new(desktop.as_ptr());
        if !entry.is_null() {
            let icon = g_app_info_get_icon(entry);
            let image = if icon.is_null() {
                ptr::null_mut()
            } else {
                gtk_image_new_from_gicon(icon, 1)
            };
            g_object_unref(entry);
            if !image.is_null() {
                return image;
            }
        }
    }
    if let Ok(name) = CString::new(id) {
        if !id.is_empty()
            && gtk_icon_theme_has_icon(gtk_icon_theme_get_default(), name.as_ptr()) != 0
        {
            return gtk_image_new_from_icon_name(name.as_ptr(), 1);
        }
    }
    gtk_image_new_from_icon_name(c"application-x-executable".as_ptr(), 1)
}

impl Desktop {
    fn refresh_tags(&self) {
        for bar in &self.bars {
            let mut rect = [0; 4];
            unsafe {
                gdk_monitor_get_geometry(bar.monitor, &mut rect);
            }
            unsafe {
                gtk_container_foreach(bar.tag_box, destroy_child, ptr::null_mut());
            }
            if let Some(m) = self.tags.iter().find(|m| m.x == rect[0] && m.y == rect[1]) {
                for tag in &m.tags {
                    let number = CString::new(format!("[{}]", tag.id)).unwrap();
                    let tooltip = CString::new(tag.windows.join("\n").replace('\0', "")).unwrap();
                    unsafe {
                        let group = gtk_box_new(0, 3);
                        gtk_box_pack_start(group, gtk_label_new(number.as_ptr()), 0, 0, 0);
                        for app in &tag.apps {
                            gtk_box_pack_start(group, application_image(app), 0, 0, 0);
                        }
                        gtk_widget_set_tooltip_text(group, tooltip.as_ptr());
                        gtk_box_pack_start(bar.tag_box, group, 0, 0, 0);
                    }
                }
            }
            unsafe {
                gtk_widget_show_all(bar.tag_box);
            }
        }
    }
    fn refresh(&self) {
        let text =
            CString::new(format!("{}     {}", self.clock, self.layout).replace('\0', "")).unwrap();
        let volume = CString::new(self.volume.as_str()).unwrap();
        for bar in &self.bars {
            unsafe {
                gtk_label_set_text(bar.label, text.as_ptr());
                gtk_button_set_label(bar.volume, volume.as_ptr());
            }
        }
    }
}

thread_local! {
    static AUDIO_INPUT: std::sync::mpsc::Sender<&'static str> = {
        let (send, receive) = std::sync::mpsc::channel();
        thread::spawn(move || for action in receive {
            if let Err(error) = audio::control(&[action]) { eprintln!("Revelation: {error}"); }
        });
        send
    };
}
extern "C" fn scroll(_: Ptr, _dx: f64, dy: f64, _: Ptr) {
    // GTK_EVENT_CONTROLLER_SCROLL_DISCRETE emits whole wheel steps.
    let action = if dy < 0.0 { "up" } else { "down" };
    AUDIO_INPUT.with(|tx| {
        for _ in 0..dy.abs() as usize {
            let _ = tx.send(action);
        }
    });
}
extern "C" fn mute(_: Ptr, _: Ptr) {
    AUDIO_INPUT.with(|tx| {
        let _ = tx.send("mute");
    });
}
extern "C" fn added(_: Ptr, monitor: Ptr, _: Ptr) {
    unsafe {
        let window = gtk_window_new(0);
        gtk_layer_init_for_window(window);
        gtk_layer_set_namespace(window, c"kiroshi-rust-preview".as_ptr());
        gtk_layer_set_monitor(window, monitor);
        gtk_layer_set_layer(window, 2);
        // Left, right and bottom: leave the existing top bar available.
        for edge in [0, 1, 3] {
            gtk_layer_set_anchor(window, edge, 1);
        }
        gtk_layer_auto_exclusive_zone_enable(window);
        gtk_widget_set_name(window, c"kiroshi-preview".as_ptr());
        gtk_widget_set_size_request(window, -1, 30);
        let label = gtk_label_new(ptr::null());
        let row = gtk_box_new(0, 12);
        gtk_widget_set_halign(row, 3); // GTK_ALIGN_CENTER
        let volume = gtk_button_new_with_label(c"VOL".as_ptr());
        gtk_widget_set_name(volume, c"volume".as_ptr());
        let tag_box = gtk_box_new(0, 6);
        gtk_box_pack_start(row, tag_box, 0, 0, 0);
        gtk_box_pack_start(row, label, 0, 0, 0);
        gtk_box_pack_start(row, volume, 0, 0, 0);
        gtk_container_add(window, row);
        // Vertical + discrete scrolling, including smooth input quantized by GTK.
        let controller = gtk_event_controller_scroll_new(volume, 1 | 4);
        gtk_event_controller_set_propagation_phase(controller, 1); // GTK_PHASE_CAPTURE
        g_signal_connect_data(
            controller,
            c"scroll".as_ptr(),
            scroll as *const c_void,
            ptr::null_mut(),
            ptr::null_mut(),
            0,
        );
        g_signal_connect_data(
            volume,
            c"clicked".as_ptr(),
            mute as *const c_void,
            ptr::null_mut(),
            ptr::null_mut(),
            0,
        );
        // The controller is owned by us; release it when the button is finalized.
        g_object_set_data_full(
            volume,
            c"volume-scroll".as_ptr(),
            controller,
            g_object_unref,
        );
        DESKTOP.with_borrow_mut(|d| {
            d.bars.push(Bar {
                monitor,
                window,
                label,
                volume,
                tag_box,
            });
            d.refresh_tags();
            d.refresh()
        });
        gtk_widget_show_all(window);
    }
}
extern "C" fn removed(_: Ptr, monitor: Ptr, _: Ptr) {
    DESKTOP.with_borrow_mut(|d| {
        d.bars.retain(|bar| {
            if bar.monitor == monitor {
                unsafe { gtk_widget_destroy(bar.window) };
                false
            } else {
                true
            }
        })
    });
}
enum Change {
    Volume(String),
    Layout(String),
    Tags(Vec<tags::Monitor>),
}
extern "C" fn update(data: Ptr) -> i32 {
    // Each queued allocation is consumed exactly once by the GTK mainloop.
    let change = unsafe { Box::from_raw(data.cast::<Change>()) };
    DESKTOP.with_borrow_mut(|d| {
        match *change {
            Change::Tags(rows) => {
                d.tags = rows;
                d.refresh_tags();
                return;
            }
            Change::Volume(s) => d.volume = s,
            Change::Layout(s) => d.layout = s,
        }
        d.refresh();
    });
    0
}
fn post(change: Change) {
    unsafe {
        g_idle_add(update, Box::into_raw(Box::new(change)).cast());
    }
}
extern "C" fn clock(_: Ptr) -> i32 {
    unsafe {
        let dt = g_date_time_new_now_local();
        let text = g_date_time_format(dt, c"%H:%M".as_ptr());
        if !text.is_null() {
            DESKTOP.with_borrow_mut(|d| {
                d.clock = CStr::from_ptr(text).to_string_lossy().into_owned();
                d.refresh();
            });
            g_free(text.cast());
        }
        g_date_time_unref(dt);
        let seconds = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap_or_default()
            .as_secs();
        g_timeout_add_seconds(60 - (seconds % 60) as u32, clock, ptr::null_mut());
        0
    }
}
#[link(name = "gio-2.0")]
extern "C" {
    fn g_desktop_app_info_new(id: *const c_char) -> Ptr;
    fn g_app_info_get_icon(app: Ptr) -> Ptr;
    fn g_file_new_for_path(path: *const c_char) -> Ptr;
    fn g_file_monitor_file(file: Ptr, flags: i32, cancellable: Ptr, error: Ptr) -> Ptr;
}
fn wal_css_path() -> Option<std::path::PathBuf> {
    use std::path::PathBuf;
    let cache = env::var_os("PYWAL_CACHE_DIR")
        .map(PathBuf::from)
        .or_else(|| {
            env::var_os("XDG_CACHE_HOME")
                .map(PathBuf::from)
                .or_else(|| env::var_os("HOME").map(|h| PathBuf::from(h).join(".cache")))
                .map(|p| p.join("wal"))
        })?;
    Some(cache.join("colors-waybar.css"))
}
fn css_colors(text: &str) -> Option<[&str; 3]> {
    fn color<'a>(text: &'a str, key: &str) -> Option<&'a str> {
        text.lines().find_map(|line| {
            let mut words = line.trim_end_matches(';').split_whitespace();
            if words.next()? != "@define-color" || words.next()? != key {
                return None;
            }
            let hex = words.next()?;
            (hex.len() == 7
                && hex.starts_with('#')
                && hex[1..].bytes().all(|b| b.is_ascii_hexdigit()))
            .then_some(hex)
        })
    }
    Some([
        color(text, "background")?,
        color(text, "foreground")?,
        color(text, "color4")?,
    ])
}
fn apply_css(provider: Ptr, [bg, fg, accent]: [&str; 3]) {
    let css=CString::new(format!("#kiroshi-preview {{ background-color: {bg}; color: {fg}; font: 12px monospace; border-top: 1px solid {accent}; }} #volume {{ color: {fg}; background: transparent; padding: 0 6px; min-height: 22px; border: 0; box-shadow: none; }}")).unwrap();
    unsafe {
        gtk_css_provider_load_from_data(provider, css.as_ptr(), -1, ptr::null_mut());
    }
}
extern "C" fn palette_changed(_: Ptr, _: Ptr, _: Ptr, _: i32, provider: Ptr) {
    if let Some(css) = wal_css_path().and_then(|p| std::fs::read_to_string(p).ok()) {
        if let Some(colors) = css_colors(&css) {
            apply_css(provider, colors);
        }
    }
}

fn main() -> Result<(), &'static str> {
    let (monitor, css) = unsafe {
        if gtk_init_check(ptr::null_mut(), ptr::null_mut()) == 0 || gtk_layer_is_supported() == 0 {
            return Err("Требуется сеанс Wayland с layer-shell");
        }
        let display = gdk_display_get_default();
        let css = gtk_css_provider_new();
        apply_css(css, ["#081020", "#c9d1db", "#4fa3ae"]);
        gtk_style_context_add_provider_for_screen(gdk_screen_get_default(), css, 600);
        let monitor = wal_css_path()
            .and_then(|p| CString::new(p.as_os_str().as_encoded_bytes()).ok())
            .map(|path| {
                let file = g_file_new_for_path(path.as_ptr());
                let monitor = g_file_monitor_file(file, 0, ptr::null_mut(), ptr::null_mut());
                g_object_unref(file);
                if !monitor.is_null() {
                    g_signal_connect_data(
                        monitor,
                        c"changed".as_ptr(),
                        palette_changed as *const c_void,
                        css,
                        ptr::null_mut(),
                        0,
                    );
                }
                monitor
            });
        palette_changed(ptr::null_mut(), ptr::null_mut(), ptr::null_mut(), 0, css);
        clock(ptr::null_mut());
        for i in 0..gdk_display_get_n_monitors(display) {
            added(
                display,
                gdk_display_get_monitor(display, i),
                ptr::null_mut(),
            );
        }
        g_signal_connect_data(
            display,
            c"monitor-added".as_ptr(),
            added as *const c_void,
            ptr::null_mut(),
            ptr::null_mut(),
            0,
        );
        g_signal_connect_data(
            display,
            c"monitor-removed".as_ptr(),
            removed as *const c_void,
            ptr::null_mut(),
            ptr::null_mut(),
            0,
        );
        (monitor, css)
    };
    thread::spawn(|| {
        audio::watch(|s| {
            post(Change::Volume(if s.percent < 0 {
                "VOL —".into()
            } else if s.muted {
                format!("MUTE {}%", s.percent)
            } else {
                format!("VOL {}%", s.percent)
            }))
        })
    });
    if let Some(path) = env::var_os("MANGO_INSTANCE_SIGNATURE") {
        thread::spawn(|| {
            let _ = tags::watch(|rows| {
                post(Change::Tags(rows.to_vec()));
                Ok(())
            });
        });
        thread::spawn(move || loop {
            if let Ok(socket) = UnixStream::connect(&path) {
                let _ = layout::events(socket, |event| {
                    post(Change::Layout(layout::label(event)));
                    Ok(())
                });
            }
            post(Change::Layout(String::new()));
            thread::sleep(Duration::from_secs(2));
        });
    }
    unsafe {
        gtk_main();
        if let Some(m) = monitor.filter(|m| !m.is_null()) {
            g_object_unref(m);
        }
        g_object_unref(css);
    }
    Ok(())
}
