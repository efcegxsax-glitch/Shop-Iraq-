// الهدية اليومية: a scratch card a student may open once every 24 hours. The prize is drawn here, never on the phone, from the
// panel's list (gift/cfg/p = [{ n: points, w: weight }]), and written to giftDraw/{uid}/{day}; the app then claims its points under
// the database rules (users/{uid}/pc names the draw, it is marked claimed in the same write, and pays no more than its pts).
// giftLast/{uid} = { at, s } keeps the last draw and the run of days (s): a draw within 48 hours of the last one carries the run on,
// and with gift/cfg/x7 every 7th day pays double. giftStat/{day} = { n, pts } counts the day's draws for the panel.
// Tested in tools/gift-test.mjs.
import { bagDay, cryptoRnd } from './wheel.js';

export const GAP = 24 * 3600000, KEEP = 48 * 3600000;
export const DEF = { on: true, auto: true, x7: true, p: [{ n: 5, w: 40 }, { n: 10, w: 30 }, { n: 25, w: 20 }, { n: 50, w: 8 }, { n: 100, w: 2 }] };

// the prizes the panel set, cleaned: whole points 1..1000, weights above 0; the defaults when none is usable
export function prizes(cfg) {
    const raw = cfg && cfg.p ? (Array.isArray(cfg.p) ? cfg.p : Object.values(cfg.p)) : [];
    const p = raw.map((x) => ({ n: Math.floor(Number(x && x.n)), w: Number(x && x.w) }))
        .filter((x) => x.n >= 1 && x.n <= 1000 && x.w > 0).slice(0, 12);
    return p.length ? p : DEF.p;
}
export function draw(list, rnd) {
    const tot = list.reduce((a, x) => a + x.w, 0);
    let r = rnd() * tot;
    for (const x of list) { if ((r -= x.w) < 0) return x.n; }
    return list[list.length - 1].n;
}

// -> { ok: true, pts, s, at, next, day, c?, again? } or { ok: false, why: 'off' | 'wait', next? }
export async function giftOpen(db, uid, now, rnd = cryptoRnd) {
    const cfg = Object.assign({}, DEF, (await db.get('gift/cfg')) || {});
    if (cfg.on === false) return { ok: false, why: 'off' };
    const last = (await db.get('giftLast/' + uid)) || {}, lat = Number(last.at) || 0;
    // the last draw, not yet claimed (the app closed before the points went in): the same prize again
    if (lat && now - lat < GAP) {
        const d = bagDay(lat), rec = (await db.get('giftDraw/' + uid + '/' + d.s)) || null;
        if (rec && rec.c !== true) return { ok: true, again: true, day: d.s, pts: Number(rec.pts) || 0, s: Number(rec.s) || 1, at: lat, next: lat + GAP };
        return { ok: false, why: 'wait', next: lat + GAP, pts: rec ? Number(rec.pts) || 0 : 0, s: Number(last.s) || 1 };
    }
    const s = lat && now - lat < KEEP ? (Number(last.s) || 0) + 1 : 1;
    let pts = draw(prizes(cfg), rnd);
    if (cfg.x7 !== false && s % 7 === 0) pts *= 2;
    const day = bagDay(now), st = (await db.get('giftStat/' + day.s)) || {};
    await db.update({
        ['giftDraw/' + uid + '/' + day.s]: { pts, s, at: now },
        ['giftLast/' + uid]: { at: now, s },
        ['giftStat/' + day.s]: { n: (Number(st.n) || 0) + 1, pts: (Number(st.pts) || 0) + pts },
    });
    return { ok: true, day: day.s, pts, s, at: now, next: now + GAP };
}
