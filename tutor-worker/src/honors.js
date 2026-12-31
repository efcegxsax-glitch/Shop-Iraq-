// رتب الطالب وشاراته: what a student ever earned, kept by the server (the app: flutter_app/lib/data/honor_store.dart).
//   studentHonors/{uid} = { v: 1, earned, awards: { id: ms }, minutes, friends, pins }   what the profile shows; pins are the student's own
//   honorIndex/{uid} = earned                                                           the badge beside a name in lists; public accounts only
//   honorState/{uid}                                                                    the book itself (this file only): what was counted already
//   honorGain/{uid} = { t, w }                                                          points the server paid by itself (team duels), and the win's time
// Nothing here comes from what a phone says it earned. The sources, all held by the database rules:
//   ordinary points: users/{uid}/pn, the points earned in the 24-hour window pw (it only moves together with the points)
//   prizes: the claimed records of the gift, the wheel, the weekly prizes, the vault and the panel's codes
//   study: leaderboard/{uid}/sm (tied to the server's clock), its stamp wt, and studyLog (never older than 48 h when written)
// Spending lowers none of them. Every source is compared with what the book counted before, under an ETag, so a repeated or a
// simultaneous run adds nothing twice. Tested in tools/honors-test.mjs and tools/honors-emulator-test.mjs.
export const RANKS = { bronze: 0, silver: 500, gold: 1200, elite: 4500, ambassador: 10000 };
export const BADGES = { p1k: 1000, p10k: 10000, p50k: 50000, p100k: 100000, p500k: 500000, million: 1000000 };
const DAY = 86400000, HOUR = 3600000, WINDOW_MOST = 4500;
const num = (v) => (typeof v === 'number' && Number.isFinite(v) && v > 0 ? Math.floor(v) : 0);
const rows = (o) => Object.values(o && typeof o === 'object' ? o : {}).filter((x) => x && typeof x === 'object');
export const okUid = (u) => typeof u === 'string' && /^[A-Za-z0-9_-]{1,128}$/.test(u) && !Object.hasOwn(Object.prototype, u);
export const dayOf = (ms) => Math.floor((ms + 3 * HOUR) / DAY);   // the day in Baghdad

// the day (its midnight, ms) on which `n` days in a row were first reached, or null
export function runAt(days, n) {
    let run = 0, last = null;
    for (const d of days) { run = last !== null && d === last + 1 ? run + 1 : 1; last = d; if (run === n) return d * DAY; }
    return null;
}

// تحدي مباشر, 1 against 1: did `uid` really win this room? The score is worked out again from the answers each of the two wrote
// themselves (the rules let nobody write the other's), and only once the match is over. Same sums as the app's DlClock.
const Q = 12000, REV = 3200;
export function wonRoom(r, uid, now) {
    if (!r || typeof r.startAt !== 'number' || !r.host || !r.guest || r.host === r.guest || (uid !== r.host && uid !== r.guest)) return false;
    const opp = uid === r.host ? r.guest : r.host, qs = Object.values(r.qs || {}), p = r.p || {};
    const an = (u, k) => { const a = ((p[u] || {}).ans || {})[k]; return a && typeof a.i === 'number' && typeof a.t === 'number' ? a : null; };
    if (qs.length !== 7 || !qs.some((q, k) => an(opp, k))) return false;   // an account that never played is no opponent
    const pts = (a, c) => (a && a.i === c ? 100 + Math.max(0, Math.round((Q - a.t) / Q * 100)) : 0);
    const left = num((p[opp] || {}).left), until = left ? Math.min(left, now) : now;
    let t = r.startAt, done = 0;
    for (let k = 0; k < 7; k++) {
        const a = an(uid, k), b = an(opp, k), both = a && b ? Math.min(Q, Math.max(a.t, b.t)) : 0;
        t += both > 0 ? both + 2200 : Q + REV;
        if (until + 1500 >= t) done++; else break;   // 1.5 s for the phones' clocks
    }
    if (done < 7) return !!left && done >= 3;        // the other one left after three questions or more
    let mine = 0, his = 0;
    for (let k = 0; k < 7; k++) { mine += pts(an(uid, k), qs[k].c); his += pts(an(opp, k), qs[k].c); }
    return mine > his;
}

const claimed = (o) => rows(o).filter((x) => x.c === true).reduce((a, x) => a + num(x.pts), 0);

