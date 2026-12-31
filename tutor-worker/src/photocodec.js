// The picture engine (photo-codec/, Rust and libwebp as WebAssembly): reads JPEG, PNG/APNG, GIF and WebP, walks every
// frame as a viewer sees it, cuts the chosen window, writes a clean WebP (no EXIF, no location) and the sheets the check looks at.
const ERR = { 1: 'unsupported', 2: 'broken', 3: 'too_large' };
export class PhotoError extends Error { constructor(code) { super(ERR[code] || 'broken'); this.reason = this.message; } }

export class Photo {
    constructor(module, file, limits) {
        const x = this.x = new WebAssembly.Instance(module, {}).exports;
        const p = x.grab_bytes(file.length);
        this.bytes().set(file, p);
        const e = x.open(p, file.length, limits.pixels, limits.frames, limits.total);
        if (e) throw new PhotoError(e);
        const [kind, w, h, frames] = this.info();
        Object.assign(this, { kind, w, h, frames });
    }
    bytes() { return new Uint8Array(this.x.memory.buffer); }
    info() { return Array.from(new Uint32Array(this.x.memory.buffer, this.x.info_ptr(), 8)); }
    take(n) { const at = this.x.taken_ptr(); return this.bytes().slice(at, at + n); }

    begin(box, out) {
        this.sheets = [];
        this.x.begin(box.x, box.y, box.width, box.height, out.w, out.h, out.q, out.m, out.budget);
        const i = this.info();
        this.cost = (this.w * this.h * 8 + i[5] * i[6] * 100) / 1e6 + 2;   // about how long a frame takes, in ms
    }
    // one frame; false when there are no more
    step() {
        const r = this.x.step();
        if (r < 0) throw new PhotoError(-r);
        if (r === 1) this.collect(0);
        return r === 1;
    }
    collect(last) { let n; while ((n = this.x.take_sheet(last))) this.sheets.push(this.take(n)); }
    end() {
        this.collect(1);
        const n = this.x.finish();
        if (!n) throw new PhotoError(2);
        return { file: this.take(n), sheets: this.sheets, animated: this.frames > 1 };
    }
    still(side, q) { return this.take(this.x.still(side, q)); }
    get written() { return this.x.written(); }
}
