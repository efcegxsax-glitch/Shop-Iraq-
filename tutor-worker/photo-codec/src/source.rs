//! Reads the uploaded file: its real kind, size and number of frames (never what the sender says),
//! then each frame as a viewer sees it, drawn over white.
use crate::resize::{self, Axis};
use crate::{E_BROKEN, E_FORMAT, E_SIZE};
use libwebp_sys as w;
use std::io::Cursor;

/// The most pixels held at once: a larger still is read smaller, a larger animation is refused
const STILL: usize = 8_600_000;
const MOVING: usize = 6_300_000;
const WHOLE: usize = 16_800_000; // kinds that can only be read at full size

type Data = &'static [u8];

enum Reader {
    /// A still, already in memory as RGB (maybe smaller than the original), and how it is turned (EXIF 1..=8)
    Still { px: Vec<u8>, w: usize, h: usize, turn: u8, used: bool },
    Gif { d: Box<gif::Decoder<Data>>, canvas: Vec<u8>, line: Vec<u8> },
    WebP { d: *mut w::WebPAnimDecoder, canvas: *const u8, at: i32 },
    Png { r: Box<png::Reader<Cursor<Data>>>, canvas: Vec<u8>, buf: Vec<u8>, left: u32, first_hidden: bool },
}

pub struct Source {
    pub kind: u8, // 1 JPEG, 2 PNG, 3 GIF, 4 WebP
    pub w: usize,
    pub h: usize,
    pub frames: u32,
    pub loops: u32, // 0 = for ever
    pub delay: u32, // of the frame on screen, ms
    left: u32,
    r: Reader,
    undo: Undo,
    data: *mut [u8],
}

/// What has to happen to the canvas before the next GIF/APNG frame
enum Undo {
    No,
    Clear(usize, usize, usize, usize),
    Back(Vec<u8>, usize, usize, usize, usize),
}

impl Drop for Source {
    fn drop(&mut self) {
        if let Reader::WebP { d, .. } = self.r {
            unsafe { w::WebPAnimDecoderDelete(d) }
        }
        // the readers borrow the file: they go first
        self.r = Reader::Still { px: vec![], w: 0, h: 0, turn: 1, used: true };
        unsafe { drop(Box::from_raw(self.data)) }
    }
}

fn ms(v: u32) -> u32 {
    // viewers show a frame marked 0 or 10 ms for 100 ms
    if v <= 10 { 100 } else { v }
}

fn over_white(px: &[u8], line: &mut [u8]) {
    for (o, p) in line.chunks_exact_mut(3).zip(px.chunks_exact(4)) {
        match p[3] {
            255 => o.copy_from_slice(&p[..3]),
            0 => o.fill(255),
            a => {
                let a = a as u32;
                for i in 0..3 {
                    o[i] = ((p[i] as u32 * a + 255 * (255 - a) + 127) / 255) as u8;
                }
            }
        }
    }
}

/// The turn (1..=8) an EXIF block asks for
fn exif_turn(e: &[u8]) -> u8 {
    let t = if e.starts_with(b"Exif\0\0") { &e[6..] } else { e };
    let le = t.starts_with(b"II");
    if !le && !t.starts_with(b"MM") {
        return 1;
    }
    let u16_ = |o: usize| t.get(o..o + 2).map(|b| if le { u16::from_le_bytes([b[0], b[1]]) } else { u16::from_be_bytes([b[0], b[1]]) });
    let u32_ = |o: usize| t.get(o..o + 4).map(|b| if le { u32::from_le_bytes([b[0], b[1], b[2], b[3]]) } else { u32::from_be_bytes([b[0], b[1], b[2], b[3]]) });
    let Some(d) = u32_(4).map(|v| v as usize) else { return 1 };
    let Some(n) = d.checked_add(2).and_then(|_| u16_(d)) else { return 1 };
    for i in 0..(n as usize).min(200) {
        let Some(at) = d.checked_add(2 + i * 12) else { break };
        if at > t.len() {
            break;
        }
        if u16_(at) == Some(0x112) {
            return match u16_(at + 8) {
                Some(v @ 1..=8) => v as u8,
                _ => 1,
            };
        }
    }
    1
}

impl Source {
    pub fn open(data: Vec<u8>, max_px: f64, max_frames: u32, max_total: f64) -> Result<Source, i32> {
        let raw = Box::into_raw(data.into_boxed_slice());
        let d: Data = unsafe { &*raw };
        match Self::read(d, max_px, max_frames, max_total) {
            Ok(mut s) => {
                s.data = raw;
                s.left = s.frames;
                Ok(s)
            }
            Err(e) => {
                unsafe { drop(Box::from_raw(raw)) }
                Err(e)
            }
        }
    }

