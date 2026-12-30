// جزيرتي الدراسية: the student's island, its stages, its six decorations and a friend's visit. The same rules, prices and answers as
// functions/study_island.js (the Firebase function the feature was written for), kept here because this server already runs.
// studyIslands/{uid} = { level, minutes, owned, hidden, pending, shared } has no database rule, so no phone reads or writes it: the
// answers never carry the purchase tickets, the recorded sessions or anyone else's points. Tested in tools/island-test.mjs.
export const LEVELS = [0, 30, 90, 180, 300, 600];
export const PRICES = Object.freeze({ palm: 20, bench: 25, cherry: 45, desk: 35, shade: 40, lights: 30 });
const KEYS = Object.keys(PRICES), TRIES = 12;
const validID = (v) => typeof v === 'string' && /^[a-zA-Z0-9_-]{1,128}$/.test(v);
const validItem = (v) => typeof v === 'string' && KEYS.includes(v);
const amount = (v) => (Number.isSafeInteger(v) && v >= 0 ? v : 0);
const levelOf = (v) => Math.min(LEVELS.length - 1, amount(v && v.level));

export class IslandError extends Error { constructor(status, why) { super(why); this.status = status; } }
const fail = (status, why) => { throw new IslandError(status, why); };

// Changes one place only while it is still what fn was given, and asks fn again when it moved meanwhile. fn returns the new value, or
// undefined to leave it. -> what is there afterwards
async function change(db, path, fn) {
    for (let i = 0; i < TRIES; i++) {
        const { v, tag } = await db.getE(path), next = fn(v);
        if (next === undefined) return v;
        if (await db.putIf(path, next, tag)) return next;
        await new Promise((r) => setTimeout(r, 15 * (i + 1) * Math.random()));
    }
    fail(409, 'retry');
}

// The minutes of the recorded sessions, the same time counted once. A session is worth the minutes it was credited, not the time it stood open.
export function studyMinutes(rows, now) {
    const spans = [];
    for (const s of Object.values(rows || {})) {
        if (!s || !amount(s.e) || !amount(s.m) || !amount(s.s) || s.e > now + 60000 || s.e <= s.s) continue;
        spans.push([Math.max(s.s, s.e - Math.min(720, s.m) * 60000), s.e]);
    }
    spans.sort((a, b) => a[0] - b[0]);
    let until = 0, ms = 0;
    for (const [a, b] of spans) { ms += Math.max(0, b - Math.max(a, until)); until = Math.max(b, until); }
    return Math.floor(ms / 60000);
}

const visible = (s) => ({ level: levelOf(s), placed: KEYS.filter((k) => s?.owned?.[k] === true && !s.hidden?.[k]) });
async function view(db, uid) {
    const [s, points] = await Promise.all([db.get('studyIslands/' + uid), db.get('users/' + uid + '/points')]);
    return { ...visible(s), owned: KEYS.filter((k) => s?.owned?.[k] === true), minutes: amount(s?.minutes), points: amount(points), shared: s?.shared === true, prices: PRICES };
}

// a friend's island: friends on both sides, neither blocked the other, and the owner opened it. Only the stage and what is on show.
async function visit(db, uid, other) {
    if (!validID(other) || uid === other) fail(400, 'friend');
    const [mine, theirs, a, b, s] = await Promise.all(['friends/' + uid + '/' + other, 'friends/' + other + '/' + uid, 'blockedUsers/' + uid + '/' + other, 'blockedUsers/' + other + '/' + uid, 'studyIslands/' + other].map((p) => db.get(p)));
    if (!mine || !theirs || a != null || b != null || s?.shared !== true) fail(403, 'private');
    return visible(s);
}

// The points go down and the ticket of the purchase goes in with one write to the student's account, so a second tap, or trying again
// after a lost answer, finds its ticket and pays nothing. The price and the balance are this server's, never the phone's.
async function buy(db, uid, item, quoted) {
    if (!validItem(item) || quoted !== PRICES[item]) fail(400, 'price');
    const home = 'studyIslands/' + uid, price = PRICES[item], nonce = crypto.randomUUID();
    const s = await change(db, home, (cur) => (cur?.owned?.[item] === true || cur?.pending?.[item] ? undefined : { ...cur, pending: { ...cur?.pending, [item]: nonce } }));
    if (s?.owned?.[item] === true) return;
    const ticket = s.pending[item];
    const user = await change(db, 'users/' + uid, (u) => (!u || amount(u.points) < price || u.islandTickets?.[item] === ticket ? undefined : { ...u, points: u.points - price, islandTickets: { ...u.islandTickets, [item]: ticket } }));
    if (user?.islandTickets?.[item] !== ticket) fail(400, 'balance');
    await db.put(home + '/owned/' + item, true);
    // the ranking shows the same number; never over a newer one
    await change(db, 'leaderboard/' + uid + '/points', (v) => (v == null || v === user.points + price ? user.points : undefined)).catch(() => {});
}

// q: { act: load | build | buy | place | share | visit, ... } -> the island, or throws IslandError(status, why)
export async function island(db, uid, q, now = Date.now()) {
    if (!validID(uid)) fail(401, 'signin');
    const act = q && q.act, home = 'studyIslands/' + uid;
    if (act === 'visit') return visit(db, uid, q.friend);
    if (act === 'load' || act === 'build') {
        if (act === 'build' && (!Number.isInteger(q.level) || q.level < 1 || q.level >= LEVELS.length)) fail(400, 'level');
        // the ids of the log go up with time: the 300 newest. The highest total seen is kept when older lines go.
        const minutes = studyMinutes(await db.get('studyLog/' + uid, '&orderBy=' + encodeURIComponent('"$key"') + '&limitToLast=300'), now);
        await change(db, home, (s) => {
            const total = Math.max(minutes, amount(s?.minutes)), n = levelOf(s), up = act === 'build' && q.level === n + 1 && total >= LEVELS[n + 1];
            if (s && !up && s.minutes === total && s.level === n) return undefined;
            return { ...s, minutes: total, level: n + (up ? 1 : 0) };
        });
    } else if (act === 'buy') {
        await buy(db, uid, q.item, q.price);
    } else if (act === 'place') {
        if (!validItem(q.item) || typeof q.show !== 'boolean') fail(400, 'item');
        if ((await db.get(home + '/owned/' + q.item)) !== true) fail(403, 'item');
        await db.put(home + '/hidden/' + q.item, !q.show);
    } else if (act === 'share') {
        if (typeof q.allow !== 'boolean') fail(400, 'sharing');
        await db.put(home + '/shared', q.allow);
    } else fail(400, 'action');
    return view(db, uid);
}
