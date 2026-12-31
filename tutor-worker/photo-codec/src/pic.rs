use jpeg_encoder::{ColorType, Encoder, SamplingFactor};

pub fn jpeg(rgb: &[u8], w: usize, h: usize, q: u8) -> Vec<u8> {
    let mut v = Vec::with_capacity(w * h / 4);
    let mut e = Encoder::new(&mut v, q);
    e.set_sampling_factor(SamplingFactor::F_2_2);
    match e.encode(rgb, w as u16, h as u16, ColorType::Rgb) {
        Ok(()) => v,
        Err(_) => vec![],
    }
}