// Brings one student's book up to date and publishes it. opts: row = users/{uid} when it was read already, duel = a live duel's room
// to look at. -> { earned, awards } | null (no such account, or another run is doing it right now)
export async function honorSync(db, uid, now, opts = {}) {
    if (!okUid(uid)) return null;
    // the account first and the prizes after it: a prize can then never be in the points and still missing from the prizes read
    const { v: old, tag } = await db.getE('honorState/' + uid);
    const row = opts.row || await db.get('users/' + uid);
    if (!row) {
        if (old) await db.update({ ['studentHonors/' + uid]: null, ['honorIndex/' + uid]: null, ['honorState/' + uid]: null, ['honorGain/' + uid]: null });
        return null;
    }
    if (typeof row.fullName !== 'string') return null;
    const q = (p, by, more) => db.get(p, '&orderBy=' + encodeURIComponent(JSON.stringify(by)) + more);
    const [lb0, log, gift, wheel, prize, vault, codes, gain, ban, friends, rw, room] = await Promise.all([
        db.get('leaderboard/' + uid), q('studyLog/' + uid, 'e', '&startAt=' + (old ? num(old.at) - 3 * DAY : 0)),
        db.get('giftDraw/' + uid), db.get('wheelSpin/' + uid), db.get('prizeClaims/' + uid), db.get('vaultOpen/' + uid),
        q('pointCodes', 'usedBy', '&equalTo=' + encodeURIComponent(JSON.stringify(uid))), db.get('honorGain/' + uid),
        db.get('bannedUsers/' + uid), db.get('friends/' + uid, '&shallow=true'),
        row.rwc === true && !(old && old.rw) ? db.get('rw/' + uid) : null,
        opts.duel && !(old && old.aw && 'duel' in old.aw) ? db.get('duelRooms/' + opts.duel) : null,
    ]);
    const lb = lb0 || {}, points = num(row.points), pw = num(row.pw), pn = Math.min(WINDOW_MOST, num(row.pn));
    const prizes = claimed(gift) + claimed(wheel) + claimed(prize) + claimed(vault) + rows(codes).filter((x) => x.used === true).reduce((a, x) => a + num(x.points), 0) + num((gain || {}).t);

    let earned;
    if (old) {
        earned = num(old.e) + (pw === num(old.pw) ? Math.max(0, pn - num(old.pn)) : pw > num(old.pw) ? pn : 0) + Math.max(0, prizes - num(old.c));
        if (rw) earned += Math.max(0, num(rw.m) - num(rw.s));
    } else {
        // the first time: what is left, and what the orders say was paid with points (a cancelled order's points came back)
        const [ro, mine] = await Promise.all([db.get('rwOrders/' + uid), db.get('shopMine/' + uid, '&shallow=true')]);
        const so = await Promise.all(Object.keys(mine || {}).slice(-6).map((id) => db.get('shopOrders/' + id)));
        earned = points + rows(ro).filter((o) => o.st !== 'cancel').reduce((a, o) => a + num(o.c), 0)
            + so.filter((o) => o && o.u === uid && o.pay === 'points' && o.st !== 'cancel' && o.refunded !== true).reduce((a, o) => a + num(o.totalP), 0);
    }
    // nobody holds more than they earned: covers what has no record of its own (a prize the panel added by hand, an app from before pn)
    earned = Math.min(1000000000, Math.max(earned, points));

    const lines = rows(log).filter((l) => [l.s, l.e, l.m].every(Number.isFinite) && l.m >= 1 && l.m <= 720 && l.e <= now + 60000 && l.e - l.s >= l.m * 60000);
    const total = rows({ sm: lb.sm }).flatMap((m) => Object.values(m)).reduce((a, m) => a + num(m), 0), wt = Math.min(num(lb.wt), now);
    const days = [...new Set([...((old && old.d) || []), ...lines.map((l) => dayOf(l.e)), ...(wt && total ? [dayOf(wt)] : [])])].sort((a, b) => a - b);

    const aw = { ...((old && old.aw) || {}) }, minutes = Math.max(num(old && old.m), total);
    const give = (id, at) => { if (!(id in aw)) aw[id] = Math.max(0, Math.floor(at || 0)); };
    for (const [id, min] of [...Object.entries(RANKS), ...Object.entries(BADGES)]) if (earned >= min) give(id, old ? now : 0);
    if (lines.length) give('session', Math.min(...lines.map((l) => l.e)));
    else if (total) give('session', old ? wt : 0);
    for (const [id, n] of [['week', 7], ['month', 30]]) { const at = runAt(days, n); if (at !== null) give(id, at); }
    if (minutes >= 6000) give('hours', old ? now : 0);
    const firsts = rows(prize).filter((x) => x.rank === 1);
    if (firsts.length) give('first', Math.min(...firsts.map((x) => num(x.at))));
    if (num((gain || {}).w)) give('duel', num(gain.w));
    if (room && wonRoom(room, uid, now)) give('duel', now);

    const fr = Object.keys(friends || {}).length;
    // a row read a moment before another run's never turns the window back
    const late = old && pw < num(old.pw), same = old && pw === num(old.pw);
    const book = { e: earned, pw: late ? num(old.pw) : pw, pn: late ? num(old.pn) : same ? Math.max(pn, num(old.pn)) : pn, c: prizes, rw: !!(old && old.rw) || row.rwc === true, aw, d: days.slice(-45), m: minutes, at: now };
    if (!await db.putIf('honorState/' + uid, book, tag)) return null;
    // a banned account, or one that isn't in the public ranking, is in no list, and only its owner reads its record (rules)
    const banned = !!ban && !(typeof ban.until === 'number' && ban.until <= now), at = 'studentHonors/' + uid + '/';
    await db.update({
        [at + 'v']: 1, [at + 'earned']: earned, [at + 'awards']: aw, [at + 'minutes']: minutes, [at + 'friends']: fr,
        ['honorIndex/' + uid]: !banned && typeof lb.name === 'string' && lb.name.trim() ? earned : null,
    });
    return { earned, awards: aw };
}

