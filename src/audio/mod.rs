mod pulse;
use pulse::*;
use std::{
    cell::Cell,
    ffi::{c_char, CStr},
    io, ptr, thread,
    time::Duration,
};

#[derive(Clone, Debug, PartialEq, Default)]
pub struct Output {
    pub sink: String,
    pub port: String,
    pub label: String,
    pub selected: bool,
}
#[derive(Clone, Debug, PartialEq)]
pub struct State {
    pub percent: i32,
    pub muted: bool,
    pub mic: Option<bool>,
    pub outputs: Vec<Output>,
}
impl Default for State {
    fn default() -> Self {
        Self {
            percent: -1,
            muted: false,
            mic: None,
            outputs: Vec::new(),
        }
    }
}

use crate::json::quoted;
impl State {
    pub fn json(&self) -> String {
        let rows = self
            .outputs
            .iter()
            .map(|o| {
                format!(
                    "{{\"sink\":{},\"port\":{},\"label\":{},\"selected\":{}}}",
                    quoted(&o.sink),
                    quoted(&o.port),
                    quoted(&o.label),
                    o.selected
                )
            })
            .collect::<Vec<_>>()
            .join(",");
        format!(
            "{{\"pct\":{},\"muted\":{},\"mic\":{},\"outputs\":[{}]}}",
            self.percent,
            self.muted,
            self.mic
                .map(|b| b.to_string())
                .unwrap_or_else(|| "null".into()),
            rows
        )
    }
}
#[derive(Default)]
struct Snapshot {
    sink: String,
    source: String,
    volume: Option<Volume>,
    state: State,
}
unsafe fn string(p: *const c_char) -> String {
    if p.is_null() {
        String::new()
    } else {
        CStr::from_ptr(p).to_string_lossy().into_owned()
    }
}
extern "C" fn server(_: Ptr, info: *const Server, data: Ptr) {
    unsafe {
        if let Some(i) = info.as_ref() {
            let snap = &mut *data.cast::<Snapshot>();
            snap.sink = string(i.sink);
            snap.source = string(i.source);
        }
    }
}
extern "C" fn source(_: Ptr, info: *const Source, _: i32, data: Ptr) {
    unsafe {
        if let Some(i) = info.as_ref() {
            let snap = &mut *data.cast::<Snapshot>();
            if i.device.monitor == u32::MAX && string(i.device.name) == snap.source {
                snap.state.mic = Some(i.device.mute != 0);
            }
        }
    }
}
extern "C" fn sink(_: Ptr, info: *const Sink, _: i32, data: Ptr) {
    unsafe {
        let Some(i) = info.as_ref() else { return };
        let snap = &mut *data.cast::<Snapshot>();
        let name = string(i.device.name);
        let label = string(i.device.description);
        let default = name == snap.sink;
        if default {
            snap.volume = Some(i.device.volume);
            let vol = &i.device.volume;
            let channels = &vol.values[..usize::from(vol.channels).min(vol.values.len())];
            if !channels.is_empty() {
                let mean =
                    channels.iter().map(|v| f64::from(*v)).sum::<f64>() / channels.len() as f64;
                snap.state.percent = (mean * 100.0 / 65536.0).round() as i32;
            }
            snap.state.muted = i.device.mute != 0;
        }
        if i.ports.is_null() || i.port_count == 0 {
            snap.state.outputs.push(Output {
                sink: name,
                port: String::new(),
                label,
                selected: default,
            });
            return;
        }
        for &p in std::slice::from_raw_parts(i.ports, i.port_count as usize) {
            let Some(port) = p.as_ref() else { continue };
            if port.available == 1 {
                continue;
            } // PA_PORT_AVAILABLE_NO
            snap.state.outputs.push(Output {
                sink: name.clone(),
                port: string(port.name),
                label: format!("{} · {}", string(port.description), label),
                selected: default && p == i.active_port,
            });
        }
    }
}

