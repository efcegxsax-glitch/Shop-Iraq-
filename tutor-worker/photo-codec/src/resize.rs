//! Area averaging: every source pixel under the window counts, by how much of it is covered.

/// For one axis: per output pixel, the first source pixel and the 0..=65536 weights that follow it
pub struct Axis {
    pub at: Vec<(u32, u32, u32)>, // source start, count, first weight
    pub w: Vec<u32>,
}
pub fn axis(from: f64, to: f64, src: usize, out: usize) -> Axis {
    let k = (to - from) / out as f64;
    let (mut at, mut w) = (Vec::with_capacity(out), Vec::new());
    for i in 0..out {
        let a = (from + i as f64 * k).clamp(0., src as f64 - 1e-6);
        let b = (from + (i + 1) as f64 * k).clamp(a + 1e-6, src as f64);
        // a window smaller than a pixel still blends the two it lies between
        let (a, b) = if b - a < 1. {
            let m = (a + b) / 2.;
            let l = (m - 0.5).clamp(0., (src as f64 - 1.).max(0.));
            (l, (l + 1.).min(src as f64))
        } else {
            (a, b)
        };
        let s = a.floor() as usize;
        let e = (b.ceil() as usize).min(src).max(s + 1);
        let first = w.len();
        let total = b - a;
        let mut sum = 0u32;
        for p in s..e {
            let c = ((p as f64 + 1.).min(b) - (p as f64).max(a)).max(0.) / total;
            let v = (c * 65536.).round() as u32;
            sum += v;
            w.push(v);
        }
        // the weights add up to exactly one
        let big = (first..w.len()).max_by_key(|&q| w[q]).unwrap();
        w[big] = (w[big] as i64 + 65536 - sum as i64) as u32;
        at.push((s as u32, (e - s) as u32, first as u32));
    }
    Axis { at, w }
}

/// rows(y, line): fills one source line of RGB
pub fn run(rows: &mut dyn FnMut(usize, &mut [u8]), ax: &Axis, ay: &Axis, src_w: usize) -> Vec<u8> {
    let (ow, oh) = (ax.at.len(), ay.at.len());
    let mut out = vec![0u8; ow * oh * 3];
    let mut line = vec![0u8; src_w * 3];
    let mut flat = vec![0f32; ow * 3];
    let mut have = usize::MAX;
    let mut acc = vec![0f32; ow * 3];
    for (oy, &(sy, n, wy)) in ay.at.iter().enumerate() {
        acc.iter_mut().for_each(|a| *a = 0.);
        for i in 0..n as usize {
            let y = sy as usize + i;
            let k = ay.w[wy as usize + i] as f32 / 65536.;
            if k == 0. {
                continue;
            }
            if have != y {
                rows(y, &mut line);
                squash(&line, &mut flat, ax);
                have = y;
            }
            for (a, f) in acc.iter_mut().zip(&flat) {
                *a += *f * k;
            }
        }
        for (o, a) in out[oy * ow * 3..(oy + 1) * ow * 3].iter_mut().zip(&acc) {
            *o = (*a + 0.5) as u8;
        }
    }
    out
}

fn squash(line: &[u8], flat: &mut [f32], ax: &Axis) {
    for (o, &(s, n, wi)) in flat.chunks_exact_mut(3).zip(&ax.at) {
        let px = &line[s as usize * 3..(s + n) as usize * 3];
        if n == 1 {
            o[0] = px[0] as f32;
            o[1] = px[1] as f32;
            o[2] = px[2] as f32;
            continue;
        }
        let ws = &ax.w[wi as usize..(wi + n) as usize];
        let (mut r, mut g, mut b) = (0u32, 0u32, 0u32);
        for (p, &w) in px.chunks_exact(3).zip(ws) {
            r += p[0] as u32 * w;
            g += p[1] as u32 * w;
            b += p[2] as u32 * w;
        }
        o[0] = r as f32 / 65536.;
        o[1] = g as f32 / 65536.;
        o[2] = b as f32 / 65536.;
    }
}

pub fn rgb(src: &[u8], w: usize, h: usize, win: (f64, f64, f64, f64), ow: usize, oh: usize) -> Vec<u8> {
    let ax = axis(win.0, win.0 + win.2, w, ow);
    let ay = axis(win.1, win.1 + win.3, h, oh);
    run(&mut |y, line| line.copy_from_slice(&src[y * w * 3..(y + 1) * w * 3]), &ax, &ay, w)
}
