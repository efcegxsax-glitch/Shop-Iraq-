// خزنة Premium: for subscribers only. A day with `hrs` hours of study (rw/{uid}.dm, the study minutes the database itself lets grow no
// faster than the clock, at most 600 a day) gives one ticket; `cost` tickets open the vault once. The prize is drawn here, never on the
// phone, from the panel's list (vault/cfg/p = { id: { n, k, w, r, left?, pts?, v?, a? } }, k = ship | card | pts), and a prize that
// runs out of stock (left) leaves the draw. Tested in tools/vault-test.mjs.
//   vault/cfg               the panel's settings (written by the admin; the Worker only counts the stock down)
//   vaultImg/{pid}          a prize's photo as a data URL (the admin's upload); the app has its own photos for a = phone, headphones, card, coins
//   vaultTk/{uid}           { n, last, at }: tickets held, the last day one was given
//   vaultWk/{uid}/{week}    opens in the week (from Saturday, Baghdad), for cfg.wk
//   vaultOpen/{uid}/{id}    { p, n, k, r, a, v?, pts, at, c?, st?, rq? }: what an open gave; c = its points claimed by the app (rules:
//                           POINTS_VAULT), st = the request's state for a ship or card prize (new, ready, way, done)
//   vaultReq/{id}           { u, p, k, nm, ph, gov?, addr?, net?, at, st }: a winner's request, for the panel
//   vaultWins/{id}          { nm, p, a, r, pid, at }: the recent ship and card winners, shown to everyone
//   vaultStat/{yyyy-mm}     { opens, wins }
import { bagDay, cryptoRnd } from './wheel.js';
import { premActive } from './premium.js';

export const DEF = {
    on: true, hrs: 10, cost: 2, wk: 3,
    p: {
        p100: { n: '100 نقطة', k: 'pts', pts: 100, w: 45, r: 3, a: 'coins' },
        p250: { n: '250 نقطة', k: 'pts', pts: 250, w: 35, r: 3, a: 'coins' },
        p500: { n: '500 نقطة', k: 'pts', pts: 500, w: 15, r: 2, a: 'coins' },
        p1000: { n: '1000 نقطة', k: 'pts', pts: 1000, w: 5, r: 1, a: 'coins' },
    },
};
const KINDS = ['ship', 'card', 'pts'], ASSETS = ['phone', 'headphones', 'card', 'coins'];
const num = (x, lo, hi, d) => { const n = Number(x); return Number.isFinite(n) ? Math.max(lo, Math.min(hi, n)) : d; };

// the panel's settings, cleaned
export function config(raw) {
    const c = raw && typeof raw === 'object' ? raw : {};
    const out = { on: c.on !== false, hrs: num(c.hrs, 1, 10, DEF.hrs), cost: Math.round(num(c.cost, 1, 10, DEF.cost)), wk: Math.round(num(c.wk, 0, 50, DEF.wk)) };
    const p = {};
    for (const [id, x] of Object.entries(c.p && typeof c.p === 'object' ? c.p : {})) {
        if (!/^[A-Za-z0-9_-]{1,24}$/.test(id) || !x || typeof x !== 'object') continue;
        const k = KINDS.includes(x.k) ? x.k : null, w = Number(x.w), n = String(x.n || '').trim().slice(0, 40);
        if (!k || !(w > 0) || !n) continue;
        const pts = k === 'pts' ? Math.round(num(x.pts, 0, 5000, 0)) : 0;
        if (k === 'pts' && pts < 1) continue;
        p[id] = { n, k, w, r: Math.round(num(x.r, 0, 3, 3)), a: ASSETS.includes(x.a) ? x.a : (k === 'pts' ? 'coins' : k === 'card' ? 'card' : 'phone'), pts,
            ...(k !== 'pts' ? { left: Math.max(0, Math.floor(Number(x.left) || 0)) } : {}), ...(x.v ? { v: String(x.v).slice(0, 40) } : {}) };
    }
    out.p = Object.keys(p).length ? p : DEF.p;
    return out;
}

// the prizes that can still come out: points always, the others while in stock
export const live = (cfg) => Object.entries(cfg.p).filter(([, x]) => x.k === 'pts' || x.left > 0);

export function pick(list, rnd) {
    const tot = list.reduce((a, [, x]) => a + x.w, 0);
    let r = rnd() * tot;
    for (const e of list) { if ((r -= e[1].w) < 0) return e; }
    return list[list.length - 1];
}

// the week a student's opens are counted in: from Saturday, Baghdad time
export function weekKey(now) {
    const day = 86400000, t = now + 3 * 3600000, mid = Math.floor(t / day) * day, wd = new Date(mid).getUTCDay();
    return new Date(mid - ((wd + 1) % 7) * day).toISOString().slice(0, 10);
}

async function state(db, uid, now) {
    const cfg = config(await db.get('vault/cfg'));
    if (!cfg.on) return { cfg, why: 'off' };
    if (!premActive(await db.get('premium/' + uid), now)) return { cfg, why: 'prem' };
    return { cfg };
}

