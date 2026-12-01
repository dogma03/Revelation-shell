// Borrowed json-c nodes remain valid for the lifetime of their document.
use std::{
    ffi::{c_char, c_void, CStr, CString},
    marker::PhantomData,
    ptr::NonNull,
};
type Ptr = *mut c_void;
#[link(name = "json-c")]
extern "C" {
    fn json_tokener_parse(s: *const c_char) -> Ptr;
    fn json_object_put(obj: Ptr) -> i32;
    fn json_object_object_get_ex(obj: Ptr, key: *const c_char, value: *mut Ptr) -> i32;
    fn json_object_get_string(obj: Ptr) -> *const c_char;
    fn json_object_get_int(obj: Ptr) -> i32;
    fn json_object_array_length(obj: Ptr) -> usize;
    fn json_object_array_get_idx(obj: Ptr, i: usize) -> Ptr;
    fn json_object_get_type(obj: Ptr) -> i32;
}
pub struct Document(NonNull<c_void>);
impl Document {
    pub fn parse(s: &str) -> Option<Self> {
        let s = CString::new(s).ok()?;
        NonNull::new(unsafe { json_tokener_parse(s.as_ptr()) }).map(Self)
    }
    pub fn root(&self) -> Node<'_> {
        Node(self.0, PhantomData)
    }
}
impl Drop for Document {
    fn drop(&mut self) {
        unsafe {
            json_object_put(self.0.as_ptr());
        }
    }
}
#[derive(Clone, Copy)]
pub struct Node<'a>(NonNull<c_void>, PhantomData<&'a Document>);
impl<'a> Node<'a> {
    pub fn get(self, key: &CStr) -> Option<Self> {
        let mut p = std::ptr::null_mut();
        unsafe {
            json_object_object_get_ex(self.0.as_ptr(), key.as_ptr(), &mut p);
        }
        NonNull::new(p).map(|v| Self(v, PhantomData))
    }
    pub fn text(self) -> String {
        unsafe {
            let s = json_object_get_string(self.0.as_ptr());
            if s.is_null() {
                String::new()
            } else {
                CStr::from_ptr(s).to_string_lossy().into_owned()
            }
        }
    }
    pub fn int(self) -> i32 {
        unsafe { json_object_get_int(self.0.as_ptr()) }
    }
    pub fn items(self) -> impl Iterator<Item = Self> {
        let p = self.0.as_ptr();
        let count = unsafe {
            if json_object_get_type(p) == 5 {
                json_object_array_length(p)
            } else {
                0
            }
        };
        (0..count).filter_map(move |i| {
            NonNull::new(unsafe { json_object_array_get_idx(p, i) }).map(|v| Self(v, PhantomData))
        })
    }
}

use std::fmt::Write as _;
pub fn quoted(value: &str) -> String {
    let mut s = String::from("\"");
    for c in value.chars() {
        match c {
            '"' => s.push_str("\\\""),
            '\\' => s.push_str("\\\\"),
            c if c < ' ' => {
                write!(s, "\\u{:04x}", c as u32).unwrap();
            }
            _ => s.push(c),
        }
    }
    s.push('"');
    s
}
