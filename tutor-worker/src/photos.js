// صور ملف الطالب: the profile photo (still or moving, free) and the cover (a moving one needs Premium).
// The app sends the original to POST /profile-media; one ProfilePhotos object for each student (a SQLite Durable Object)
// keeps it private, reads every frame itself, has it checked (src/photojudge.js), cuts the chosen window and only then
// publishes. Nothing the app says about the file is believed, and nothing here ever writes to the log what is in a photo.
//
// The database keeps what others may see, written by the server only (tools/rules.py):
//   profileMedia/{uid} = { r: revision, a?: { i, m }, c?: { i, m }, v?: { s, t, k?, w? } }
//     a the photo, c the cover, i the file's id, m moving; v the owner's last review: s pending|rejected, t avatar|cover
//   users/{uid}/avatar and leaderboard/{uid}/avatar: small still copies (data:image/jpeg), for older versions and the website
//   photoStrikes/{uid}/{requestId} = { at, t }: a proven strike, once for each request; warns/{uid}: what the student reads
// The files themselves stay in the student's object and are served at /p/{uid}/{id}.webp.
import { DurableObject } from 'cloudflare:workers';
import { makeDb } from './fbadmin.js';
import { premActive } from './premium.js';
import { Photo, PhotoError } from './photocodec.js';
import { judgePhoto } from './photojudge.js';

export const SLOTS = ['avatar', 'cover'];
const KEY = { avatar: 'a', cover: 'c' };
const MB = 1048576;
export const LIMITS = { bytes: 12 * MB, pixels: 50e6, frames: 350, total: 350e6 };
// the published size: a moving picture is smaller than a still one
const OUT = {
    avatar: { still: { w: 640, h: 640, q: 82, m: 4, budget: 400000 }, moving: { w: 400, h: 400, q: 72, m: 1, budget: 1200000 } },
    cover: { still: { w: 1280, h: 720, q: 80, m: 4, budget: 700000 }, moving: { w: 640, h: 360, q: 70, m: 1, budget: 2200000 } },
};
const ROOM = 60 * MB;             // one student's published files and uploads together, at most
const READY_FOR = 20 * 60000;     // an upload has to follow its prepare within this
const KEEP = 7 * 86400000;        // how long the answer to a request is remembered, and how often a quiet object looks after itself
const DAY = { prepare: 40, submit: 20 };
const RETRY = [20e3, 60e3, 5 * 60e3, 15 * 60e3, 3600e3, 3 * 3600e3, 6 * 3600e3, 12 * 3600e3];   // when the check can't be reached
const UNIT = 4000;                // about how much work (ms) one alarm does before it lets others in
const WARN_TEXT = 'صورة الملف اللي رفعتها بيها محتوى جنسي ممنوع، فما انتشرت. تكرارها يعرّض حسابك للحظر.';

const UID = /^[A-Za-z0-9]{20,40}$/;
const RID = /^[A-Za-z0-9_-]{16,64}={0,2}$/;
const hex = (n) => Array.from(crypto.getRandomValues(new Uint8Array(n)), (b) => b.toString(16).padStart(2, '0')).join('');
const b64 = (u8) => { let s = ''; for (let i = 0; i < u8.length; i += 0x8000) s += String.fromCharCode.apply(null, u8.subarray(i, i + 0x8000)); return btoa(s); };
const reply = (status, body) => new Response(JSON.stringify({ media: 1, ...body }), { status, headers: { 'Content-Type': 'application/json' } });

// ---------- what a card looks like to the app ----------
const photoOf = (o, uid, origin) => (o && typeof o.i === 'string' ? { url: origin + '/p/' + uid + '/' + o.i + '.webp', animated: o.m === true } : undefined);
export function cardOut(c, uid, origin, mine) {
    const out = { revision: Number.isInteger(c && c.r) && c.r > 0 ? c.r : 0 };
    for (const s of SLOTS) { const p = photoOf(c && c[KEY[s]], uid, origin); if (p) out[s] = p; }
    if (mine && c && c.v) out.review = reviewOut(c.v);
    return out;
}
const reviewOut = (v) => ({ status: v.s, slot: v.t, ...(v.s === 'rejected' ? { reason: v.k || 'unsure', warningRecorded: v.w === true } : {}) });