// give today's ticket when the day's study is done. -> { ok, n, dm, need, cost, got, used, wk } or { ok: false, why: 'off' | 'prem' }
export async function vaultSync(db, uid, now) {
    const { cfg, why } = await state(db, uid, now);
    if (why) return { ok: false, why };
    const day = bagDay(now), need = Math.round(cfg.hrs * 60);
    const [rw, tk0, used0] = await Promise.all([db.get('rw/' + uid), db.get('vaultTk/' + uid), db.get('vaultWk/' + uid + '/' + weekKey(now))]);
    const dm = rw && Number(rw.d) === day.n ? Number(rw.dm) || 0 : 0;
    let tk = tk0 && typeof tk0 === 'object' ? tk0 : { n: 0 }, got = false;
    if (dm >= need && tk.last !== day.s) {
        tk = { n: (Number(tk.n) || 0) + 1, last: day.s, at: now };
        await db.update({ ['vaultTk/' + uid]: tk });
        got = true;
    }
    return { ok: true, n: Number(tk.n) || 0, dm, need, cost: cfg.cost, got, today: tk.last === day.s, used: Number(used0) || 0, wk: cfg.wk };
}

// open the vault with `cost` tickets. -> { ok, id, prize, n } or { ok: false, why: 'off' | 'prem' | 'tickets' | 'week' | 'empty' | 'busy', n? }
export async function vaultOpen(db, uid, now, rnd = cryptoRnd) {
    const s = await vaultSync(db, uid, now);
    if (!s.ok) return s;
    const { cfg } = await state(db, uid, now);
    if (s.n < cfg.cost) return { ok: false, why: 'tickets', n: s.n, cost: cfg.cost };
    const wk = weekKey(now);
    if (cfg.wk > 0 && s.used >= cfg.wk) return { ok: false, why: 'week', n: s.n, wk: cfg.wk };
    const list = live(cfg);
    if (!list.length) return { ok: false, why: 'empty', n: s.n };
    // take the tickets first, only if nobody took them meanwhile (two taps at once open once)
    const cur = await db.getE('vaultTk/' + uid), have = cur.v && Number(cur.v.n) || 0;
    if (have < cfg.cost) return { ok: false, why: 'tickets', n: have, cost: cfg.cost };
    if (!(await db.putIf('vaultTk/' + uid, { ...cur.v, n: have - cfg.cost }, cur.tag))) return { ok: false, why: 'busy', n: have };
    let [pid, x] = pick(list, rnd);
    // the last of a prize can only go to one: if the stock moved meanwhile, a points prize instead
    if (x.k !== 'pts') {
        const sk = await db.getE('vault/cfg/p/' + pid + '/left'), left = Number(sk.v) || 0;
        if (left < 1 || !(await db.putIf('vault/cfg/p/' + pid + '/left', left - 1, sk.tag))) {
            const pts = list.filter(([, y]) => y.k === 'pts');
            [pid, x] = pts.length ? pick(pts, rnd) : ['none', { n: '100 نقطة', k: 'pts', pts: 100, r: 3, a: 'coins' }];
        }
    }
    const id = now.toString(36) + Math.floor(rnd() * 1e6).toString(36), day = bagDay(now);
    const rec = { p: pid, n: x.n, k: x.k, r: x.r, a: x.a, pts: x.pts || 0, at: now, ...(x.v ? { v: x.v } : {}) };
    const st = (await db.get('vaultStat/' + day.ym)) || {};
    const upd = {
        ['vaultOpen/' + uid + '/' + id]: rec,
        ['vaultWk/' + uid + '/' + wk]: s.used + 1,
        ['vaultStat/' + day.ym]: { opens: (Number(st.opens) || 0) + 1, wins: (Number(st.wins) || 0) + (x.k === 'pts' ? 0 : 1) },
    };
    if (x.k !== 'pts') {
        const nm = await db.get('leaderboard/' + uid + '/name').catch(() => null);
        upd['vaultWins/' + id] = { nm: String(nm || 'طالب').slice(0, 40), p: x.n, a: x.a, r: x.r, pid, at: now };
    }
    try { await db.update(upd); }
    catch (e) { await db.update({ ['vaultTk/' + uid + '/n']: have }).catch(() => {}); throw e; }   // the tickets back
    return { ok: true, id, prize: rec, n: have - cfg.cost };
}

const NETS = ['asiacell', 'zain', 'korek'];
// a winner asks for a ship or card prize, once. -> { ok } or { ok: false, why: 'none' | 'pts' | 'done' | 'bad' }
export async function vaultRequest(db, uid, now, b) {
    const id = String(b && b.id || '');
    if (!/^[a-z0-9]{6,20}$/.test(id)) return { ok: false, why: 'bad' };
    const rec = await db.get('vaultOpen/' + uid + '/' + id);
    if (!rec) return { ok: false, why: 'none' };
    if (rec.k === 'pts') return { ok: false, why: 'pts' };
    if (rec.st) return { ok: false, why: 'done' };
    const nm = String(b.nm || '').trim().slice(0, 60), ph = String(b.ph || '').replace(/[^0-9]/g, '');
    if (nm.length < 3 || !/^07[0-9]{9}$/.test(ph)) return { ok: false, why: 'bad' };
    const req = { u: uid, p: rec.n, k: rec.k, nm, ph, at: now, st: 'new' };
    if (rec.k === 'ship') {
        const gov = String(b.gov || '').trim().slice(0, 30), addr = String(b.addr || '').trim().slice(0, 200);
        if (!gov || addr.length < 4) return { ok: false, why: 'bad' };
        Object.assign(req, { gov, addr });
    } else {
        if (!NETS.includes(b.net)) return { ok: false, why: 'bad' };
        req.net = b.net;
    }
    await db.update({ ['vaultReq/' + id]: req, ['vaultOpen/' + uid + '/' + id + '/st']: 'new', ['vaultOpen/' + uid + '/' + id + '/rq']: now });
    return { ok: true };
}
