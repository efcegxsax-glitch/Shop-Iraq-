// The panel's files in Workers KV (tutor-worker/src/media.js) with a fake KV.
import { mediaName, mediaPut, mediaGet, mediaDel, mediaStat, MEDIA_MAX } from '../tutor-worker/src/media.js';
let pass = 0, fail = 0;
const ok = (c, m) => { if (c) pass++; else { fail++; console.log('FAIL', m); } };
const store = new Map();
const kv = {
    async put(k, v, o) { store.set(k, { v, o }); },
    async getWithMetadata(k) { const x = store.get(k); return x ? { value: x.v, metadata: x.o.metadata } : { value: null, metadata: null }; },
    async delete(k) { store.delete(k); },
    async list({ prefix }) { return { keys: [...store].filter(([k]) => k.startsWith(prefix)).map(([name, x]) => ({ name, metadata: x.o.metadata })), list_complete: true }; },
};
const now = 1_800_000_000_000;
const buf = (n) => { const a = new Uint8Array(n); for (let i = 0; i < n; i++) a[i] = i % 251; return a.buffer; };

ok(mediaName('/m/rmk3x9a1b.mp4') === 'rmk3x9a1b.mp4', 'a video name');
ok(mediaName('/m/rmk3x9a1b_p.jpg') === 'rmk3x9a1b_p.jpg', 'a poster name');
for (const bad of ['/m/../x.mp4', '/m/a.mp4', '/m/R1234.mp4', '/m/r1234.exe', '/m/r1234.mp4/x', '/a/r1234.mp4', '/m/r1234.html'])
    ok(mediaName(bad) === null, 'refused name ' + bad);

let r = await mediaPut({ kv, name: 'r1abc.mp4', body: async () => buf(1000), size: 1000, now });
ok(r.status === 200 && store.get('m:r1abc.mp4').o.metadata.type === 'video/mp4' && !store.get('m:r1abc.mp4').o.expiration, 'stored, no end date');
r = await mediaPut({ kv, name: 'r1abc.mp4', body: async () => buf(10), size: MEDIA_MAX + 1, now });
ok(r.status === 413 && r.error === 'big', 'too big refused before reading');
r = await mediaPut({ kv, name: 'r2abc.mp4', body: async () => buf(900), size: 1000, now });
ok(r.status === 400, 'a short body refused');
r = await mediaPut({ kv, name: null, body: async () => buf(10), size: 10, now });
ok(r.status === 400, 'a bad name refused');
r = await mediaPut({ kv: null, name: 'r1abc.mp4', body: async () => buf(10), size: 10, now });
ok(r.status === 503, 'no store');
await mediaPut({ kv, name: 'r3abc.webm', body: async () => buf(50), size: 50, exp: String(now + 3 * 86400000), now });
ok(store.get('m:r3abc.webm').o.expiration === Math.floor((now + 3 * 86400000) / 1000), 'end date set');
await mediaPut({ kv, name: 'r4abc_p.jpg', body: async () => buf(20), size: 20, exp: String(now - 1000), now });
ok(!store.get('m:r4abc_p.jpg').o.expiration, 'a past date keeps it');

let g = await mediaGet({ kv, name: 'r1abc.mp4' });
ok(g.status === 200 && g.headers.get('Content-Length') === '1000' && g.headers.get('Accept-Ranges') === 'bytes' && g.headers.get('Access-Control-Allow-Origin') === '*', 'whole file');
ok((await g.arrayBuffer()).byteLength === 1000, 'whole body');
g = await mediaGet({ kv, name: 'r1abc.mp4', range: 'bytes=100-199' });
const part = new Uint8Array(await g.arrayBuffer());
ok(g.status === 206 && g.headers.get('Content-Range') === 'bytes 100-199/1000' && part.length === 100 && part[0] === 100 % 251, 'a range');
g = await mediaGet({ kv, name: 'r1abc.mp4', range: 'bytes=900-' });
ok(g.status === 206 && g.headers.get('Content-Range') === 'bytes 900-999/1000', 'an open range');
g = await mediaGet({ kv, name: 'r1abc.mp4', range: 'bytes=-10' });
ok(g.status === 206 && g.headers.get('Content-Range') === 'bytes 990-999/1000', 'the last bytes');
g = await mediaGet({ kv, name: 'r1abc.mp4', range: 'bytes=5000-' });
ok(g.status === 416, 'past the end');
g = await mediaGet({ kv, name: 'nothere.mp4' });
ok(g.status === 404, 'missing');
g = await mediaGet({ kv, name: 'r1abc.mp4', head: true });
ok(g.status === 200 && g.headers.get('Content-Length') === '1000', 'head');

let s = await mediaStat({ kv });
ok(s.ok && s.files === 3 && s.used === 1070, 'stat ' + JSON.stringify(s));
const d = await mediaDel({ kv, names: ['r1abc.mp4', '../x', 'r3abc.webm'] });
ok(d.removed === 2 && !store.has('m:r1abc.mp4') && !store.has('m:r3abc.webm'), 'removed');
s = await mediaStat({ kv });
ok(s.files === 1 && s.used === 20, 'room back');
console.log('passed', pass, 'failed', fail);
process.exit(fail ? 1 : 0);
