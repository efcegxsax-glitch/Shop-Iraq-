// باركود هدية: the pictures of the panel's gift codes, drawn on this device (no code ever leaves the page).
// The QR holds the points code itself (PT-XXXX-XXXX-XXXX), error correction H, dark green on white, Tesla in the middle.
import qrcode from './vendor/qrcode.mjs';

export const SIZE = 4096;
const N = 37, HOLE = 9, QUIET = 4;          // version 5: 37 modules; the picture hides 9x9 of them (6%), H repairs up to 30%
const GREEN = '#0B3D2C', WHITE = '#FFFFFF';
let face = null;
const loadFace = () => (face ||= new Promise((ok, no) => {
    const i = new Image(); i.onload = () => ok(i); i.onerror = () => { face = null; no(new Error('صورة تسلا ما تحملت')); };
    i.src = new URL('../assets/gift-tesla.jpg', import.meta.url).href;
}));

export const isCode = (c) => /^PT-[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}$/.test(c);

export async function draw(canvas, code, size = SIZE) {
    if (!isCode(code)) throw new Error('كود غلط');
    const img = await loadFace(), q = qrcode(5, 'H'); q.addData(code, 'Alphanumeric'); q.make();
    canvas.width = canvas.height = size;
    const c = canvas.getContext('2d'); if (!c) throw new Error('الجهاز ما عنده ذاكرة تكفي');
    // whole pixels for each module, so no edge is blurred
    const m = Math.floor(size * .92 / (N + QUIET * 2)), panel = m * (N + QUIET * 2), p0 = Math.floor((size - panel) / 2), x0 = p0 + QUIET * m, k = size / 4096;
    c.fillStyle = GREEN; c.fillRect(0, 0, size, size);
    c.fillStyle = WHITE; c.beginPath(); c.roundRect(p0, p0, panel, panel, 90 * k); c.fill();
    const eye = (r, s) => (r < 7 && s < 7) || (r < 7 && s >= N - 7) || (r >= N - 7 && s < 7), a = (N - HOLE) / 2, b = a + HOLE;
    c.fillStyle = GREEN;
    for (let r = 0; r < N; r++) for (let s = 0; s < N; s++) {
        if (!q.isDark(r, s) || eye(r, s) || (r >= a && r < b && s >= a && s < b)) continue;
        c.fillRect(x0 + s * m, x0 + r * m, m, m);
    }
    for (const [r, s] of [[0, 0], [0, N - 7], [N - 7, 0]]) {
        const x = x0 + s * m, y = x0 + r * m, box = (o, w, rad, f) => { c.fillStyle = f; c.beginPath(); c.roundRect(x + o * m, y + o * m, w * m, w * m, rad * m); c.fill(); };
        box(0, 7, 1.1, GREEN); box(1, 5, .7, WHITE); box(2, 3, .6, GREEN);
    }
    const mid = x0 + N * m / 2, R = (HOLE / 2 - .35) * m;
    c.fillStyle = GREEN; c.beginPath(); c.arc(mid, mid, R, 0, 7); c.fill();
    c.save(); c.beginPath(); c.arc(mid, mid, R - .2 * m, 0, 7); c.clip(); c.imageSmoothingQuality = 'high';
    c.drawImage(img, mid - R + .2 * m, mid - R + .2 * m, (R - .2 * m) * 2, (R - .2 * m) * 2); c.restore();
    return canvas;
}

export async function png(code) {
    const cv = document.createElement('canvas');
    try {
        await draw(cv, code);
        const b = await new Promise((ok) => cv.toBlob(ok, 'image/png'));
        if (!b) throw new Error('الجهاز ما عنده ذاكرة تكفي');
        return b;
    } finally { cv.width = cv.height = 0; }  // phones give the memory back only this way
}

// ---------- ZIP, made here (stored: a PNG is compressed already). The files stay as Blobs, so a large group doesn't fill the memory. ----------
const T = Array.from({ length: 256 }, (_, n) => { for (let k = 0; k < 8; k++) n = n & 1 ? 0xEDB88320 ^ (n >>> 1) : n >>> 1; return n >>> 0; });
const crc = (b) => { let c = 0xFFFFFFFF; for (let i = 0; i < b.length; i++) c = T[(c ^ b[i]) & 255] ^ (c >>> 8); return (c ^ 0xFFFFFFFF) >>> 0; };
const rec = (sig, f) => { const b = new DataView(new ArrayBuffer(f.reduce((a, q) => a + q[0], 4))); let p = 4; b.setUint32(0, sig, true); f.forEach(([n, v]) => { if (n === 2) b.setUint16(p, v, true); else b.setUint32(p, v, true); p += n; }); return new Uint8Array(b.buffer); };
// files: [name, () => Promise<Blob>]; step(done) is told after each, and stops everything by returning false (the result is then null)
export async function zip(files, step) {
    const out = [], dir = [], enc = new TextEncoder(); let at = 0, dl = 0;
    for (let i = 0; i < files.length; i++) {
        const blob = await files[i][1](), nm = enc.encode(files[i][0]), c = crc(new Uint8Array(await blob.arrayBuffer()));
        const base = [[2, 0x800], [2, 0], [2, 0], [2, 0x21], [4, c], [4, blob.size], [4, blob.size], [2, nm.length], [2, 0]], h = rec(0x04034b50, [[2, 20], ...base]);
        const d = rec(0x02014b50, [[2, 20], [2, 20], ...base, [2, 0], [2, 0], [2, 0], [4, 0], [4, at]]);
        out.push(h, nm, blob); dir.push(d, nm); at += h.length + nm.length + blob.size; dl += d.length + nm.length;
        if (step && step(i + 1) === false) return null;
        await new Promise((f) => setTimeout(f));
    }
    return new Blob([...out, ...dir, rec(0x06054b50, [[2, 0], [2, 0], [2, files.length], [2, files.length], [4, dl], [4, at], [2, 0]])], { type: 'application/zip' });
}