// ---------- the window the student chose ----------
export function cleanItems(items) {
    if (!items || typeof items !== 'object' || Array.isArray(items)) return null;
    const out = {}, names = Object.keys(items);
    if (!names.length || names.some((n) => !SLOTS.includes(n))) return null;
    for (const s of SLOTS) {
        const i = items[s];
        if (i === undefined) continue;
        if (!i || typeof i !== 'object' || typeof i.animated !== 'boolean' || !Number.isInteger(i.bytes) || i.bytes < 1) return null;
        const n = [i.x, i.y, i.width, i.height];
        if (n.some((v) => typeof v !== 'number' || !Number.isFinite(v)) || i.x < -1e-6 || i.y < -1e-6 || i.width <= 0 || i.height <= 0 || i.x + i.width > 1 + 1e-6 || i.y + i.height > 1 + 1e-6) return null;
        const x = Math.max(0, i.x), y = Math.max(0, i.y);
        out[s] = { x, y, width: Math.min(i.width, 1 - x), height: Math.min(i.height, 1 - y), animated: i.animated, bytes: i.bytes };
    }
    return out;
}

// ---------- reading a large upload without making copies of it ----------
// {"act":"submit","requestId":"...","images":{"avatar":"<base64>","cover":"<base64>"}}: the pictures are found in the raw bytes and
// turned back into a file in place. -> { act, requestId, images: { slot: Uint8Array } } or null
const DE64 = (() => { const t = new Uint8Array(256).fill(255); 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'.split('').forEach((c, i) => { t[c.charCodeAt(0)] = i; }); return t; })();
function unbase64(u8, from, to) {
    const n = to - from;
    if (!n || n % 4) return null;
    const pad = u8[to - 1] === 61 ? (u8[to - 2] === 61 ? 2 : 1) : 0;
    let o = from, bad = 0;
    for (let i = from; i < to - 4; i += 4) {
        const a = DE64[u8[i]], b = DE64[u8[i + 1]], c = DE64[u8[i + 2]], d = DE64[u8[i + 3]];
        bad |= (a | b | c | d) & 128;
        u8[o++] = (a << 2) | (b >> 4); u8[o++] = (b << 4) | (c >> 2); u8[o++] = (c << 6) | d;
    }
    const a = DE64[u8[to - 4]], b = DE64[u8[to - 3]], c = pad > 1 ? 0 : DE64[u8[to - 2]], d = pad > 0 ? 0 : DE64[u8[to - 1]];
    bad |= (a | b | c | d) & 128;
    u8[o++] = (a << 2) | (b >> 4); if (pad < 2) u8[o++] = (b << 4) | (c >> 2); if (pad < 1) u8[o++] = (c << 6) | d;
    return bad ? null : u8.subarray(from, o);
}
export function readSubmit(u8) {
    let i = 0;
    const dec = new TextDecoder(), out = { images: {} };
    const ws = () => { while (u8[i] === 32 || u8[i] === 10 || u8[i] === 13 || u8[i] === 9) i++; };
    const take = (c) => { ws(); if (u8[i] !== c) return false; i++; return true; };
    const string = () => { ws(); if (u8[i] !== 34) return null; const s = ++i, e = u8.indexOf(34, s); if (e < 0) return null; i = e + 1; return [s, e]; };
    // plain strings only: neither a key nor an id nor base64 needs an escape
    const text = () => { const r = string(); if (!r || r[1] - r[0] > 200) return null; const t = dec.decode(u8.subarray(r[0], r[1])); return t.includes('\\') ? null : t; };
    const object = (each) => {
        if (!take(123)) return false;
        if (take(125)) return true;
        for (let n = 0; n < 8; n++) { const k = text(); if (k === null || !take(58) || !each(k)) return false; if (take(44)) continue; return take(125); }
        return false;
    };
    const ok = object((k) => {
        if (k === 'act' || k === 'requestId') { const v = text(); if (v === null) return false; out[k] = v; return true; }
        if (k !== 'images') return false;
        return object((s) => { if (!SLOTS.includes(s) || out.images[s]) return false; const r = string(); const f = r && unbase64(u8, r[0], r[1]); if (!f) return false; out.images[s] = f; return true; });
    });
    ws();
    return ok && i === u8.length ? out : null;
}

// ---------- one student's photos ----------
export class PhotoBox extends DurableObject {
    // deps: { judge(sheets, info) -> 'ok'|..., codec: WebAssembly.Module, db, now, thumb(uid, jpeg) }
    constructor(ctx, env, deps) {
        super(ctx, env);
        this.sql = ctx.storage.sql;
        this.deps = deps;
        this.db = deps.db || makeDb(env);
        this.waits = new Map();      // requestId -> [resolve]
        this.lock = Promise.resolve();
        this.run = null;             // the pictures being worked on, between two alarms
        this.made = false;
        try { this.made = !!this.sql.exec("SELECT 1 FROM sqlite_master WHERE name='req'").toArray().length; } catch { /* a new object */ }
    }
    // tables only once something is stored: asking for a file that isn't there must not create a database
    make() {
        if (this.made) return;
        this.sql.exec(`CREATE TABLE IF NOT EXISTS meta (k TEXT PRIMARY KEY, v TEXT);
            CREATE TABLE IF NOT EXISTS req (id TEXT PRIMARY KEY, seq INTEGER, at INTEGER, sent INTEGER, st TEXT, items TEXT, res TEXT, tries INTEGER, runs INTEGER, due INTEGER);
            CREATE TABLE IF NOT EXISTS up (id TEXT, slot TEXT, i INTEGER, d BLOB, PRIMARY KEY (id, slot, i));
            CREATE TABLE IF NOT EXISTS file (id TEXT, i INTEGER, at INTEGER, d BLOB, PRIMARY KEY (id, i));`);
        this.made = true;
    }
    now() { return Date.now(); }
    rows(q, ...a) { return this.made ? this.sql.exec(q, ...a).toArray() : []; }
    one(q, ...a) { return this.rows(q, ...a)[0] || null; }
    get(k) { const r = this.one('SELECT v FROM meta WHERE k=?', k); return r ? JSON.parse(r.v) : null; }
    set(k, v) { this.make(); this.sql.exec('INSERT OR REPLACE INTO meta VALUES (?,?)', k, JSON.stringify(v)); }
    // writes of the card go one after another
    turn(fn) { const r = this.lock.then(fn, fn); this.lock = r.catch(() => {}); return r; }

    async fetch(req) {
        const u = new URL(req.url), uid = req.headers.get('x-uid') || '';
        try {
            if (req.method === 'GET') return this.file(u.pathname.slice(1));
            if (u.pathname === '/submit') return await this.submit(uid, new Uint8Array(await req.arrayBuffer()), Number(req.headers.get('x-until')) || 0, req.headers.get('x-origin') || '');
            const body = await req.json();
            if (u.pathname === '/prepare') return await this.prepare(uid, body, req.headers.get('x-origin') || '');
            if (u.pathname === '/remove') return await this.remove(uid, body.slots);
            if (u.pathname === '/erase') return await this.erase(uid);
        } catch (e) {
            console.error('photos', e && e.message);
            return reply(503, { status: 'unavailable' });
        }
        return reply(404, { status: 'unknown' });
    }

    file(id) {
        const parts = /^[a-f0-9]{24}$/.test(id) ? this.rows('SELECT d FROM file WHERE id=? ORDER BY i', id) : [];
        if (!parts.length) return new Response('not found', { status: 404 });
        const n = parts.reduce((a, p) => a + p.d.byteLength, 0), all = new Uint8Array(n);
        let at = 0;
        for (const p of parts) { all.set(new Uint8Array(p.d), at); at += p.d.byteLength; }
        return new Response(all, { headers: { 'Content-Type': 'image/webp', 'Content-Length': String(n) } });
    }

    // the answer to a request that is already finished or being worked on
    answer(r, origin) {
        const id = { requestId: r.id };
        if (r.st === 'queued') return reply(202, { ...id, status: 'pending', slot: SLOTS.find((s) => JSON.parse(r.items)[s]) });
        const v = JSON.parse(r.res);
        if (v.status === 'approved') return reply(200, { ...id, status: 'approved', profile: cardOut(this.get('card'), this.get('uid'), origin, false) });
        return reply(v.status === 'premium_required' ? 403 : 422, { ...id, ...v });
    }

    async account(uid) {
        const [name, ban, prem] = await Promise.all([this.db.get('users/' + uid + '/fullName'), this.db.get('bannedUsers/' + uid), this.db.get('premium/' + uid)]);
        return { ok: typeof name === 'string' && name.length > 0 && !ban, gone: name === null, premium: premActive(prem, this.now()) };
    }

    async prepare(uid, body, origin) {
        const id = body.requestId, now = this.now();
        if (typeof id !== 'string' || !RID.test(id)) return reply(400, { status: 'bad' });
        const items = cleanItems(body.items);
        if (!items) return reply(400, { requestId: id, status: 'bad' });
        const had = this.one('SELECT * FROM req WHERE id=?', id), want = JSON.stringify(items);
        if (had) {
            // the same request belongs to the same pictures for good
            if (had.items !== want) return reply(409, { requestId: id, status: 'changed' });
            if (had.st !== 'ready') return this.answer(had, origin);
        }
        const who = await this.account(uid);
        if (!who.ok) return reply(who.gone ? 404 : 403, { requestId: id, status: 'account' });
        const big = SLOTS.find((s) => items[s] && items[s].bytes > LIMITS.bytes);
        if (big) return reply(422, { requestId: id, status: 'rejected', slot: big, reason: 'too_large', warningRecorded: false });
        if (items.cover && items.cover.animated && !who.premium) return reply(403, { requestId: id, status: 'premium_required', slot: 'cover' });
        this.make();
        if (!had) {
            this.sql.exec("DELETE FROM req WHERE st='ready' AND at<?", now - READY_FOR);
            this.sql.exec("DELETE FROM req WHERE st='done' AND at<?", now - KEEP);
            if (this.count('prepare', now) >= DAY.prepare || this.one("SELECT count(*) n FROM req WHERE st='ready'").n >= 6) return reply(429, { requestId: id, status: 'slow_down' });
            this.bump('prepare', now);
            this.set('uid', uid);
            this.sql.exec("INSERT OR IGNORE INTO req VALUES (?, (SELECT coalesce(max(seq),0)+1 FROM req), ?, 0, 'ready', ?, NULL, 0, 0, 0)", id, now, want);
            await this.plan();
        } else this.sql.exec("UPDATE req SET at=? WHERE id=? AND st='ready'", now, id);
        return reply(200, { requestId: id, status: 'ready' });
    }
    used() { return this.one('SELECT (SELECT coalesce(sum(length(d)),0) FROM up) + (SELECT coalesce(sum(length(d)),0) FROM file) n').n; }
    // what was done today (Baghdad's day), kept in the object
    count(k, now) { const d = this.get('day'), t = Math.floor((now + 3 * 3600000) / 86400000); return d && d.t === t ? d[k] || 0 : 0; }
    bump(k, now) { const t = Math.floor((now + 3 * 3600000) / 86400000), d = this.get('day'), o = d && d.t === t ? d : { t }; o[k] = (o[k] || 0) + 1; this.set('day', o); }

    async submit(uid, raw, until, origin) {
        const body = readSubmit(raw), now = this.now();
        if (!body || body.act !== 'submit' || !RID.test(body.requestId || '')) return reply(400, { status: 'bad' });
        const id = body.requestId, r = this.one('SELECT * FROM req WHERE id=?', id);
        if (r && r.st !== 'ready') return r.st === 'queued' ? this.wait(id, until, origin) : this.answer(r, origin);
        // no upload without its own prepare
        if (!r || r.at < now - READY_FOR) return reply(409, { requestId: id, status: 'expired' });
        const items = JSON.parse(r.items);
        if (SLOTS.some((s) => !!items[s] !== !!body.images[s] || (items[s] && body.images[s].length !== items[s].bytes))) return reply(400, { requestId: id, status: 'bad' });
        const waiting = this.one("SELECT count(*) n FROM req WHERE st='queued'").n;
        if (waiting >= 2 || this.count('submit', now) >= DAY.submit || this.used() > ROOM) return reply(429, { requestId: id, status: 'slow_down' });
        this.ctx.storage.transactionSync(() => {
            for (const s of SLOTS) for (let i = 0, f = body.images[s]; f && i * MB < f.length; i++) this.sql.exec('INSERT OR REPLACE INTO up VALUES (?,?,?,?)', id, s, i, f.slice(i * MB, (i + 1) * MB));
            this.sql.exec("UPDATE req SET st='queued', sent=?, due=? WHERE id=?", now, now, id);
            this.bump('submit', now);
        });
        await this.plan();
        return this.wait(id, until, origin);
    }

    // the answer as soon as it is there; the app is told to look again later when that takes too long
    async wait(id, until, origin) {
        const left = Math.min(25000, until - this.now());
        if (left > 0 && this.one('SELECT st FROM req WHERE id=?', id)?.st === 'queued') {
            let done;
            const p = new Promise((res) => { done = res; });
            const list = this.waits.get(id) || [];
            list.push(done); this.waits.set(id, list);
            const t = setTimeout(done, left);
            await p;
            clearTimeout(t);
        }
        const r = this.one('SELECT * FROM req WHERE id=?', id);
        if (!r) return reply(409, { requestId: id, status: 'expired' });
        if (r.st === 'queued') await this.pending(r).catch((e) => console.error('photos pending', e && e.message));
        return this.answer(this.one('SELECT * FROM req WHERE id=?', id) || r, origin);
    }
    tell(id) { const l = this.waits.get(id) || []; this.waits.delete(id); l.forEach((f) => f()); }

    // the owner's card says that a photo is being checked (once for each request)
    pending(r) {
        return this.turn(async () => {
            const cur = this.one('SELECT st, items FROM req WHERE id=?', r.id), card = this.get('card') || { r: 0 };
            if (!cur || cur.st !== 'queued' || (card.v && card.v.id === r.id)) return;
            const items = JSON.parse(cur.items);
            await this.write({ ...card, v: { s: 'pending', t: SLOTS.find((s) => items[s]), id: r.id } }, {});
        });
    }
    // the card and everything that goes with it, in one write to the database
    async write(card, more) {
        const uid = this.get('uid');
        card.r = Math.max(card.r || 0, this.get('rev') || 0) + 1;
        this.set('rev', card.r);     // a number is never used twice, even when this write is lost
        const v = card.v ? { s: card.v.s, t: card.v.t, ...(card.v.k ? { k: card.v.k } : {}), ...(card.v.w ? { w: true } : {}) } : undefined;
        await this.db.update({ ['profileMedia/' + uid]: { r: card.r, ...(card.a ? { a: card.a } : {}), ...(card.c ? { c: card.c } : {}), ...(v ? { v } : {}) }, ...more });
        this.set('card', card);
        return card;
    }

    async plan() {
        const q = this.one("SELECT min(due) d FROM req WHERE st='queued'"), now = this.now();
        const at = q && q.d !== null ? Math.max(now, q.d) : now + (this.one("SELECT 1 FROM req WHERE st='ready'") ? READY_FOR + 60000 : KEEP);
        await this.ctx.storage.setAlarm(at);
    }

    async alarm() {
        if (!this.made) return;
        const now = this.now(), r = this.one("SELECT * FROM req WHERE st='queued' ORDER BY seq LIMIT 1");
        try {
            if (r && r.due <= now + 1000) await this.work(r);
            else if (!r) await this.tidy(now);
        } catch (e) {
            console.error('photos work', e && e.message);
            if (r) await this.later(r);
        }
        if (this.made) await this.plan();
    }

    // the check or the database can't be reached: the photo waits, and nobody sees it
    async later(r) {
        this.run = null;
        const cur = this.one('SELECT st, tries FROM req WHERE id=?', r.id);
        if (!cur || cur.st !== 'queued') return;
        if (cur.tries >= RETRY.length) { await this.refuse(r, SLOTS.find((s) => JSON.parse(r.items)[s]), 'check_failed').catch(() => this.sql.exec('UPDATE req SET due=? WHERE id=?', this.now() + 3600e3, r.id)); return; }
        this.sql.exec('UPDATE req SET tries=tries+1, runs=0, due=? WHERE id=?', this.now() + RETRY[cur.tries], r.id);
        await this.pending(r).catch(() => {});
        this.tell(r.id);
    }

    async work(r) {
        const items = JSON.parse(r.items);
        if (!this.run || this.run.id !== r.id) {
            // a file that brings the object down (memory, time) is not tried for ever
            const runs = r.runs + 1;
            this.sql.exec('UPDATE req SET runs=? WHERE id=?', runs, r.id);
            await this.ctx.storage.sync();
            if (runs > 4) return this.refuse(r, SLOTS.find((s) => items[s]), 'broken');
            const who = await this.account(this.get('uid'));
            if (who.gone) return this.erase(this.get('uid'));
            if (!who.ok) return this.refuse(r, SLOTS.find((s) => items[s]), 'account');
            this.run = { id: r.id, todo: SLOTS.filter((s) => items[s]), out: {}, photo: null, premium: who.premium };
        }
        const run = this.run;
        for (let spent = 0; run.todo.length;) {
            const slot = run.todo[0];
            try {
                if (!run.photo) {
                    const p = run.photo = new Photo(this.deps.codec, this.upload(r.id, slot), LIMITS);
                    if (slot === 'cover' && p.frames > 1 && !run.premium) return this.refuse(r, 'cover', 'premium_required');
                    run.size = { ...OUT[slot][p.frames > 1 ? 'moving' : 'still'] };
                    run.cap = run.size.budget * 2;
                    p.begin(items[slot], run.size);
                    spent += 300;
                }
                let more = true;
                while (more && spent < UNIT) { more = run.photo.step(); spent += run.photo.cost; }
                if (run.photo.written > run.cap && run.size.w > 200) {
                    // a very busy animation: again, smaller
                    const k = run.size; run.size = { ...k, w: 2 * Math.round(k.w * .35), h: 2 * Math.round(k.h * .35), q: k.q - 8 };
                    run.photo = new Photo(this.deps.codec, this.upload(r.id, slot), LIMITS);
                    run.photo.begin(items[slot], run.size);
                    if (run.again === slot) run.cap = Infinity;
                    run.again = slot;
                    return;
                }
                if (more) return;      // the next alarm goes on from here
                const o = run.photo.end();
                run.out[slot] = { ...o, frames: run.photo.frames, big: slot === 'avatar' ? run.photo.still(480, 80) : null, push: slot === 'avatar' ? run.photo.still(192, 75) : null, small: slot === 'avatar' ? run.photo.still(96, 60) : null };
            } catch (e) {
                if (e instanceof PhotoError) return this.refuse(r, slot, e.reason);
                // out of memory or a trap inside the engine
                if (e instanceof WebAssembly.RuntimeError || e instanceof RangeError) return this.refuse(r, slot, 'too_large');
                throw e;
            }
            run.photo = null;
            run.todo.shift();
        }
        // every frame of the original and of what will be published was put on the sheets
        const slots = SLOTS.filter((s) => run.out[s]);
        for (const s of slots) {
            const v = await judgePhoto((second) => this.deps.judge(run.out[s].sheets, { slot: s, frames: run.out[s].frames, second }));
            if (v !== 'ok') return this.refuse(r, s, v);
        }
        await this.publish(r, run.out);
    }
    upload(id, slot) {
        const parts = this.rows('SELECT d FROM up WHERE id=? AND slot=? ORDER BY i', id, slot);
        const all = new Uint8Array(parts.reduce((a, p) => a + p.d.byteLength, 0));
        let at = 0;
        for (const p of parts) { all.set(new Uint8Array(p.d), at); at += p.d.byteLength; }
        return all;
    }

    publish(r, out) {
        return this.turn(async () => {
            const uid = this.get('uid'), now = this.now();
            const who = await this.account(uid);
            if (who.gone) return this.erase(uid);
            const slots = Object.keys(out);
            if (!who.ok || (out.cover && out.cover.animated && !who.premium)) return this.refuseNow(r, who.ok ? 'cover' : slots[0], who.ok ? 'premium_required' : 'account');
            const inBoard = out.avatar ? (await this.db.get('leaderboard/' + uid + '/name')) !== null : false;
            if (this.one('SELECT st FROM req WHERE id=?', r.id)?.st !== 'queued') return;     // removed meanwhile
            const { v, ...old } = this.get('card') || { r: 0 }, card = { ...old }, more = {};
            for (const s of slots) {
                const id = hex(12), f = out[s].file;
                this.ctx.storage.transactionSync(() => { for (let i = 0; i * MB < f.length; i++) this.sql.exec('INSERT INTO file VALUES (?,?,?,?)', id, i, now, f.slice(i * MB, (i + 1) * MB)); });
                card[KEY[s]] = { i: id, m: out[s].animated };
            }
            if (out.avatar) {
                more['users/' + uid + '/avatar'] = 'data:image/jpeg;base64,' + b64(out.avatar.big);
                if (inBoard) more['leaderboard/' + uid + '/avatar'] = 'data:image/jpeg;base64,' + b64(out.avatar.small);
            }
            await this.write(card, more);
            this.done(r, { status: 'approved' });
            // the picture beside a message's notification: nice to have
            if (out.avatar && this.deps.push) await this.deps.push(uid, b64(out.avatar.push)).catch(() => {});
        });
    }
    refuse(r, slot, reason) { return this.turn(() => this.refuseNow(r, slot, reason)); }
    async refuseNow(r, slot, reason) {
        const uid = this.get('uid'), sexual = reason === 'sexual_content', more = {}, now = this.now();
        if (this.one('SELECT st FROM req WHERE id=?', r.id)?.st !== 'queued') return;
        const prem = reason === 'premium_required';
        const res = prem ? { status: 'premium_required', slot: 'cover' } : { status: 'rejected', slot, reason, warningRecorded: sexual };
        if (sexual && (await this.db.get('photoStrikes/' + uid + '/' + r.id)) === null) {
            // one warning for one request, written with the refusal itself: both or neither. The step on the study penalties'
            // ladder stays, and a heavier penalty the student has not seen yet is not covered by this one.
            const w = await this.db.get('warns/' + uid);
            more['photoStrikes/' + uid + '/' + r.id] = { at: now, t: slot };
            if (!w || w.seen || w.k === 'warn') more['warns/' + uid] = { at: now, k: 'warn', m: WARN_TEXT, ...(w && Number.isInteger(w.n) ? { n: w.n } : {}) };
        }
        const { v, ...card } = this.get('card') || { r: 0 };
        await this.write(prem ? card : { ...card, v: { s: 'rejected', t: slot, k: reason, w: sexual, id: r.id } }, more);
        this.done(r, res);
    }
    done(r, res) {
        this.ctx.storage.transactionSync(() => {
            this.sql.exec("UPDATE req SET st='done', res=?, at=? WHERE id=?", JSON.stringify(res), this.now(), r.id);
            this.sql.exec('DELETE FROM up WHERE id=?', r.id);
        });
        this.run = null;
        this.tell(r.id);
    }

    // the panel takes a photo or a cover away; what was waiting goes too
    async remove(uid, slots) {
        const list = (Array.isArray(slots) ? slots : []).filter((s) => SLOTS.includes(s));
        if (!list.length) return reply(400, { status: 'bad' });
        this.set('uid', uid);
        const card = await this.turn(async () => {
            const { v, ...c } = this.get('card') || { r: 0 }, more = {}, gone = [];
            for (const s of list) { if (c[KEY[s]]) gone.push(c[KEY[s]].i); delete c[KEY[s]]; }
            if (list.includes('avatar')) {
                more['users/' + uid + '/avatar'] = null;
                more['leaderboard/' + uid + '/avatar'] = null;
            }
            const next = await this.write(c, more);
            for (const q of this.rows("SELECT id FROM req WHERE st='queued'")) this.done(q, { status: 'rejected', slot: list[0], reason: 'removed', warningRecorded: false });
            for (const id of gone) this.sql.exec('DELETE FROM file WHERE id=?', id);
            return next;
        });
        await this.plan();
        return reply(200, { status: 'removed', revision: card.r });
    }

    // the account is gone: its pictures, its card and this object's whole storage
    async erase(uid) {
        const name = await this.db.get('users/' + uid + '/fullName');
        if (name !== null) return reply(409, { status: 'account' });
        if (this.made || (await this.db.get('profileMedia/' + uid)) !== null) await this.db.update({ ['profileMedia/' + uid]: null, ['photoStrikes/' + uid]: null });
        for (const id of [...this.waits.keys()]) this.tell(id);
        this.run = null;
        await this.ctx.storage.deleteAlarm();
        await this.ctx.storage.deleteAll();
        this.made = false;
        return reply(200, { status: 'erased' });
    }

    // now and then: old answers, uploads nobody finished, files no card points at, and a check that the account still exists
    async tidy(now) {
        const uid = this.get('uid');
        this.sql.exec("DELETE FROM req WHERE (st='ready' AND at<?) OR (st='done' AND at<?)", now - READY_FOR, now - KEEP);
        this.sql.exec('DELETE FROM up WHERE id NOT IN (SELECT id FROM req)');
        const c = this.get('card') || {}, keep = [c.a && c.a.i, c.c && c.c.i].filter(Boolean);
        for (const f of this.rows('SELECT DISTINCT id FROM file WHERE at<?', now - 3600e3)) if (!keep.includes(f.id)) this.sql.exec('DELETE FROM file WHERE id=?', f.id);
        if (uid && (await this.db.get('users/' + uid + '/fullName')) === null) return this.erase(uid);
        if (!keep.length && !this.one('SELECT 1 FROM req')) { const r = this.get('rev'); if (!r) { await this.ctx.storage.deleteAll(); this.made = false; } }
    }
}

// ---------- the Worker's side ----------
const cards = new Map();           // uid -> { at, c }: other students' cards for a few seconds, so one long list doesn't ask twice
const HOLD = 20000;
async function readCard(db, uid, fresh, now, hold) {
    const h = cards.get(uid);
    if (!fresh && h && now - h.at < hold) return h.c;
    const c = await db.get('profileMedia/' + uid);
    if (cards.size > 3000) cards.clear();
    cards.set(uid, { at: now, c });
    return c;
}

// A few of this student's friends, for the student himself and for his friends, never across a block of any two of them.
export async function friendsOf(db, uid, viewer, max) {
    const keys = (o) => new Set(o && typeof o === 'object' ? Object.keys(o) : []);
    const [fr, bl, mine] = (await Promise.all([db.get('friends/' + uid, '&shallow=true'), db.get('blockedUsers/' + uid, '&shallow=true'), viewer === uid ? null : db.get('blockedUsers/' + viewer, '&shallow=true')])).map(keys);
    if (viewer !== uid && (!fr.has(viewer) || bl.has(viewer) || mine.has(uid))) return [];
    const pick = [...fr].filter((f) => UID.test(f) && f !== viewer && f !== uid && !bl.has(f) && !mine.has(f)).sort().slice(0, max);
    const got = await Promise.all(pick.map(async (f) => {
        const [n, a, b] = await Promise.all([db.get('pub/' + f + '/n'), viewer === uid ? null : db.get('blockedUsers/' + f + '/' + viewer), db.get('blockedUsers/' + f + '/' + uid)]);
        return typeof n === 'string' && n.trim() && a === null && b === null ? { uid: f, name: n.trim().slice(0, 80) } : null;
    }));
    return got.filter(Boolean);
}

export async function photoProfiles(db, viewer, body, origin, now, hold = HOLD) {
    const uids = [...new Set(Array.isArray(body.uids) ? body.uids : [])].filter((u) => typeof u === 'string' && UID.test(u)).slice(0, 32);
    const out = {};
    await Promise.all(uids.map(async (u) => { out[u] = cardOut(await readCard(db, u, u === viewer || u === body.open, now, hold), u, origin, u === viewer); }));
    // the friends row is only for the profile that is open. A run may ask the database about 45 times at most.
    const open = typeof body.open === 'string' && uids.includes(body.open) ? body.open : '';
    if (open) out[open].friends = await friendsOf(db, open, viewer, Math.min(5, Math.floor((42 - uids.length) / 3)));
    return { media: 1, profiles: out };
}

// POST /profile-media, once the Worker knows who is asking. env.PHOTOS is the ProfilePhotos binding.
export async function photoCall(req, env, uid, { origin, admin, start, db = makeDb(env) }) {
    if (!db.ok) return reply(503, { status: 'no_db' });
    const size = parseInt(req.headers.get('Content-Length') || '0', 10);
    const box = (u, path, body, extra) => env.PHOTOS.get(env.PHOTOS.idFromName(u)).fetch('https://photos/' + path, { method: 'POST', body, headers: { 'x-uid': u, 'x-origin': origin, ...extra } });
    const slow = async (k) => env.PER_CALL && !(await env.PER_CALL.limit({ key: k + uid })).success;
    if (size > 2 * Math.ceil(LIMITS.bytes / 3) * 4 + 4096) return reply(413, { status: 'too_large' });
    // a large body can only be an upload: it goes on as it comes, unread
    if (size > 60000) {
        if (!env.PHOTOS) return reply(503, { status: 'no_store' });
        if (await slow('ps')) return reply(429, { status: 'slow_down' });
        return box(uid, 'submit', req.body, { 'x-until': String(start + 24000) });
    }
    const text = await req.text();
    let body;
    try { body = JSON.parse(text); } catch { body = null; }
    if (!body || typeof body !== 'object') return reply(400, { status: 'bad' });
    if (body.act === 'profiles') {
        if (env.PER_PROFILES && !(await env.PER_PROFILES.limit({ key: 'pp' + uid })).success) return reply(429, { status: 'slow_down' });
        return new Response(JSON.stringify(await photoProfiles(db, uid, body, origin, Date.now(), env.PHOTO_HOLD === undefined ? HOLD : Number(env.PHOTO_HOLD))), { headers: { 'Content-Type': 'application/json' } });
    }
    if (!env.PHOTOS) return reply(503, { status: 'no_store' });
    if (body.act === 'remove') {
        if (!(await admin()) || typeof body.uid !== 'string' || !UID.test(body.uid)) return reply(403, { status: 'admin' });
        return box(body.uid, 'remove', JSON.stringify({ slots: body.slots }));
    }
    if (body.act !== 'prepare' && body.act !== 'submit') return reply(400, { status: 'bad' });
    if (await slow('ps')) return reply(429, { status: 'slow_down' });
    return box(uid, body.act, text, { 'x-until': String(start + 24000) });
}

// GET /p/{uid}/{id}.webp
const FILE = /^\/p\/([A-Za-z0-9]{20,40})\/([a-f0-9]{24})\.webp$/;
export const photoPath = (p) => FILE.exec(p);
export async function photoFile(env, m, head) {
    const r = env.PHOTOS ? await env.PHOTOS.get(env.PHOTOS.idFromName(m[1])).fetch('https://photos/' + m[2]) : null;
    const h = { 'Access-Control-Allow-Origin': '*', 'X-Content-Type-Options': 'nosniff', 'Cross-Origin-Resource-Policy': 'cross-origin' };
    if (!r || r.status !== 200) return new Response('not found', { status: 404, headers: { ...h, 'Cache-Control': 'no-store' } });
    return new Response(head ? null : r.body, { headers: { ...h, 'Content-Type': 'image/webp', 'Content-Length': r.headers.get('Content-Length') || '', 'Cache-Control': 'public, max-age=2592000, immutable' } });
}
export const photoErase = (env, uid) => env.PHOTOS.get(env.PHOTOS.idFromName(uid)).fetch('https://photos/erase', { method: 'POST', body: '{}', headers: { 'x-uid': uid } });