    fn read(d: Data, max_px: f64, max_frames: u32, max_total: f64) -> Result<Source, i32> {
        let mk = |kind, w, h, frames, loops, r| Source { kind, w, h, frames, loops, delay: 0, left: 0, r, undo: Undo::No, data: std::ptr::slice_from_raw_parts_mut(std::ptr::NonNull::dangling().as_ptr(), 0) };
        let check = |w: usize, h: usize, n: u32| {
            let px = w as f64 * h as f64;
            if w == 0 || h == 0 || n == 0 {
                Err(E_BROKEN)
            } else if px > max_px || n > max_frames || px * n as f64 > max_total || (n > 1 && w * h > MOVING) {
                Err(E_SIZE)
            } else {
                Ok(())
            }
        };
        if d.starts_with(&[0xff, 0xd8]) {
            return jpeg(d, check).map(|(r, w, h)| mk(1, w, h, 1, 0, r));
        }
        if d.starts_with(b"\x89PNG\r\n\x1a\n") {
            return png_open(d, check).map(|(r, w, h, n, l)| mk(2, w, h, n, l, r));
        }
        if d.starts_with(b"GIF8") {
            let mut o = gif::DecodeOptions::new();
            o.skip_frame_decoding(true);
            let mut g = o.read_info(d).map_err(|_| E_BROKEN)?;
            let (cw, ch) = (g.width() as usize, g.height() as usize);
            check(cw, ch, 1)?;
            let mut n = 0;
            while let Some(_) = g.next_frame_info().map_err(|_| E_BROKEN)? {
                n += 1;
                check(cw, ch, n)?;
            }
            check(cw, ch, n)?;
            let loops = match g.repeat() {
                gif::Repeat::Infinite => 0,
                gif::Repeat::Finite(0) => 1,
                gif::Repeat::Finite(x) => x as u32 + 1,
            };
            let mut o = gif::DecodeOptions::new();
            o.set_color_output(gif::ColorOutput::Indexed);
            o.check_frame_consistency(false);
            let g = o.read_info(d).map_err(|_| E_BROKEN)?;
            return Ok(mk(3, cw, ch, n, loops, Reader::Gif { d: Box::new(g), canvas: vec![0; cw * ch * 4], line: vec![] }));
        }
        if d.len() > 16 && d.starts_with(b"RIFF") && &d[8..12] == b"WEBP" {
            return webp_open(d, check).map(|(r, w, h, n, l)| mk(4, w, h, n, l, r));
        }
        Err(E_FORMAT)
    }