struct Connection {
    main: Ptr,
    ctx: Ptr,
}
impl Drop for Connection {
    fn drop(&mut self) {
        unsafe {
            if !self.ctx.is_null() {
                pa_context_disconnect(self.ctx);
                pa_context_unref(self.ctx);
            }
            pa_mainloop_free(self.main);
        }
    }
}
impl Connection {
    fn connect() -> io::Result<Self> {
        unsafe {
            let main = pa_mainloop_new();
            if main.is_null() {
                return Err(io::Error::other("Pulse mainloop unavailable"));
            }
            let conn = Self {
                main,
                ctx: pa_context_new(pa_mainloop_get_api(main), c"Revelation".as_ptr()),
            };
            if conn.ctx.is_null()
                || pa_context_connect(conn.ctx, ptr::null(), 1, ptr::null_mut()) < 0
            {
                return Err(io::Error::other("Pulse connection unavailable"));
            }
            while pa_context_get_state(conn.ctx) != 4 {
                conn.step()?;
            }
            Ok(conn)
        }
    }
    fn step(&self) -> io::Result<()> {
        unsafe {
            if pa_mainloop_iterate(self.main, 1, ptr::null_mut()) < 0
                || pa_context_get_state(self.ctx) >= 5
            {
                return Err(io::Error::other("Audio server disconnected"));
            }
            Ok(())
        }
    }
    fn wait(&self, op: Ptr) -> io::Result<()> {
        unsafe {
            if op.is_null() {
                return Err(io::Error::other("Audio request unavailable"));
            }
            let result = loop {
                if pa_operation_get_state(op) != 0 {
                    break Ok(());
                }
                if let Err(e) = self.step() {
                    pa_operation_cancel(op);
                    break Err(e);
                }
            };
            pa_operation_unref(op);
            result
        }
    }
    fn snapshot(&self) -> io::Result<Snapshot> {
        let mut snapshot = Snapshot::default();
        let p = ptr::from_mut(&mut snapshot).cast();
        unsafe {
            self.wait(pa_context_get_server_info(self.ctx, server, p))?;
            self.wait(pa_context_get_sink_info_list(self.ctx, sink, p))?;
            self.wait(pa_context_get_source_info_list(self.ctx, source, p))?;
        }
        Ok(snapshot)
    }
}
extern "C" fn completed(_: Ptr, ok: i32, data: Ptr) {
    unsafe {
        *data.cast::<bool>() = ok != 0;
    }
}
impl Connection {
    fn change(&self, start: impl FnOnce(Ptr) -> Ptr) -> io::Result<()> {
        let mut ok = false;
        self.wait(start(ptr::from_mut(&mut ok).cast()))?;
        if ok {
            Ok(())
        } else {
            Err(io::Error::other("Аудиосервер отклонил команду"))
        }
    }
}
pub fn control(args: &[&str]) -> io::Result<()> {
    use std::ffi::CString;
    // Knob detents arrive as independent compositor commands. Serialize the
    // read/modify/write cycle with wheel actions from either bar.
    let runtime = std::env::var_os("XDG_RUNTIME_DIR")
        .ok_or_else(|| io::Error::other("XDG_RUNTIME_DIR is unset"))?;
    let lock = std::fs::File::options()
        .create(true)
        .truncate(false)
        .write(true)
        .open(std::path::PathBuf::from(runtime).join("kiroshi-volume.lock"))?;
    lock.lock()?;
    let conn = Connection::connect()?;
    let ctx = conn.ctx;
    if let ["select", name, port] = args {
        let name = CString::new(*name)?;
        if !port.is_empty() {
            let port = CString::new(*port)?;
            conn.change(|p| unsafe {
                pa_context_set_sink_port_by_name(ctx, name.as_ptr(), port.as_ptr(), completed, p)
            })?;
        }
        return conn
            .change(|p| unsafe { pa_context_set_default_sink(ctx, name.as_ptr(), completed, p) });
    }
    let snap = conn.snapshot()?;
    if args == ["mic"] {
        let muted = snap
            .state
            .mic
            .ok_or_else(|| io::Error::other("Нет микрофона"))?;
        let name = CString::new(snap.source)?;
        return conn.change(|p| unsafe {
            pa_context_set_source_mute_by_name(ctx, name.as_ptr(), i32::from(!muted), completed, p)
        });
    }
    let name = CString::new(snap.sink)?;
    let mut volume = snap
        .volume
        .ok_or_else(|| io::Error::other("Нет аудиовыхода"))?;
    match args {
        ["mute"] => conn.change(|p| unsafe {
            pa_context_set_sink_mute_by_name(
                ctx,
                name.as_ptr(),
                i32::from(!snap.state.muted),
                completed,
                p,
            )
        }),
        ["up"] | ["down"] => {
            unsafe {
                if args == ["up"] {
                    pa_cvolume_inc(&mut volume, 3277);
                } else {
                    pa_cvolume_dec(&mut volume, 3277);
                }
            }
            conn.change(|p| unsafe {
                pa_context_set_sink_volume_by_name(ctx, name.as_ptr(), &volume, completed, p)
            })?;
            if args == ["up"] && snap.state.muted {
                conn.change(|p| unsafe {
                    pa_context_set_sink_mute_by_name(ctx, name.as_ptr(), 0, completed, p)
                })?;
            }
            Ok(())
        }
        _ => Err(io::Error::other(
            "kiroshi-audio [up|down|mute|mic|select SINK PORT]",
        )),
    }
}
extern "C" fn changed(_: Ptr, _: u32, _: u32, data: Ptr) {
    unsafe { (*data.cast::<Cell<bool>>()).set(true) }
}
fn connected(emit: &mut impl FnMut(State)) -> io::Result<()> {
    // The single-threaded mainloop dispatches every callback on this thread.
    // Drop the connection before the callback's borrowed flag.
    let dirty = Cell::new(true);
    let conn = Connection::connect()?;
    unsafe {
        pa_context_set_subscribe_callback(
            conn.ctx,
            changed,
            ptr::from_ref(&dirty).cast_mut().cast(),
        );
        conn.wait(pa_context_subscribe(
            conn.ctx,
            0x1 | 0x2 | 0x80 | 0x200,
            None,
            ptr::null_mut(),
        ))?;
    }
    loop {
        if dirty.replace(false) {
            emit(conn.snapshot()?.state);
        } else {
            conn.step()?;
        }
    }
}
pub fn watch(mut emit: impl FnMut(State)) {
    let mut last = None;
    let mut publish = |state: State| {
        if last.as_ref() != Some(&state) {
            last = Some(state.clone());
            emit(state);
        }
    };
    loop {
        let _ = connected(&mut publish);
        publish(State::default());
        thread::sleep(Duration::from_secs(2));
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn labels_are_json_strings() {
        assert_eq!(quoted("X\"Y\nZ\\"), r#""X\"Y\u000aZ\\""#);
    }
    #[test]
    #[cfg(target_pointer_width = "64")]
    fn pulse_record_offsets() {
        assert_eq!(std::mem::offset_of!(Device, monitor), 308);
        assert_eq!(std::mem::offset_of!(Sink, ports), 384);
        assert_eq!(std::mem::offset_of!(Server, sink), 48);
    }
}
