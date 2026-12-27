// The panel's videos and pictures (الريلز first), kept in the free Workers KV store (env.AVATARS, under 'm:'),
// because the project has no Firebase Storage. Only the panel's account puts or removes a file; anyone may fetch one
// (the app downloads a reel without signing in). A file is at most 24 MB (KV holds 25 MiB a value); one with an end
// date goes away by itself after it (KV expiration). Range requests are answered, so a browser can seek in a video.

export const MEDIA_MAX = 24 * 1024 * 1024;
export const MEDIA_FREE = 1024 * 1024 * 1024; // the free plan's whole store
const NAME = /^[a-z0-9]{4,24}(_p)?\.(mp4|webm|jpg|webp)$/;
const TYPES = { mp4: 'video/mp4', webm: 'video/webm', jpg: 'image/jpeg', webp: 'image/webp' };

export const mediaName = (path) => {
    const m = /^\/m\/([^/]+)$/.exec(path || '');
    return m && NAME.test(m[1]) ? m[1] : null;
};
const typeOf = (name) => TYPES[name.split('.').pop()];

/** PUT /m/{name}: the body is the file. exp (ms, optional) is when it may go. */
export async function mediaPut({ kv, name, body, size, exp, now }) {
    if (!kv) return { status: 503, error: 'no_store' };
    if (!name) return { status: 400, error: 'bad_name' };
    if (!(size > 0) || size > MEDIA_MAX) return { status: 413, error: 'big' };
    const buf = await body();
    if (buf.byteLength !== size || buf.byteLength > MEDIA_MAX) return { status: 400, error: 'bad_size' };
    const opt = { metadata: { t: now, size: buf.byteLength, type: typeOf(name) } };
    const e = Number(exp) || 0;
    // KV wants an expiry at least a minute away; a past or odd date keeps the file until it is removed
    if (e > now + 120000 && e < now + 400 * 86400000) opt.expiration = Math.floor(e / 1000);
    await kv.put('m:' + name, buf, opt);
    return { status: 200, ok: true, size: buf.byteLength };
}

/** GET (or HEAD) /m/{name}, with Range. */
export async function mediaGet({ kv, name, range, head }) {
    const cors = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Expose-Headers': 'Content-Length, Content-Range, Accept-Ranges' };
    if (!kv || !name) return new Response('not found', { status: 404, headers: cors });
    const r = await kv.getWithMetadata('m:' + name, { type: 'arrayBuffer', cacheTtl: 86400 });
    if (!r || !r.value) return new Response('not found', { status: 404, headers: cors });
    const all = r.value, n = all.byteLength;
    const h = { ...cors, 'Content-Type': (r.metadata && r.metadata.type) || typeOf(name) || 'application/octet-stream', 'Accept-Ranges': 'bytes', 'Cache-Control': 'public, max-age=31536000, immutable' };
    const m = /^bytes=(\d*)-(\d*)$/.exec(range || '');
    if (m && (m[1] || m[2])) {
        let a = m[1] ? parseInt(m[1], 10) : Math.max(0, n - parseInt(m[2], 10));
        let b = m[1] && m[2] ? Math.min(n - 1, parseInt(m[2], 10)) : n - 1;
        if (a >= n || a > b) return new Response(null, { status: 416, headers: { ...h, 'Content-Range': 'bytes */' + n } });
        return new Response(head ? null : all.slice(a, b + 1), { status: 206, headers: { ...h, 'Content-Range': `bytes ${a}-${b}/${n}`, 'Content-Length': String(b - a + 1) } });
    }
    return new Response(head ? null : all, { status: 200, headers: { ...h, 'Content-Length': String(n) } });
}

/** Removes the named files (at most 20). */
export async function mediaDel({ kv, names }) {
    if (!kv) return { error: 'no_store' };
    const ok = (Array.isArray(names) ? names : []).filter((x) => typeof x === 'string' && NAME.test(x)).slice(0, 20);
    await Promise.all(ok.map((x) => kv.delete('m:' + x)));
    return { ok: true, removed: ok.length };
}

/** How much of the store the files take. */
export async function mediaStat({ kv }) {
    if (!kv) return { error: 'no_store' };
    let used = 0, files = 0, cursor;
    for (let i = 0; i < 10; i++) {
        const l = await kv.list({ prefix: 'm:', cursor });
        for (const k of l.keys) { files++; used += (k.metadata && k.metadata.size) || 0; }
        if (l.list_complete || !l.cursor) break;
        cursor = l.cursor;
    }
    return { ok: true, used, files, free: MEDIA_FREE, max: MEDIA_MAX };
}