    /// Moves on to the next frame. false = that was the last one
    pub fn next(&mut self) -> Result<bool, i32> {
        if self.left == 0 {
            return Ok(false);
        }
        let (cw, ch) = (self.w, self.h);
        match &mut self.r {
            Reader::Still { used, .. } => {
                *used = true;
                self.delay = 0;
            }
            Reader::WebP { d, canvas, at } => unsafe {
                let mut p = std::ptr::null_mut();
                let mut t = 0;
                if w::WebPAnimDecoderGetNext(*d, &mut p, &mut t) == 0 || p.is_null() {
                    return Err(E_BROKEN);
                }
                *canvas = p;
                self.delay = ms((t - *at).max(0) as u32);
                *at = t;
            },
            Reader::Gif { d, canvas, line } => {
                undo(&mut self.undo, canvas, cw);
                let global = d.global_palette().map(|p| p.to_vec());
                let f = d.read_next_frame().map_err(|_| E_BROKEN)?.ok_or(E_BROKEN)?;
                self.delay = ms(f.delay as u32 * 10);
                let (fx, fy, fw, fh) = (f.left as usize, f.top as usize, f.width as usize, f.height as usize);
                let (vw, vh) = (fw.min(cw.saturating_sub(fx)), fh.min(ch.saturating_sub(fy)));
                self.undo = match f.dispose {
                    gif::DisposalMethod::Background => Undo::Clear(fx, fy, vw, vh),
                    gif::DisposalMethod::Previous => keep(canvas, cw, fx, fy, vw, vh),
                    _ => Undo::No,
                };
                let pal = f.palette.as_deref().or(global.as_deref()).ok_or(E_BROKEN)?;
                line.clear();
                if f.buffer.len() < fw * fh {
                    return Err(E_BROKEN);
                }
                let mut table = [[0u8, 0, 0, 255]; 256];
                for (t, p) in table.iter_mut().zip(pal.chunks_exact(3)) {
                    t[..3].copy_from_slice(p);
                }
                if let Some(t) = f.transparent {
                    table[t as usize][3] = 0;
                }
                // interlaced rows are already put in order by the reader
                for y in 0..vh {
                    let from = &f.buffer[y * fw..y * fw + vw];
                    let at = ((fy + y) * cw + fx) * 4;
                    for (o, &i) in canvas[at..at + vw * 4].chunks_exact_mut(4).zip(from) {
                        let c = table[i as usize];
                        if c[3] != 0 {
                            o.copy_from_slice(&c);
                        }
                    }
                }
            }
            Reader::Png { r, canvas, buf, left, first_hidden } => {
                undo(&mut self.undo, canvas, cw);
                if *first_hidden {
                    r.next_frame(buf).map_err(|_| E_BROKEN)?;
                    *first_hidden = false;
                }
                let o = r.next_frame(buf).map_err(|_| E_BROKEN)?;
                *left -= 1;
                let fc = r.info().frame_control.ok_or(E_BROKEN)?;
                let den = if fc.delay_den == 0 { 100 } else { fc.delay_den as u32 };
                self.delay = ms(fc.delay_num as u32 * 1000 / den);
                let (fx, fy, fw, fh) = (fc.x_offset as usize, fc.y_offset as usize, fc.width as usize, fc.height as usize);
                if fx + fw > cw || fy + fh > ch {
                    return Err(E_BROKEN);
                }
                self.undo = match fc.dispose_op {
                    png::DisposeOp::Background => Undo::Clear(fx, fy, fw, fh),
                    png::DisposeOp::Previous => keep(canvas, cw, fx, fy, fw, fh),
                    _ => Undo::No,
                };
                let ch_n = o.color_type.samples();
                let over = matches!(fc.blend_op, png::BlendOp::Over);
                for y in 0..fh {
                    let from = &buf[y * o.line_size..y * o.line_size + fw * ch_n];
                    let at = ((fy + y) * cw + fx) * 4;
                    for (d, s) in canvas[at..at + fw * 4].chunks_exact_mut(4).zip(from.chunks_exact(ch_n)) {
                        let c = rgba(s);
                        if !over || c[3] == 255 {
                            d.copy_from_slice(&c);
                        } else if c[3] != 0 {
                            blend(d, c);
                        }
                    }
                }
            }
        }
        self.left -= 1;
        Ok(true)
    }

    /// The window (fractions of the picture as seen) of this frame, at ow x oh, RGB
    pub fn cut(&self, c: (f64, f64, f64, f64), ow: usize, oh: usize) -> Vec<u8> {
        let (cw, ch) = (self.w, self.h);
        let axes = |w: usize, h: usize, c: (f64, f64, f64, f64), ow, oh| -> (Axis, Axis) {
            (resize::axis(c.0 * w as f64, (c.0 + c.2) * w as f64, w, ow), resize::axis(c.1 * h as f64, (c.1 + c.3) * h as f64, h, oh))
        };
        match &self.r {
            Reader::Still { px, w, h, turn, .. } => {
                let (rc, rw, rh) = unturn(*turn, c, ow, oh);
                let (ax, ay) = axes(*w, *h, rc, rw, rh);
                let got = resize::run(&mut |y, line| line.copy_from_slice(&px[y * w * 3..(y + 1) * w * 3]), &ax, &ay, *w);
                turned(*turn, got, rw, rh, ow, oh)
            }
            Reader::WebP { canvas, .. } => {
                if canvas.is_null() {
                    return vec![255; ow * oh * 3];
                }
                let all = unsafe { std::slice::from_raw_parts(*canvas, cw * ch * 4) };
                let (ax, ay) = axes(cw, ch, c, ow, oh);
                resize::run(&mut |y, line| over_white(&all[y * cw * 4..(y + 1) * cw * 4], line), &ax, &ay, cw)
            }
            Reader::Gif { canvas, .. } | Reader::Png { canvas, .. } => {
                let (ax, ay) = axes(cw, ch, c, ow, oh);
                resize::run(&mut |y, line| over_white(&canvas[y * cw * 4..(y + 1) * cw * 4], line), &ax, &ay, cw)
            }
        }
    }
}

