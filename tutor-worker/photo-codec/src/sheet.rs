//! What the check looks at: every frame of the whole picture and every frame as published,
//! side by side on a few large sheets. A frame that looks the same as one already on a sheet
//! is not added again.
use crate::{pic, resize};

const SIDE: usize = 1536;
const GAP: usize = 6;

pub struct Sheets {
    cell: usize,
    pub full: (usize, usize),
    cut: (usize, usize),
    page: Vec<u8>,
    n: usize,
    per: usize,
    ready: Vec<Vec<u8>>,
    seen: [Vec<Vec<u8>>; 2], // the last few different frames, whole and cut
    single: bool,
    pub tiles: usize,
}

fn fit(w: usize, h: usize, side: usize) -> (usize, usize) {
    let k = (side as f64 / w as f64).min(side as f64 / h as f64).min(1.);
    (((w as f64 * k).round() as usize).clamp(1, side), ((h as f64 * k).round() as usize).clamp(1, side))
}

impl Sheets {
    pub fn new(frames: u32, w: usize, h: usize, ow: usize, oh: usize) -> Self {
        let single = frames <= 1;
        let cell = if single {
            1024
        } else if frames <= 24 {
            SIDE / 3
        } else if frames <= 90 {
            SIDE / 4
        } else {
            SIDE / 6
        };
        let side = if single { cell } else { cell - GAP };
        let per = if single { 1 } else { (SIDE / cell) * (SIDE / cell) };
        Sheets { cell, full: fit(w, h, side), cut: fit(ow, oh, side), page: vec![], n: 0, per, ready: vec![], seen: [vec![], vec![]], single, tiles: 0 }
    }

    pub fn add(&mut self, rgb: &[u8], w: usize, h: usize) {
        self.put(0, rgb, w, h);
    }
    pub fn add_cut(&mut self, rgb: &[u8], w: usize, h: usize) {
        let (cw, ch) = self.cut;
        if (cw, ch) == (w, h) {
            self.put(1, rgb, w, h);
        } else {
            let small = resize::rgb(rgb, w, h, (0., 0., w as f64, h as f64), cw, ch);
            self.put(1, &small, cw, ch);
        }
    }

    fn put(&mut self, which: usize, rgb: &[u8], w: usize, h: usize) {
        if self.seen[which].iter().any(|s| same(s, rgb, w, h)) {
            return;
        }
        if self.seen[which].len() == 6 {
            self.seen[which].remove(0);
        }
        self.seen[which].push(rgb.to_vec());
        self.tiles += 1;
        if self.single {
            self.ready.push(pic::jpeg(rgb, w, h, 88));
            return;
        }
        if self.page.is_empty() {
            self.page = vec![128u8; SIDE * SIDE * 3];
        }
        let cols = SIDE / self.cell;
        let (cx, cy) = ((self.n % cols) * self.cell, (self.n / cols) * self.cell);
        let (x, y) = (cx + (self.cell - w) / 2, cy + (self.cell - h) / 2);
        for r in 0..h {
            let at = ((y + r) * SIDE + x) * 3;
            self.page[at..at + w * 3].copy_from_slice(&rgb[r * w * 3..(r + 1) * w * 3]);
        }
        self.n += 1;
        if self.n == self.per {
            self.flush();
        }
    }

    fn flush(&mut self) {
        if self.n > 0 {
            let cols = SIDE / self.cell;
            let rows = self.n.div_ceil(cols);
            self.ready.push(pic::jpeg(&self.page[..rows * self.cell * SIDE * 3], SIDE, rows * self.cell, 78));
            self.page.fill(128);
            self.n = 0;
        }
    }

    pub fn take(&mut self, last: bool) -> Option<Vec<u8>> {
        if last {
            self.flush();
        }
        if self.ready.is_empty() {
            None
        } else {
            Some(self.ready.remove(0))
        }
    }
}

/// The same to the eye: no small block differs by more than a hair, and no pixel by much
fn same(a: &[u8], b: &[u8], w: usize, h: usize) -> bool {
    if a.len() != b.len() {
        return false;
    }
    const B: usize = 8;
    for by in (0..h).step_by(B) {
        for bx in (0..w).step_by(B) {
            let (mut sum, mut n) = (0u32, 0u32);
            for y in by..(by + B).min(h) {
                let r = (y * w + bx) * 3..(y * w + (bx + B).min(w)) * 3;
                for (p, q) in a[r.clone()].iter().zip(&b[r]) {
                    let d = p.abs_diff(*q) as u32;
                    if d > 28 {
                        return false;
                    }
                    sum += d;
                    n += 1;
                }
            }
            if sum > n * 3 {
                return false;
            }
        }
    }
    true
}