// a database that counts its requests: the Worker's free plan allows 50 in one run
export function counted(db) {
    const c = { ok: db.ok, n: 1 };   // 1: the sign-in token
    for (const k of ['get', 'getE', 'put', 'putIf', 'update', 'del']) c[k] = (...a) => { c.n++; return db[k](...a); };
    return c;
}

// Every two minutes, after the team duels: the students who earned since the last look, then the next of everybody in turn (older
// apps, the website, and everyone's first book), and one book whose account may be gone. `db` is a counted() one.
const FIRST = 22, MOST = 49;
export async function honorScan(db, now) {
    if (!db.ok || db.n > 20) return null;
    const st = (await db.get('honorScan')) || {}, up = {}, done = [];
    const room = () => MOST - 2 - db.n >= FIRST;
    const from = Math.min(num(st.p), now) || now - HOUR;
    const act = await db.get('users', '&orderBy="pAt"&startAt=' + (from + 1) + '&endAt=' + (now + 10000) + '&limitToFirst=2');
    const one = async (uid, row) => {
        done.push(uid);
        try { await honorSync(db, uid, now, { row }); } catch (e) { up['honorScan/bad'] = { at: now, m: String((e && e.message) || e).slice(0, 80) }; }
    };
    for (const [uid, row] of Object.entries(act || {}).sort((a, b) => num(a[1].pAt) - num(b[1].pAt))) {
        if (!room()) break;
        await one(uid, row); up['honorScan/p'] = num(row.pAt);
    }
    const next = async (path, cur) => {
        const r = (await db.get(path, '&orderBy="$key"' + (cur ? '&startAt=' + encodeURIComponent(JSON.stringify(cur)) : '') + '&limitToFirst=2')) || {};
        const id = Object.keys(r).filter((k) => k !== cur).sort()[0];
        return id ? [id, r[id]] : null;
    };
    if (room()) {
        const n = await next('users', st.u);
        if (n && !done.includes(n[0])) await one(...n);
        up['honorScan/u'] = n ? n[0] : null;   // the end: from the start again
    }
    if (MOST - 1 - db.n >= 4) {
        const n = await next('honorState', st.x);
        if (n && !(await db.get('users/' + n[0] + '/fullName')) && !(await db.get('users/' + n[0], '&shallow=true')))
            for (const p of ['studentHonors/', 'honorIndex/', 'honorState/', 'honorGain/']) up[p + n[0]] = null;
        up['honorScan/x'] = n ? n[0] : null;
    }
    up['honorScan/at'] = now; up['honorScan/n'] = done.length;
    await db.update(up);
    return done;
}