fn rgba(s: &[u8]) -> [u8; 4] {
    match s.len() {
        1 => [s[0], s[0], s[0], 255],
        2 => [s[0], s[0], s[0], s[1]],
        3 => [s[0], s[1], s[2], 255],
        _ => [s[0], s[1], s[2], s[3]],
    }
}
fn blend(d: &mut [u8], s: [u8; 4]) {
    let (sa, da) = (s[3] as u32, d[3] as u32);
    let oa = sa * 255 + da * (255 - sa); // times 255
    if oa == 0 {
        return;
    }
    for i in 0..3 {
        d[i] = ((s[i] as u32 * sa * 255 + d[i] as u32 * da * (255 - sa) + oa / 2) / oa) as u8;
    }
    d[3] = ((oa + 127) / 255) as u8;
}

fn keep(canvas: &[u8], cw: usize, x: usize, y: usize, w: usize, h: usize) -> Undo {
    let mut v = Vec::with_capacity(w * h * 4);
    for r in y..y + h {
        v.extend_from_slice(&canvas[(r * cw + x) * 4..(r * cw + x + w) * 4]);
    }
    Undo::Back(v, x, y, w, h)
}
fn undo(u: &mut Undo, canvas: &mut [u8], cw: usize) {
    match std::mem::replace(u, Undo::No) {
        Undo::No => {}
        Undo::Clear(x, y, w, h) => {
            for r in y..y + h {
                canvas[(r * cw + x) * 4..(r * cw + x + w) * 4].fill(0);
            }
        }
        Undo::Back(v, x, y, w, h) => {
            if w > 0 {
                for (i, row) in v.chunks_exact(w * 4).take(h).enumerate() {
                    let at = ((y + i) * cw + x) * 4;
                    canvas[at..at + w * 4].copy_from_slice(row);
                }
            }
        }
    }
}

/// A window on the picture as seen, as a window on the file's own pixels
fn unturn(t: u8, (x, y, w, h): (f64, f64, f64, f64), ow: usize, oh: usize) -> ((f64, f64, f64, f64), usize, usize) {
    match t {
        2 => ((1. - x - w, y, w, h), ow, oh),
        3 => ((1. - x - w, 1. - y - h, w, h), ow, oh),
        4 => ((x, 1. - y - h, w, h), ow, oh),
        5 => ((y, x, h, w), oh, ow),
        6 => ((y, 1. - x - w, h, w), oh, ow),
        7 => ((1. - y - h, 1. - x - w, h, w), oh, ow),
        8 => ((1. - y - h, x, h, w), oh, ow),
        _ => ((x, y, w, h), ow, oh),
    }
}
fn turned(t: u8, px: Vec<u8>, rw: usize, rh: usize, ow: usize, oh: usize) -> Vec<u8> {
    if !(2..=8).contains(&t) {
        return px;
    }
    let mut out = vec![0; ow * oh * 3];
    for y in 0..oh {
        for x in 0..ow {
            let (sx, sy) = match t {
                2 => (rw - 1 - x, y),
                3 => (rw - 1 - x, rh - 1 - y),
                4 => (x, rh - 1 - y),
                5 => (y, x),
                6 => (y, rh - 1 - x),
                7 => (rw - 1 - y, rh - 1 - x),
                _ => (rw - 1 - y, x),
            };
            let (a, b) = ((y * ow + x) * 3, (sy * rw + sx) * 3);
            out[a..a + 3].copy_from_slice(&px[b..b + 3]);
        }
    }
    out
}

type Check<'a> = &'a dyn Fn(usize, usize, u32) -> Result<(), i32>;

