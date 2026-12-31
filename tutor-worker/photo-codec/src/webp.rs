//! The published picture. A still is one lossy frame; an animation keeps every frame's time and
//! stores only the part that changed. Nothing from the original file is copied (no EXIF, no location).
use libwebp_sys as w;
use std::mem::MaybeUninit;

pub struct Writer {
    w: usize,
    h: usize,
    animated: bool,
    frames: u32,
    loops: u32,
    q: f32,
    method: u32,
    budget: usize,
    body: Vec<u8>,
    shown: Vec<u8>,     // what a viewer has on screen now
    last: Option<usize>, // where the last frame's header starts, to make it longer
    n: u32,
    seen: u32,
}

unsafe extern "C" fn write(data: *const u8, n: usize, pic: *const w::WebPPicture) -> i32 {
    let v = &mut *((*pic).custom_ptr as *mut Vec<u8>);
    v.extend_from_slice(std::slice::from_raw_parts(data, n));
    1
}

fn encode(rgb: &[u8], stride: usize, x: usize, y: usize, cw: usize, ch: usize, q: f32, method: u32) -> Option<Vec<u8>> {
    unsafe {
        let mut c = MaybeUninit::<w::WebPConfig>::uninit();
        if w::WebPConfigInitInternal(c.as_mut_ptr(), w::WebPPreset::WEBP_PRESET_PICTURE, q, w::WEBP_ENCODER_ABI_VERSION as i32) == 0 {
            return None;
        }
        let mut c = c.assume_init();
        c.method = method as i32;
        let mut p = MaybeUninit::<w::WebPPicture>::uninit();
        if w::WebPPictureInitInternal(p.as_mut_ptr(), w::WEBP_ENCODER_ABI_VERSION as i32) == 0 {
            return None;
        }
        let mut p = p.assume_init();
        p.width = cw as i32;
        p.height = ch as i32;
        let mut v: Vec<u8> = Vec::with_capacity(cw * ch / 8 + 64);
        p.writer = Some(write);
        p.custom_ptr = &mut v as *mut _ as *mut _;
        let at = (y * stride + x) * 3;
        let ok = w::WebPPictureImportRGB(&mut p, rgb[at..].as_ptr(), (stride * 3) as i32) != 0 && w::WebPEncode(&c, &mut p) != 0;
        w::WebPPictureFree(&mut p);
        ok.then_some(v)
    }
}

/// The 'VP8 ' chunk out of a one-frame file
fn chunk(file: &[u8]) -> Option<&[u8]> {
    let mut at = 12;
    while at + 8 <= file.len() {
        let n = u32::from_le_bytes(file[at + 4..at + 8].try_into().ok()?) as usize;
        let end = at + 8 + n + (n & 1);
        if &file[at..at + 4] == b"VP8 " {
            return file.get(at..end.min(file.len()));
        }
        at = end;
    }
    None
}
fn u24(v: &mut Vec<u8>, n: usize) {
    v.extend_from_slice(&(n as u32).to_le_bytes()[..3]);
}

impl Writer {
    pub fn new(ow: usize, oh: usize, frames: u32, loops: u32, q: f32, method: u32, budget: usize) -> Self {
        Writer { w: ow, h: oh, animated: frames > 1, frames, loops, q, method, budget, body: vec![], shown: vec![], last: None, n: 0, seen: 0 }
    }
    pub fn len(&self) -> usize {
        self.body.len()
    }

