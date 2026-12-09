// عجلة الحظ: the day's spin is drawn here, never on the phone. A student may spin once a day, after studying the set number of
// minutes (rw/{uid}.dm: the study minutes the database itself lets grow no faster than the clock, see tools/rules.py). The prize
// is written to wheelSpin/{uid}/{day}; the app then claims its points under the rules. Phone-credit prizes are capped per month.
export const DEF = { on: true, min: 60, w10: 80, w100: 17, w1000: 2.9, wCard: 0.1, cards: 2 };
const PTS = { 10: 10, 100: 100, 1000: 1000, card: 0 };

// the Baghdad day: its number (as in rw/{uid}.d) and its date (YYYY-MM-DD)
export function bagDay(now) {
    const t = now + 3 * 3600000, d = new Date(t);
    return { n: Math.floor(t / 86400000), s: d.toISOString().slice(0, 10), ym: d.toISOString().slice(0, 7) };
}

// a weighted draw; rnd() in [0, 1)
export function draw(cfg, cardsLeft, rnd) {
    const w = [['10', +cfg.w10 || 0], ['100', +cfg.w100 || 0], ['1000', +cfg.w1000 || 0], ['card', cardsLeft > 0 ? +cfg.wCard || 0 : 0]];
    const tot = w.reduce((a, [, x]) => a + Math.max(0, x), 0);
    if (!(tot > 0)) return '10';
    let r = rnd() * tot;
    for (const [k, x] of w) { if ((r -= Math.max(0, x)) < 0) return k; }
    return '10';
}

export const cryptoRnd = () => { const a = new Uint32Array(1); crypto.getRandomValues(a); return a[0] / 4294967296; };

export async function spin(db, uid, now, rnd = cryptoRnd) {
    const cfg = Object.assign({}, DEF, (await db.get('wheel/cfg')) || {});
    if (cfg.on === false) return { ok: false, why: 'off' };
    const day = bagDay(now), path = 'wheelSpin/' + uid + '/' + day.s;
    const done = await db.get(path);
    if (done && done.r) return { ok: true, again: true, day: day.s, r: done.r, pts: Number(done.pts) || 0, c: done.c === true };
    const rw = (await db.get('rw/' + uid)) || {}, mins = Number(rw.d) === day.n ? Number(rw.dm) || 0 : 0;
    if (mins < cfg.min) return { ok: false, why: 'study', mins, need: cfg.min };
    const used = Number((await db.get('wheelStat/' + day.ym + '/cards')) || 0);
    const r = draw(cfg, (Number(cfg.cards) || 0) - used, rnd);
    const rec = { r, pts: PTS[r], at: now };
    const upd = { [path]: rec };
    if (r === 'card') { upd['wheelStat/' + day.ym + '/cards'] = used + 1; upd['wheelCards/' + day.s + '_' + uid] = { u: uid, day: day.s, at: now }; }
    await db.update(upd);
    return { ok: true, day: day.s, r, pts: rec.pts };
}