fn jpeg(d: Data, check: impl Fn(usize, usize, u32) -> Result<(), i32>) -> Result<(Reader, usize, usize), i32> {
    let mut j = jpeg_decoder::Decoder::new(d);
    j.read_info().map_err(|_| E_BROKEN)?;
    let i = j.info().ok_or(E_BROKEN)?;
    let (fw, fh) = (i.width as usize, i.height as usize);
    check(fw, fh, 1)?;
    // a progressive file keeps all its coefficients in memory
    if matches!(i.coding_process, jpeg_decoder::CodingProcess::DctProgressive) && fw * fh > 14_000_000 {
        return Err(E_SIZE);
    }
    let mut k = 1;
    while k < 8 && (fw / k) * (fh / k) > STILL {
        k *= 2;
    }
    if k > 1 {
        j.scale((fw / k).max(1) as u16, (fh / k).max(1) as u16).map_err(|_| E_BROKEN)?;
    }
    let px = j.decode().map_err(|_| E_BROKEN)?;
    let i = j.info().ok_or(E_BROKEN)?;
    let (w, h) = (i.width as usize, i.height as usize);
    let turn = j.exif_data().map_or(1, exif_turn);
    use jpeg_decoder::PixelFormat as P;
    let px = match i.pixel_format {
        P::RGB24 => px,
        P::L8 => px.iter().flat_map(|&v| [v, v, v]).collect(),
        P::L16 => px.chunks_exact(2).flat_map(|v| [v[1], v[1], v[1]]).collect(),
        P::CMYK32 => px
            .chunks_exact(4)
            .flat_map(|c| {
                let k = 255 - c[3] as u32;
                [((255 - c[0] as u32) * k / 255) as u8, ((255 - c[1] as u32) * k / 255) as u8, ((255 - c[2] as u32) * k / 255) as u8]
            })
            .collect(),
    };
    if px.len() < w * h * 3 {
        return Err(E_BROKEN);
    }
    let (sw, sh) = if turn >= 5 { (fh, fw) } else { (fw, fh) };
    Ok((Reader::Still { px, w, h, turn, used: false }, sw, sh))
}

fn png_open(d: Data, check: impl Fn(usize, usize, u32) -> Result<(), i32>) -> Result<(Reader, usize, usize, u32, u32), i32> {
    let mut dec = png::Decoder::new_with_limits(Cursor::new(d), png::Limits { bytes: 40 << 20 });
    dec.set_transformations(png::Transformations::normalize_to_color8());
    dec.set_ignore_text_chunk(true);
    dec.set_ignore_iccp_chunk(true);
    let mut r = dec.read_info().map_err(|_| E_BROKEN)?;
    let (w, h, ac, fc, laced) = {
        let i = r.info();
        (i.width as usize, i.height as usize, i.animation_control, i.frame_control, i.interlaced)
    };
    if let Some(a) = ac.filter(|a| a.num_frames > 1) {
        check(w, h, a.num_frames)?;
        let n = r.output_buffer_size().ok_or(E_SIZE)?;
        return Ok((Reader::Png { r: Box::new(r), canvas: vec![0; w * h * 4], buf: vec![0; n], left: a.num_frames, first_hidden: fc.is_none() }, w, h, a.num_frames, a.num_plays));
    }
    check(w, h, 1)?;
    let n = r.output_color_type().0.samples();
    let mut k = 1;
    while (w / k) * (h / k) > STILL {
        k += 1;
    }
    if laced {
        if w * h > WHOLE {
            return Err(E_SIZE);
        }
        let mut buf = vec![0; r.output_buffer_size().ok_or(E_SIZE)?];
        let o = r.next_frame(&mut buf).map_err(|_| E_BROKEN)?;
        let (mut four, mut line, mut px) = (vec![0u8; w * 4], vec![0u8; w * 3], Vec::with_capacity(w * h * 3));
        for row in buf.chunks_exact(o.line_size).take(h) {
            for (f, s) in four.chunks_exact_mut(4).zip(row.chunks_exact(n)) {
                f.copy_from_slice(&rgba(s));
            }
            over_white(&four, &mut line);
            px.extend_from_slice(&line);
        }
        return Ok((Reader::Still { px, w, h, turn: 1, used: false }, w, h, 1, 0));
    }
    // row by row, so a very large picture never sits in memory whole
    let (sw, sh) = ((w / k).max(1), (h / k).max(1));
    let mut px = Vec::with_capacity(sw * sh * 3);
    let (mut four, mut line) = (vec![0u8; w * 4], vec![0u8; w * 3]);
    let mut sum = vec![0u32; sw * 3];
    for y in 0..h {
        let row = r.next_row().map_err(|_| E_BROKEN)?.ok_or(E_BROKEN)?;
        for (f, s) in four.chunks_exact_mut(4).zip(row.data().chunks_exact(n)) {
            f.copy_from_slice(&rgba(s));
        }
        over_white(&four, &mut line);
        if k == 1 {
            px.extend_from_slice(&line);
        } else if y / k < sh {
            for (o, s) in sum.chunks_exact_mut(3).zip(line.chunks_exact(3 * k)) {
                for p in s.chunks_exact(3) {
                    o[0] += p[0] as u32;
                    o[1] += p[1] as u32;
                    o[2] += p[2] as u32;
                }
            }
            if y % k == k - 1 {
                let a = (k * k) as u32;
                px.extend(sum.iter().map(|v| ((v + a / 2) / a) as u8));
                sum.fill(0);
            }
        }
    }
    Ok((Reader::Still { px, w: sw, h: sh, turn: 1, used: false }, w, h, 1, 0))
}

