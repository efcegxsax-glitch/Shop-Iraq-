//! The few C library functions libwebp asks for, on Rust's allocator.
use std::alloc::{alloc, alloc_zeroed, dealloc, Layout};
use std::ffi::{c_int, c_void};

const HEAD: usize = 16;

unsafe fn grab(n: usize, zero: bool) -> *mut c_void {
    let Some(size) = n.checked_add(HEAD) else { return std::ptr::null_mut() };
    let Ok(l) = Layout::from_size_align(size, HEAD) else { return std::ptr::null_mut() };
    let p = if zero { alloc_zeroed(l) } else { alloc(l) };
    if p.is_null() {
        return std::ptr::null_mut();
    }
    (p as *mut usize).write(size);
    p.add(HEAD) as *mut c_void
}
#[no_mangle]
pub unsafe extern "C" fn malloc(n: usize) -> *mut c_void {
    grab(n, false)
}
#[no_mangle]
pub unsafe extern "C" fn calloc(n: usize, m: usize) -> *mut c_void {
    match n.checked_mul(m) {
        Some(t) => grab(t, true),
        None => std::ptr::null_mut(),
    }
}
#[no_mangle]
pub unsafe extern "C" fn free(p: *mut c_void) {
    if !p.is_null() {
        let q = (p as *mut u8).sub(HEAD);
        dealloc(q, Layout::from_size_align_unchecked((q as *const usize).read(), HEAD));
    }
}
#[no_mangle]
pub extern "C" fn abs(a: c_int) -> c_int {
    a.wrapping_abs()
}
type Cmp = unsafe extern "C" fn(*const c_void, *const c_void) -> c_int;
/// Only used on short lists (palette and histogram tables): a plain insertion sort by bytes.
#[no_mangle]
pub unsafe extern "C" fn qsort(base: *mut c_void, n: usize, w: usize, cmp: Cmp) {
    let b = base as *mut u8;
    let mut t = vec![0u8; w];
    for i in 1..n {
        std::ptr::copy_nonoverlapping(b.add(i * w), t.as_mut_ptr(), w);
        let mut j = i;
        while j > 0 && cmp(b.add((j - 1) * w) as _, t.as_ptr() as _) > 0 {
            std::ptr::copy_nonoverlapping(b.add((j - 1) * w), b.add(j * w), w);
            j -= 1;
        }
        std::ptr::copy_nonoverlapping(t.as_ptr(), b.add(j * w), w);
    }
}
#[no_mangle]
pub unsafe extern "C" fn bsearch(key: *const c_void, base: *const c_void, n: usize, w: usize, cmp: Cmp) -> *mut c_void {
    let (mut lo, mut hi) = (0, n);
    while lo < hi {
        let m = (lo + hi) / 2;
        let p = (base as *const u8).add(m * w) as *const c_void;
        match cmp(key, p) {
            0 => return p as *mut c_void,
            c if c < 0 => hi = m,
            _ => lo = m + 1,
        }
    }
    std::ptr::null_mut()
}
