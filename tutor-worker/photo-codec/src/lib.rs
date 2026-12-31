//! Student photos: reads JPEG, PNG/APNG, GIF and WebP, walks every frame the way a viewer
//! would see it, cuts the chosen window out of each one and writes a clean WebP (no EXIF, no
//! location), plus the sheets the moderation check looks at. Runs in the Worker as WebAssembly.
#[cfg(target_arch = "wasm32")]
mod libc;
mod pic;
mod resize;
mod sheet;
mod source;
mod webp;

use source::Source;

pub const E_FORMAT: i32 = 1; // not a picture we read
pub const E_BROKEN: i32 = 2; // cut off or damaged
pub const E_SIZE: i32 = 3; // over the limits

pub struct Job {
    pub src: Source,
    out: Option<webp::Writer>,
    sheets: Option<sheet::Sheets>,
    crop: (f64, f64, f64, f64),
    size: (usize, usize),
    first: Vec<u8>, // the first published frame, for the small copies
    taken: Vec<u8>, // what the last call hands over
    seen: u32,
}

static mut JOB: Option<Job> = None;
static mut INFO: [u32; 8] = [0; 8];

#[allow(static_mut_refs)]
fn job() -> Option<&'static mut Job> {
    unsafe { JOB.as_mut() }
}
fn info(v: [u32; 8]) {
    unsafe { INFO = v }
}

#[no_mangle]
pub extern "C" fn grab_bytes(n: usize) -> *mut u8 {
    let mut v = Vec::<u8>::with_capacity(n);
    let p = v.as_mut_ptr();
    std::mem::forget(v);
    p
}
#[no_mangle]
pub extern "C" fn info_ptr() -> *const u32 {
    &raw const INFO as *const u32
}

/// Takes the file over. 0, or an error; then info = [format, width, height (as seen), frames, loops, working width, working height]
#[no_mangle]
pub unsafe extern "C" fn open(p: *mut u8, n: usize, max_px: f64, max_frames: u32, max_total: f64) -> i32 {
    JOB = None;
    let data = Vec::from_raw_parts(p, n, n);
    match Source::open(data, max_px, max_frames, max_total) {
        Ok(src) => {
            info([src.kind as u32, src.w as u32, src.h as u32, src.frames, src.loops, 0, 0, 0]);
            JOB = Some(Job { src, out: None, sheets: None, crop: (0., 0., 1., 1.), size: (0, 0), first: vec![], taken: vec![], seen: 0 });
            0
        }
        Err(e) => e,
    }
}

/// The window (fractions of the picture as seen) and the published size at most; info[5..7] = the real size.
#[no_mangle]
pub extern "C" fn begin(x: f64, y: f64, w: f64, h: f64, max_w: u32, max_h: u32, quality: f32, method: u32, budget: u32) -> i32 {
    let Some(j) = job() else { return E_FORMAT };
    let px = (w * j.src.w as f64).max(1.);
    // never larger than the pixels chosen; the shape stays exactly max_w : max_h
    let k = (px / max_w as f64).min(1.);
    let ow = ((max_w as f64 * k).round() as usize).max(16);
    let oh = ((ow as f64 * max_h as f64 / max_w as f64).round() as usize).max(1);
    j.crop = (x, y, w, h);
    j.size = (ow, oh);
    j.out = Some(webp::Writer::new(ow, oh, j.src.frames, j.src.loops, quality, method, budget as usize));
    j.sheets = Some(sheet::Sheets::new(j.src.frames, j.src.w, j.src.h, ow, oh));
    info([j.src.kind as u32, j.src.w as u32, j.src.h as u32, j.src.frames, j.src.loops, ow as u32, oh as u32, 0]);
    0
}

/// One more frame: 1 done, 0 no more, negative = error
#[no_mangle]
pub extern "C" fn step() -> i32 {
    let Some(j) = job() else { return -E_FORMAT };
    let (Some(out), Some(sheets)) = (j.out.as_mut(), j.sheets.as_mut()) else { return -E_FORMAT };
    match j.src.next() {
        Ok(false) => 0,
        Err(e) => -e,
        Ok(true) => {
            let cut = j.src.cut(j.crop, j.size.0, j.size.1);
            let (fw, fh) = sheets.full;
            let full = j.src.cut((0., 0., 1., 1.), fw, fh);
            sheets.add(&full, fw, fh);
            sheets.add_cut(&cut, j.size.0, j.size.1);
            if j.seen == 0 {
                j.first = cut.clone();
            }
            j.seen += 1;
            if !out.frame(&cut, j.src.delay) {
                return -E_BROKEN;
            }
            1
        }
    }
}

fn hand(v: Vec<u8>) -> usize {
    match job() {
        Some(j) => {
            j.taken = v;
            j.taken.len()
        }
        None => 0,
    }
}
#[no_mangle]
pub extern "C" fn taken_ptr() -> *const u8 {
    job().map_or(std::ptr::null(), |j| j.taken.as_ptr())
}
/// The next full sheet as a JPEG (0 when none is ready); with last != 0 also the unfinished one
#[no_mangle]
pub extern "C" fn take_sheet(last: u32) -> usize {
    let v = job().and_then(|j| j.sheets.as_mut()).and_then(|s| s.take(last != 0));
    hand(v.unwrap_or_default())
}
/// The finished WebP; info[7] = frames in it
#[no_mangle]
pub extern "C" fn finish() -> usize {
    let Some(j) = job() else { return 0 };
    let Some(o) = j.out.take() else { return 0 };
    let (v, n) = o.done();
    unsafe { INFO[7] = n };
    hand(v)
}
/// A small still copy of the first published frame, as a JPEG
#[no_mangle]
pub extern "C" fn still(side: u32, quality: u32) -> usize {
    let Some(j) = job() else { return 0 };
    let (w, h) = j.size;
    let s = (side as usize).min(w).max(1);
    let sh = (s * h / w).max(1);
    let small = resize::rgb(&j.first, w, h, (0., 0., w as f64, h as f64), s, sh);
    hand(pic::jpeg(&small, s, sh, quality as u8))
}
/// Bytes written so far (the caller starts again smaller when it runs away)
#[no_mangle]
pub extern "C" fn written() -> usize {
    job().and_then(|j| j.out.as_ref()).map_or(0, |o| o.len())
}
#[no_mangle]
pub extern "C" fn close() {
    unsafe { JOB = None }
}
