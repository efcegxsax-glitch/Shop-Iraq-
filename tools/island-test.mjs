// Checks جزيرتي الدراسية (tutor-worker/src/island.js) with a small database that refuses a write when the value moved, as the real one does.
//   node tools/island-test.mjs
import { island, studyMinutes, PRICES } from '../tutor-worker/src/island.js';
let ok = 0, bad = 0;
const t = (name, cond, info) => { if (cond) ok++; else { bad++; console.log('FAIL', name, info === undefined ? '' : JSON.stringify(info)); } };
const NOW = 1790000000000, ses = (m, e = NOW) => ({ k: 'timer', m, e, s: e - m * 60000, p: m });
const mk = (min = 95) => {
    const st = { users: { a: { points: 100, other: 'x' }, b: { points: 5 } }, leaderboard: { a: { points: 100 } }, studyLog: { a: { l1: ses(min) } }, friends: { a: { b: { name: 'ب' } }, b: { a: { name: 'أ' } } } };
    const at = (p) => p.split('/').reduce((o, k) => (o == null ? undefined : o[k]), st), copy = (v) => (v === undefined ? null : structuredClone(v)), tag = (v) => JSON.stringify(v === undefined ? null : v);
    const save = (p, v) => { const ks = p.split('/'), last = ks.pop(); ks.reduce((o, k) => (o[k] ??= {}), st)[last] = v; };
    const tick = () => new Promise((r) => setTimeout(r, Math.random() * 3)), f = { failPut: null, st, writes: 0 };
    return Object.assign(f, {
        get: async (p) => { await tick(); return copy(at(p)); }, getE: async (p) => { await tick(); return { v: copy(at(p)), tag: tag(at(p)) }; },
        put: async (p, v) => { await tick(); if (f.failPut && f.failPut(p)) throw new Error('db_500'); save(p, v); f.writes++; },
        putIf: async (p, v, g) => { await tick(); if (tag(at(p)) !== g) return false; save(p, v); f.writes++; return true; },
    });
};
const why = async (p) => { try { await p; return null; } catch (e) { return e.status + ' ' + e.message; } };
{
    t('the same time counts once, the future not at all', studyMinutes({ a: ses(60), b: ses(30), c: ses(10, NOW + 900000) }, NOW) === 60);
    t('open longer than credited: the credited minutes', studyMinutes({ a: { m: 20, e: NOW, s: NOW - 200 * 60000 } }, NOW) === 20);
    t('broken lines are skipped', studyMinutes({ a: null, b: { m: 'x', e: 1, s: 0 }, c: { m: -5, e: NOW, s: 1 } }, NOW) === 0);
}
{
    const d = mk(35), go = (q) => island(d, 'a', q, NOW);
    t('no skipping', (await go({ act: 'build', level: 2 })).level === 0); t('stage 1', (await go({ act: 'build', level: 1 })).level === 1); t('stage 2 is early', (await go({ act: 'build', level: 2 })).level === 1);
    d.st.studyLog.a = {}; const r = await go({ act: 'load' }); t('the total stays when the log goes', r.minutes === 35 && r.level === 1, r);
    const w = d.writes; await go({ act: 'load' }); t('nothing new, nothing written', d.writes === w);
    for (const level of [0, 6, 1.5, '1', null]) t('bad stage ' + level, await why(go({ act: 'build', level })) === '400 level');
}
{
    const d = mk(), buy = (item, price) => island(d, 'a', { act: 'buy', item, price }, NOW);
    const rs = await Promise.all(Array.from({ length: 5 }, () => buy('palm', 20)));
    t('five taps, one debit', d.st.users.a.points === 80 && rs.every((r) => r.owned.join() === 'palm'), d.st.users.a); t('the rest of the account is as it was', d.st.users.a.other === 'x'); t('the ranking', d.st.leaderboard.a.points === 80);
    t('no ticket in the answer', !JSON.stringify(rs).includes(d.st.studyIslands.a.pending.palm) && !/pending|ticket/i.test(JSON.stringify(rs)));
    for (const [i, p] of [['palm', 1], ['palm', -20], ['palm', '20'], ['__proto__', 20], ['x/y', 20], ['gold', undefined]]) t('refused: ' + i + ' ' + p, await why(buy(i, p)) === '400 price');
    t('not enough', await why(island(d, 'b', { act: 'buy', item: 'desk', price: 35 }, NOW)) === '400 balance' && d.st.users.b.points === 5);
    t('no account', await why(island(d, 'zz', { act: 'buy', item: 'desk', price: 35 }, NOW)) === '400 balance' && !d.st.users.zz);
    d.st.users.b.points = 40; t('and after earning, it goes', (await island(d, 'b', { act: 'buy', item: 'desk', price: 35 }, NOW)).points === 5);
    t('hide', (await island(d, 'a', { act: 'place', item: 'palm', show: false }, NOW)).placed.length === 0); t('show, free', (await island(d, 'a', { act: 'place', item: 'palm', show: true }, NOW)).points === 80); t('not owned', await why(island(d, 'a', { act: 'place', item: 'desk', show: true }, NOW)) === '403 item');
}
{
    const d = mk(); d.failPut = (p) => p.endsWith('/owned/cherry'); t('the line drops after the debit', await why(island(d, 'a', { act: 'buy', item: 'cherry', price: 45 }, NOW)) !== null && d.st.users.a.points === 55 && d.st.leaderboard.a.points === 100);
    d.failPut = null; const r = await island(d, 'a', { act: 'buy', item: 'cherry', price: 45 }, NOW); t('trying again gives it without paying twice', r.points === 55 && r.placed.join() === 'cherry' && d.st.leaderboard.a.points === 55, r);
}
{   // points coming in while buying are not lost
    const d = mk(); d.st.users.a.points = 300; let stop = false, add = 0;
    const earn = (async () => { while (!stop) { const { v, tag } = await d.getE('users/a/points'); if (await d.putIf('users/a/points', v + 1, tag)) add++; await new Promise((r) => setTimeout(r, 6)); } })();
    for (const k of Object.keys(PRICES)) await island(d, 'a', { act: 'buy', item: k, price: PRICES[k] }, NOW); stop = true; await earn;
    t('all six while points come in', d.st.users.a.points === 300 + add - 195, [d.st.users.a.points, add]);
}
{
    const d = mk(), visit = () => island(d, 'b', { act: 'visit', friend: 'a' }, NOW); t('closed at first', await why(visit()) === '403 private'); await island(d, 'a', { act: 'share', allow: true }, NOW);
    t('open: the stage and what is shown only', JSON.stringify(await visit()) === '{"level":0,"placed":[]}');
    for (const [n, f] of [['the host blocked', () => { d.st.blockedUsers = { a: { b: true } }; }], ['the guest blocked', () => { d.st.blockedUsers = { b: { a: true } }; }], ['not a friend there', () => { d.st.blockedUsers = {}; delete d.st.friends.a.b; }]]) { f(); t(n, await why(visit()) === '403 private'); }
    for (const x of ['x/y', '', null, 'b', '../users/a']) t('bad friend ' + x, await why(island(d, 'b', { act: 'visit', friend: x }, NOW)) === '400 friend'); t('sharing must be yes or no', await why(island(d, 'a', { act: 'share', allow: 1 }, NOW)) === '400 sharing'); t('an unknown action', await why(island(d, 'a', { act: 'gift' }, NOW)) === '400 action');
}
console.log(`passed ${ok} failed ${bad}`); process.exit(bad ? 1 : 0);
