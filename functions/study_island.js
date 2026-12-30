'use strict';
const { randomUUID } = require('node:crypto');

// The new /studyIslands subtree is server-only. The callable returns a
// projection, never the purchase nonces, raw sessions or another wallet.
const levels = [0, 30, 90, 180, 300, 600];
const catalog = Object.freeze({ palm: 20, bench: 25, cherry: 45, desk: 35, shade: 40, lights: 30 });
const keys = Object.keys(catalog);
const validID = v => typeof v === 'string' && /^[a-zA-Z0-9_-]{1,128}$/.test(v);
const amount = v => Number.isSafeInteger(v) && v >= 0 ? v : 0;
const levelOf = v => Math.min(levels.length - 1, amount(v?.level));
class IslandError extends Error {
    constructor(code, message) { super(message); this.code = code; }
}
const fail = (code, message) => { throw new IslandError(code, message); };
const read = async (db, path) => (await db.ref(path).get()).val();
const validItem = sku => typeof sku === 'string' && keys.includes(sku);

// Merge overlapping recorded intervals. Credited minutes, not idle time,
// limit each interval. Carry the highest verified total across log rotation.
function studyMinutes(rows, now) {
    const intervals = [];
    for (const s of Object.values(rows || {})) {
        if (!s || !amount(s.e) || !amount(s.m) || !amount(s.s) ||
            s.e > now + 60000 || s.e <= s.s) continue;
        intervals.push([Math.max(s.s, s.e - Math.min(720, s.m) * 60000), s.e]);
    }
    intervals.sort((a, b) => a[0] - b[0]);
    let until = 0, ms = 0;
    for (const [a, b] of intervals) {
        ms += Math.max(0, b - Math.max(a, until));
        until = Math.max(b, until);
    }
    return Math.floor(ms / 60000);
}
function visible(s) {
    return { level: levelOf(s), placed: keys.filter(k => s?.owned?.[k] === true && !s.hidden?.[k]) };
}
async function islandView(db, id) {
    const [s, wallet] = await Promise.all([
        read(db, 'studyIslands/' + id), read(db, 'users/' + id + '/points'),
    ]);
    return { ...visible(s), owned: keys.filter(k => s?.owned?.[k] === true),
        minutes: amount(s?.minutes), points: amount(wallet), shared: s?.shared === true, prices: catalog };
}
async function visit(db, id, other) {
    if (!validID(other) || id === other) fail('invalid-argument', 'friend');
    const [from, to, a, b, s] = await Promise.all([
        read(db, 'friends/' + id + '/' + other), read(db, 'friends/' + other + '/' + id),
        read(db, 'blockedUsers/' + id + '/' + other), read(db, 'blockedUsers/' + other + '/' + id),
        read(db, 'studyIslands/' + other),
    ]);
    if (!from || !to || a != null || b != null || s?.shared !== true)
        fail('permission-denied', 'private');
    return visible(s);
}

// Debit and its receipt are one transaction on this student's account.
// A retry after a lost response reuses the same private server nonce. No
// price, user identifier or balance from the caller is trusted.
async function purchase(db, uid, sku, quoted) {
    if (!validItem(sku) || quoted !== catalog[sku]) fail('invalid-argument', 'price');
    const home = db.ref('studyIslands/' + uid);
    const wallet = db.ref('users/' + uid);
    const nonce = randomUUID();
    const issued = await home.transaction(current => {
        const s = current || {};
        if (s.owned?.[sku] === true || s.pending?.[sku]) return;
        return {...s, pending: {...s.pending, [sku]: nonce}};
    });
    const state = issued.snapshot.val() || {};
    if (state.owned?.[sku] === true) return;
    const ticket = state.pending?.[sku];
    if (!ticket) fail('aborted', 'retry');
    const price = catalog[sku];
    const tx = await wallet.transaction(user => {
        // A cold Admin SDK cache can start with null. Return that same value
        // so the server compares it and re-runs with the actual account.
        if (user == null) return null;
        if (amount(user.points) < price || user.islandTickets?.[sku] === ticket) return;
        return {...user, points: user.points - price,
            islandTickets: {...user.islandTickets, [sku]: ticket}};
    });
    if (tx.snapshot.val()?.islandTickets?.[sku] !== ticket) {
        // Returning undefined may see an empty local cache on the first try.
        if (await read(db, 'users/' + uid + '/islandTickets/' + sku) !== ticket)
            fail('failed-precondition', 'balance');
    }
    await home.child('owned/' + sku).set(true);
    // Ranking is a mirror. Never overwrite a more recent points update.
    // Retry the mirror when the previous call stopped after the debit.
    if (tx.snapshot.val()?.islandTickets?.[sku] === ticket) {
        const after = tx.snapshot.val().points;
        const mirror = db.ref('leaderboard/' + uid + '/points');
        await mirror.transaction(v => v == null || v === after + price ? after : undefined).catch(() => {});
    }
}
async function runIsland(db, uid, data, now = Date.now()) {
    if (!validID(uid)) fail('unauthenticated', 'account');
    const { action, item } = data || {};
    if (action === 'visit') return visit(db, uid, data.friend);
    const home = db.ref('studyIslands/' + uid);
    if (action === 'load' || action === 'build') {
        // StudyLog IDs sort by completion time. Match StudyLog.mine's indexed query.
        const history = await db.ref('studyLog/' + uid).orderByKey().limitToLast(300).get();
        const minutes = studyMinutes(history.val(), now);
        if (action === 'build' && (!Number.isInteger(data.level) || data.level < 1 || data.level >= levels.length))
            fail('invalid-argument', 'level');
        await home.transaction(current => {
            const s = current || {};
            const total = Math.max(minutes, amount(s.minutes));
            const n = levelOf(s);
            const advance = action === 'build' && data.level === n + 1 && total >= levels[n + 1];
            return {...s, minutes: total, level: n + (advance ? 1 : 0)};
        });
    } else if (action === 'buy') {
        await purchase(db, uid, item, data.price);
    } else if (action === 'place') {
        if (!validItem(item) || typeof data.show !== 'boolean') fail('invalid-argument', 'item');
        if ((await read(db, 'studyIslands/' + uid + '/owned/' + item)) !== true)
            fail('permission-denied', 'item');
        await home.child('hidden/' + item).set(!data.show);
    } else if (action === 'share') {
        if (typeof data.allow !== 'boolean') fail('invalid-argument', 'sharing');
        await home.child('shared').set(data.allow);
    } else {
        fail('invalid-argument', 'action');
    }
    return islandView(db, uid);
}
module.exports = { runIsland, IslandError, studyMinutes, catalog, levels };