fn webp_open(d: Data, check: impl Fn(usize, usize, u32) -> Result<(), i32>) -> Result<(Reader, usize, usize, u32, u32), i32> {
    let c: Check = &check;
    unsafe {
        let mut f = std::mem::zeroed::<w::WebPBitstreamFeatures>();
        if w::WebPGetFeaturesInternal(d.as_ptr(), d.len(), &mut f, w::WEBP_DECODER_ABI_VERSION as i32) != w::VP8StatusCode::VP8_STATUS_OK {
            return Err(E_BROKEN);
        }
        let (fw, fh) = (f.width as usize, f.height as usize);
        c(fw, fh, 1)?;
        if f.has_animation != 0 {
            // counted before anything large is made
            let mut o = std::mem::zeroed::<w::WebPAnimDecoderOptions>();
            w::WebPAnimDecoderOptionsInitInternal(&mut o, w::WEBP_DEMUX_ABI_VERSION as i32);
            o.color_mode = w::WEBP_CSP_MODE::MODE_RGBA;
            o.use_threads = 0;
            if fw * fh > MOVING {
                return Err(E_SIZE);
            }
            let wd = w::WebPData { bytes: d.as_ptr(), size: d.len() };
            let a = w::WebPAnimDecoderNewInternal(&wd, &o, w::WEBP_DEMUX_ABI_VERSION as i32);
            if a.is_null() {
                return Err(E_BROKEN);
            }
            let mut i = std::mem::zeroed::<w::WebPAnimInfo>();
            w::WebPAnimDecoderGetInfo(a, &mut i);
            if let Err(e) = c(i.canvas_width as usize, i.canvas_height as usize, i.frame_count) {
                w::WebPAnimDecoderDelete(a);
                return Err(e);
            }
            return Ok((Reader::WebP { d: a, canvas: std::ptr::null(), at: 0 }, i.canvas_width as usize, i.canvas_height as usize, i.frame_count, i.loop_count));
        }
        if f.format != 1 && fw * fh > WHOLE {
            return Err(E_SIZE); // lossless files are always read whole
        }
        let k = ((fw * fh) as f64 / STILL as f64).sqrt().max(1.);
        let (sw, sh) = (((fw as f64 / k) as usize).max(1), ((fh as f64 / k) as usize).max(1));
        let mut cfg = std::mem::zeroed::<w::WebPDecoderConfig>();
        if w::WebPInitDecoderConfigInternal(&mut cfg, w::WEBP_DECODER_ABI_VERSION as i32) == 0 {
            return Err(E_BROKEN);
        }
        let alpha = f.has_alpha != 0;
        let n = if alpha { 4 } else { 3 };
        let mut px = vec![0u8; sw * sh * n];
        cfg.options.use_scaling = (k > 1.) as i32;
        cfg.options.scaled_width = sw as i32;
        cfg.options.scaled_height = sh as i32;
        cfg.output.colorspace = if alpha { w::WEBP_CSP_MODE::MODE_RGBA } else { w::WEBP_CSP_MODE::MODE_RGB };
        cfg.output.is_external_memory = 1;
        cfg.output.u.RGBA = w::WebPRGBABuffer { rgba: px.as_mut_ptr(), stride: (sw * n) as i32, size: px.len() };
        let st = w::WebPDecode(d.as_ptr(), d.len(), &mut cfg);
        w::WebPFreeDecBuffer(&mut cfg.output);
        if st != w::VP8StatusCode::VP8_STATUS_OK {
            return Err(E_BROKEN);
        }
        let px = if alpha {
            let mut o = vec![0u8; sw * sh * 3];
            over_white(&px, &mut o);
            o
        } else {
            px
        };
        let turn = webp_exif(d).map_or(1, exif_turn);
        let (vw, vh) = if turn >= 5 { (fh, fw) } else { (fw, fh) };
        Ok((Reader::Still { px, w: sw, h: sh, turn, used: false }, vw, vh, 1, 0))
    }
}
fn webp_exif(d: Data) -> Option<Data> {
    let mut at = 12;
    while at + 8 <= d.len() {
        let n = u32::from_le_bytes(d[at + 4..at + 8].try_into().ok()?) as usize;
        if &d[at..at + 4] == b"EXIF" {
            return d.get(at + 8..at + 8 + n);
        }
        at = at.checked_add(8 + n + (n & 1))?;
    }
    None
}
