// The ranks and badges end to end, on the local Firebase emulator only: students write under the real database rules, the Worker's
// own code (tutor-worker/src/honors.js) keeps the books.
//   npx firebase emulators:exec --config emu.json --only database --project demo-isp "node tools/honors-emulator-test.mjs"
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { ref, get, set, update } from 'firebase/database';
import { honorSync, honorScan, counted, wonRoom, runAt, dayOf, RANKS, BADGES } from '../tutor-worker/src/honors.js';
import { teamDuel, dueDuels } from '../tutor-worker/src/teamDuel.js';

const env = await initializeTestEnvironment({ projectId: 'demo-isp', database: { host: '127.0.0.1', port: 9000, rules: readFileSync(new URL('../database.rules.json', import.meta.url), 'utf8') } });
const ns = new URL(ref(env.unauthenticatedContext().database()).toString()).searchParams.get('ns') || 'demo-isp';
async function rq(path, method = 'GET', body, query = '', headers = {}) {
    const r = await fetch('http://127.0.0.1:9000/' + path + '.json?ns=' + ns + query, { method, body: body === undefined ? undefined : JSON.stringify(body), headers: { Authorization: 'Bearer owner', 'Content-Type': 'application/json', ...headers } });
    if (r.status === 412) return false;
    if (!r.ok) throw new Error(method + ' ' + path + query + ' ' + r.status + ' ' + (await r.text()).slice(0, 120));
    return { v: await r.json(), tag: r.headers.get('etag') };
}
const db = { ok: true, get: async (p, q) => (await rq(p, 'GET', undefined, q)).v, getE: (p) => rq(p, 'GET', undefined, '', { 'X-Firebase-ETag': 'true' }), putIf: async (p, v, t) => !!(await rq(p, 'PUT', v, '', { 'if-match': t })), put: (p, v) => rq(p, 'PUT', v), del: (p) => rq(p, 'DELETE'), update: (u) => rq('', 'PATCH', u) };
const as = (u) => env.authenticatedContext(u).database(), T = { '.sv': 'timestamp' };
let ok = 0, bad = 0; const t = (n, c, i) => { if (c) ok++; else { bad++; console.log('FAIL', n, i === undefined ? '' : JSON.stringify(i)); } };
const DAY = 864e5, MIN = 6e4, now = Date.now(), book = (u) => db.get('studentHonors/' + u), sync = (u, at = Date.now(), o) => honorSync(db, u, at, o);
const line = (e, m = 30) => ({ k: 'timer', s: e - m * MIN, e, m, p: 1 });
const student = (u, o = {}) => db.update({ ['users/' + u]: { fullName: u, points: 0, ...o }, ['leaderboard/' + u]: { name: u, points: o.points || 0 } });
// a student's own write of earned points, as the app sends it. The clock's 24 hours pass by moving pAt and pw back.
const earn = async (u, n) => { const r = await db.get('users/' + u), fresh = !r.pw || Date.now() - r.pw >= DAY; await update(ref(as(u)), { [`users/${u}/points`]: r.points + n, [`users/${u}/pAt`]: Math.max(Date.now() - 1000, (r.pAt || 0) + 20000), [`users/${u}/pw`]: fresh ? T : r.pw, [`users/${u}/pn`]: (fresh ? 0 : r.pn || 0) + n, [`leaderboard/${u}/points`]: r.points + n }); await db.put(`users/${u}/pAt`, 1); };
const spend = async (u, n) => { const r = await db.get('users/' + u); await update(ref(as(u)), { [`users/${u}/points`]: r.points - n, [`leaderboard/${u}/points`]: r.points - n }); };
const refused = async (p) => { try { await p; return false; } catch { return true; } };
await env.clearDatabase();
try {
    // the lifetime total
    await student('a'); await sync('a'); t('starts at bronze', (await book('a')).awards.bronze === 0 && (await db.get('honorIndex/a')) === 0, await book('a'));
    await earn('a', 200); await earn('a', 200); await sync('a'); t('earned 400', (await book('a')).earned === 400);
    await spend('a', 350); await sync('a'); t('spending takes nothing', (await book('a')).earned === 400 && (await db.get('users/a/points')) === 50);
    await earn('a', 200); const t0 = Date.now(); await sync('a'); let b = await book('a'); t('600: silver, dated', b.earned === 600 && b.awards.silver >= t0, b);
    await sync('a'); await Promise.all([sync('a'), sync('a'), sync('a')]); t('looking again adds nothing', (await book('a')).earned === 600);
    await earn('a', 100); await Promise.all([1, 2, 3, 4].map(() => sync('a'))); await sync('a'); t('four at once count it once', (await book('a')).earned === 700, await book('a'));
    await spend('a', 300); await earn('a', 200); await spend('a', 100); await earn('a', 100); await sync('a'); t('earning and spending between two looks', (await book('a')).earned === 1000 && 'p1k' in (await book('a')).awards, await book('a'));
    await db.update({ 'users/a/pw': now - DAY - 5000 }); await sync('a'); await earn('a', 200); await sync('a'); b = await book('a'); t('the next day goes on: gold', b.earned === 1200 && b.awards.gold > 0, b);
    // prizes claimed under the rules, each once
    await db.update({ 'giftDraw/a/2026-12-30': { pts: 50, s: 1, at: now }, 'prizeClaims/a/2026-12-26': { pts: 500, rank: 1, c: false, at: now - 5 }, 'pointCodes/AB-12': { points: 70, createdAt: 1 } });
    await sync('a'); t('not claimed yet', (await book('a')).earned === 1200); t('first of the week', (await book('a')).awards.first === now - 5);
    const claim = async (path, extra, n) => { const p = await db.get('users/a/points'); await update(ref(as('a')), { ...extra, 'users/a/pc': path, 'users/a/points': p + n, 'leaderboard/a/points': p + n }); };
    await claim('giftDraw/a/2026-12-30', { 'giftDraw/a/2026-12-30/c': true }, 50); await claim('prizeClaims/a/2026-12-26', { 'prizeClaims/a/2026-12-26/c': true }, 500);
    await claim('pointCodes/AB-12', { 'pointCodes/AB-12/used': true, 'pointCodes/AB-12/usedBy': 'a', 'pointCodes/AB-12/usedAt': now }, 70);
    await sync('a'); await sync('a'); t('three prizes, once', (await book('a')).earned === 1820, await book('a'));
    // refunds, returns
    await spend('a', 400); await sync('a'); await db.put('users/a/points', (await db.get('users/a/points')) + 400); await sync('a'); t('money back is not earned again', (await book('a')).earned === 1820);
    // the server's own prize
    await db.update({ 'users/a/points': { '.sv': { increment: 2000 } }, 'honorGain/a/t': { '.sv': { increment: 2000 } }, 'honorGain/a/w': now - 9 }); await sync('a'); await sync('a'); b = await book('a'); t('a team win: its points and the badge', b.earned === 3820 && b.awards.duel === now - 9, b);
    // pins stay
    await set(ref(as('a'), 'studentHonors/a/pins'), ['first', 'gold', 'p1k']); await earn('a', 10); await sync('a'); t('the pins stay after an update', (await book('a')).pins.join() === 'first,gold,p1k');
    // the first book: what is left and what was paid with points
    await student('old', { points: 300, pw: now - 1000, pn: 300 }); await db.update({ 'rwOrders/old': { x: { it: 'i', c: 1000, st: 'done' }, y: { it: 'i', c: 700, st: 'cancel' } }, 'shopMine/old/s1': true, 'shopMine/old/s2': true, 'shopOrders/s1': { u: 'old', pay: 'points', totalP: 200, st: 'new' }, 'shopOrders/s2': { u: 'old', pay: 'points', totalP: 900, st: 'cancel', refunded: true } });
    await sync('old'); b = await book('old'); t('300 left + 1000 + 200 spent, dates unknown', b.earned === 1500 && b.awards.gold === 0 && b.awards.p1k === 0, b); await sync('old'); t('and not again', (await book('old')).earned === 1500);
    await student('rich', { points: 1000000 }); await sync('rich'); b = await book('rich'); t('every rank and badge up to a million', [...Object.keys(RANKS), ...Object.keys(BADGES)].every((k) => b.awards[k] === 0) && Object.keys(b.awards).length === 11, b);
    // study
    const noon = Math.floor((now + 3 * 36e5) / DAY) * DAY - 3 * 36e5; // today's midnight in Baghdad
    await student('s'); await db.put('studyLog/s', Object.fromEntries([1, 2, 3, 4, 5, 6].map((d) => ['line00000' + d, line(noon - d * DAY + 9 * 36e5)])));
    await sync('s'); b = await book('s'); t('six days: no week yet', !('week' in b.awards) && b.awards.session === noon - 6 * DAY + 9 * 36e5, b);
    await db.update({ 'leaderboard/s/sm/2026-12': 5990, 'leaderboard/s/wt': now }); await sync('s'); b = await book('s'); t('the seventh from the ranking\'s stamp', b.awards.week === dayOf(now) * DAY && b.minutes === 5990 && !('hours' in b.awards), b);
    await db.del('studyLog/s'); await db.update({ 'leaderboard/s/sm/2027-01': 10, 'leaderboard/s/wt': now }); await sync('s'); b = await book('s'); t('100 hours; the week stays without the log', b.awards.hours > 0 && b.awards.week > 0 && b.minutes === 6000, b);
    t('30 days: baghdad days, a hole breaks it', runAt([...Array(30).keys()], 30) === 29 * DAY && runAt([...Array(29).keys(), 30], 30) === null && dayOf(Date.UTC(2026, 0, 1, 21, 1)) === dayOf(Date.UTC(2026, 0, 2, 5)));
    await db.put('userActivity/f', {}); await student('f'); await set(ref(as('f'), 'userActivity/f/2026-01-01'), { minutes: 99999, studySessions: 50, points: 9e6 }); await sync('f'); b = await book('f'); t('what a phone says it studied or earned counts for nothing', b.earned === 0 && Object.keys(b.awards).join() === 'bronze', b);
    // a live duel, played under the rules
    await student('d1'); await student('d2'); const qs = Array.from({ length: 7 }, () => ({ q: 'q?', o: ['a', 'b', 'c', 'd'], c: 1 }));
    await set(ref(as('d1'), 'duelRooms/abc123'), { host: 'd1', hn: 'a', subj: 'phys', n: 7, at: now, qs }); await update(ref(as('d2'), 'duelRooms/abc123'), { guest: 'd2', gn: 'b' }); await set(ref(as('d1'), 'duelRooms/abc123/startAt'), Date.now());
    for (let k = 0; k < 7; k++) { await set(ref(as('d1'), 'duelRooms/abc123/p/d1/ans/' + k), { i: 1, t: 2000 }); await set(ref(as('d2'), 'duelRooms/abc123/p/d2/ans/' + k), { i: k < 3 ? 1 : 0, t: 1000 }); }
    await sync('d1', Date.now(), { duel: 'abc123' }); t('not before the match is over', !('duel' in (await book('d1')).awards));
    const over = Date.now() + 40000; await sync('d2', over, { duel: 'abc123' }); await sync('d1', over, { duel: 'abc123' }); t('the winner only', 'duel' in (await book('d1')).awards && !('duel' in (await book('d2')).awards)); await sync('a', over, { duel: 'abc123' });
    const R = await db.get('duelRooms/abc123'); t('nor an outsider, nor against nobody', !wonRoom(R, 'zz', over) && !wonRoom({ ...R, p: { d1: R.p.d1 } }, 'd1', over + 1e6) && !wonRoom({ ...R, guest: 'd1' }, 'd1', over));
    const L = structuredClone(R); L.p.d2.left = R.startAt + 13000; t('left after three questions', wonRoom(L, 'd1', over)); L.p.d2.left = R.startAt + 5000; t('left at once: void', !wonRoom(L, 'd1', over));
    // who sees it
    const read = (me, p) => get(ref(as(me), p)).then((x) => x.val());
    t('another student sees the total and the pins', (await read('d1', 'studentHonors/a')).pins.length === 3 && (await read('d1', 'honorIndex')).a > 3000);
    await set(ref(as('a'), 'blockedUsers/a/d1'), { blockedAt: 1 }); t('blocked: neither sees the other', await refused(read('d1', 'studentHonors/a')) && await refused(read('a', 'studentHonors/d1')));
    t('and no request', await refused(update(ref(as('d1')), { 'friendRequests/a/d1': { fromUid: 'd1' }, 'sentFriendRequests/d1/a': { toUid: 'a' } })));
    await db.put('bannedUsers/d2', { at: 1, name: 'x' }); await sync('d2'); t('a banned account is in no list', (await db.get('honorIndex/d2')) === null && await refused(read('d1', 'studentHonors/d2')) && (await read('d2', 'studentHonors/d2')).v === 1);
    await db.del('bannedUsers/d2'); await sync('d2'); t('and back', (await db.get('honorIndex/d2')) === 0);
    t('forged through the rules', await refused(set(ref(as('a'), 'studentHonors/a/earned'), 1e6)) && await refused(set(ref(as('a'), 'honorIndex/a'), 1e6)) && await refused(set(ref(as('a'), 'users/a/pn'), 1500)));
    // the watch: whoever earned, then everybody in turn, inside the plan's 50 requests
    await db.del('honorScan'); await db.del('honorState'); await db.del('honorIndex'); for (let i = 0; i < 6; i++) await student('w' + i, { points: 10 * i });
    let most = 0; for (let i = 0; i < 40; i++) { const c = counted(db); await dueDuels(c, Date.now()); await honorScan(c, Date.now()); most = Math.max(most, c.n); }
    const all = Object.keys(await db.get('users')), idx = await db.get('honorIndex'); t('everybody has a book', all.every((u) => u in idx), { all, idx }); t('at most 49 requests a run', most <= 49, most); t('no errors', !(await db.get('honorScan/bad')), await db.get('honorScan/bad')); console.log('most requests in a run', most);
    t('the badges outlive a lost book only by evidence', (await book('rich')).earned === 1000000);
    await earn('w1', 100); const c1 = counted(db); await honorScan(c1, Date.now()); await db.put('users/w1/pAt', Date.now()); await honorScan(counted(db), Date.now()); t('a student who just earned is looked at first', (await db.get('honorIndex/w1')) === 110, await db.get('honorIndex/w1'));
    await db.del('users/w2'); await db.del('leaderboard/w2'); for (let i = 0; i < 40; i++) await honorScan(counted(db), Date.now()); t('a deleted account leaves nothing', !(await book('w2')) && !(await db.get('honorState/w2')) && !('w2' in (await db.get('honorIndex'))));
} catch (e) { bad++; console.log('FAIL', e.stack); }
console.log('passed', ok, 'failed', bad); await env.cleanup(); process.exit(bad ? 1 : 0);
