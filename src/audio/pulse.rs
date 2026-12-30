// Read-only ABI prefixes from pulse/introspect.h. All pointers into PulseAudio
// records are borrowed only for the duration of their info callback.
use std::ffi::{c_char, c_int, c_void};

pub type Ptr = *mut c_void;
#[repr(C)]
pub struct Sample {
    format: c_int,
    rate: u32,
    channels: u8,
}
#[repr(C)]
pub struct ChannelMap {
    channels: u8,
    map: [c_int; 32],
}
#[repr(C)]
#[derive(Clone, Copy)]
pub struct Volume {
    pub channels: u8,
    pub values: [u32; 32],
}
#[repr(C)]
pub struct Device {
    pub name: *const c_char,
    index: u32,
    pub description: *const c_char,
    sample: Sample,
    map: ChannelMap,
    owner: u32,
    pub volume: Volume,
    pub mute: c_int,
    pub monitor: u32,
}
#[repr(C)]
pub struct Port {
    pub name: *const c_char,
    pub description: *const c_char,
    priority: u32,
    pub available: c_int,
}
#[repr(C)]
pub struct Sink {
    pub device: Device,
    monitor_name: *const c_char,
    latency: u64,
    driver: *const c_char,
    flags: u32,
    properties: Ptr,
    configured_latency: u64,
    base_volume: u32,
    state: c_int,
    steps: u32,
    card: u32,
    pub port_count: u32,
    pub ports: *const *const Port,
    pub active_port: *const Port,
}
#[repr(C)]
pub struct Source {
    pub device: Device,
}
#[repr(C)]
pub struct Server {
    user: *const c_char,
    host: *const c_char,
    version: *const c_char,
    name: *const c_char,
    sample: Sample,
    pub sink: *const c_char,
    pub source: *const c_char,
}
#[link(name = "pulse")]
extern "C" {
    pub fn pa_cvolume_inc(v: *mut Volume, step: u32) -> *mut Volume;
    pub fn pa_cvolume_dec(v: *mut Volume, step: u32) -> *mut Volume;
    pub fn pa_context_set_sink_volume_by_name(
        c: Ptr,
        name: *const c_char,
        v: *const Volume,
        cb: Success,
        data: Ptr,
    ) -> Ptr;
    pub fn pa_context_set_sink_mute_by_name(
        c: Ptr,
        name: *const c_char,
        mute: c_int,
        cb: Success,
        data: Ptr,
    ) -> Ptr;
    pub fn pa_context_set_source_mute_by_name(
        c: Ptr,
        name: *const c_char,
        mute: c_int,
        cb: Success,
        data: Ptr,
    ) -> Ptr;
    pub fn pa_context_set_default_sink(c: Ptr, name: *const c_char, cb: Success, data: Ptr) -> Ptr;
    pub fn pa_context_set_sink_port_by_name(
        c: Ptr,
        name: *const c_char,
        port: *const c_char,
        cb: Success,
        data: Ptr,
    ) -> Ptr;
    pub fn pa_mainloop_new() -> Ptr;
    pub fn pa_mainloop_free(m: Ptr);
    pub fn pa_mainloop_get_api(m: Ptr) -> Ptr;
    pub fn pa_mainloop_iterate(m: Ptr, block: c_int, result: *mut c_int) -> c_int;
    pub fn pa_context_new(api: Ptr, name: *const c_char) -> Ptr;
    pub fn pa_context_connect(c: Ptr, server: *const c_char, flags: u32, spawn: Ptr) -> c_int;
    pub fn pa_context_get_state(c: Ptr) -> c_int;
    pub fn pa_context_disconnect(c: Ptr);
    pub fn pa_context_unref(c: Ptr);
    pub fn pa_context_set_subscribe_callback(
        c: Ptr,
        cb: extern "C" fn(Ptr, u32, u32, Ptr),
        data: Ptr,
    );
    pub fn pa_context_subscribe(
        c: Ptr,
        mask: u32,
        cb: Option<extern "C" fn(Ptr, c_int, Ptr)>,
        data: Ptr,
    ) -> Ptr;
    pub fn pa_operation_unref(op: Ptr);
    pub fn pa_operation_get_state(op: Ptr) -> c_int;
    pub fn pa_operation_cancel(op: Ptr);
    pub fn pa_context_get_server_info(
        c: Ptr,
        cb: extern "C" fn(Ptr, *const Server, Ptr),
        data: Ptr,
    ) -> Ptr;
    pub fn pa_context_get_sink_info_list(
        c: Ptr,
        cb: extern "C" fn(Ptr, *const Sink, c_int, Ptr),
        data: Ptr,
    ) -> Ptr;
    pub fn pa_context_get_source_info_list(
        c: Ptr,
        cb: extern "C" fn(Ptr, *const Source, c_int, Ptr),
        data: Ptr,
    ) -> Ptr;
}

type Success = extern "C" fn(Ptr, c_int, Ptr);