    /// The smallest even-cornered box holding everything that changed
    fn changed(&self, rgb: &[u8]) -> Option<(usize, usize, usize, usize)> {
        if self.shown.is_empty() {
            return Some((0, 0, self.w, self.h));
        }
        let row = self.w * 3;
        let near = |a: &[u8], b: &[u8]| a == b || a.iter().zip(b).all(|(p, q)| p.abs_diff(*q) <= 2);
        let line = |y: usize| near(&rgb[y * row..(y + 1) * row], &self.shown[y * row..(y + 1) * row]);
        let top = (0..self.h).find(|&y| !line(y))?;
        let bottom = (top..self.h).rev().find(|&y| !line(y))? + 1;
        let (mut l, mut r) = (self.w, 0);
        for y in top..bottom {
            let (a, b) = (&rgb[y * row..(y + 1) * row], &self.shown[y * row..(y + 1) * row]);
            let px = |x: usize| near(&a[x * 3..x * 3 + 3], &b[x * 3..x * 3 + 3]);
            if let Some(x) = (0..l).find(|&x| !px(x)) {
                l = x;
            }
            if let Some(x) = (r..self.w).rev().find(|&x| !px(x)) {
                r = x + 1;
            }
        }
        let (l, top) = (l & !1, top & !1);
        Some((l, top, r - l, bottom - top))
    }

    pub fn frame(&mut self, rgb: &[u8], delay: u32) -> bool {
        self.seen += 1;
        if !self.animated {
            if self.n == 0 {
                let Some(v) = encode(rgb, self.w, 0, 0, self.w, self.h, self.q, self.method) else { return false };
                self.body = v;
                self.n = 1;
            }
            return true;
        }
        let Some((x, y, cw, ch)) = self.changed(rgb) else {
            // nothing moved: the frame on screen just stays longer
            if let Some(at) = self.last {
                let d = u32::from_le_bytes([self.body[at + 20], self.body[at + 21], self.body[at + 22], 0]) + delay;
                self.body[at + 20..at + 23].copy_from_slice(&d.min(0xff_ffff).to_le_bytes()[..3]);
            }
            return true;
        };
        // the quality gives a little when the file runs ahead of its share
        let share = self.budget as f64 * self.seen as f64 / self.frames.max(1) as f64;
        let over = self.body.len() as f64 / share.max(1.);
        let q = if self.seen < 4 { self.q } else { (self.q as f64 / over.max(1.)).max(28.).min(self.q as f64) as f32 };
        let Some(file) = encode(rgb, self.w, x, y, cw, ch, q, self.method) else { return false };
        let Some(c) = chunk(&file) else { return false };
        self.last = Some(self.body.len());
        self.body.extend_from_slice(b"ANMF");
        self.body.extend_from_slice(&((16 + c.len() + (c.len() & 1)) as u32).to_le_bytes());
        u24(&mut self.body, x / 2);
        u24(&mut self.body, y / 2);
        u24(&mut self.body, cw - 1);
        u24(&mut self.body, ch - 1);
        u24(&mut self.body, delay.min(0xff_ffff) as usize);
        self.body.push(2); // draw over what is there, keep it after
        self.body.extend_from_slice(c);
        if c.len() & 1 == 1 {
            self.body.push(0);
        }
        self.n += 1;
        if self.shown.is_empty() {
            self.shown = rgb.to_vec();
        } else {
            for r in y..y + ch {
                let a = (r * self.w + x) * 3..(r * self.w + x + cw) * 3;
                self.shown[a.clone()].copy_from_slice(&rgb[a]);
            }
        }
        true
    }

    pub fn done(self) -> (Vec<u8>, u32) {
        if !self.animated {
            return (self.body, self.n);
        }
        let mut v = Vec::with_capacity(self.body.len() + 64);
        v.extend_from_slice(b"RIFF\0\0\0\0WEBPVP8X");
        v.extend_from_slice(&10u32.to_le_bytes());
        v.extend_from_slice(&[2, 0, 0, 0]);
        u24(&mut v, self.w - 1);
        u24(&mut v, self.h - 1);
        v.extend_from_slice(b"ANIM");
        v.extend_from_slice(&6u32.to_le_bytes());
        v.extend_from_slice(&[255, 255, 255, 255]);
        v.extend_from_slice(&(self.loops.min(65535) as u16).to_le_bytes());
        v.extend_from_slice(&self.body);
        let n = (v.len() - 8) as u32;
        v[4..8].copy_from_slice(&n.to_le_bytes());
        (v, self.n)
    }
}
