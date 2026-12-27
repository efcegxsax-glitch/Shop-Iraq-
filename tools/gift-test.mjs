// Checks the daily gift's draw (tutor-worker/src/gift.js) with a fake database.   node tools/gift-test.mjs
import { giftOpen, prizes, draw, GAP, DEF } from '../tutor-worker/src/gift.js';
let ok = 0, bad = 0;
const t = (n, c, i) => { if (c) ok++; else { bad++; console.log('FAIL', n, i === undefined ? '' : JSON.stringify(i)); } };
const mk = (st = {}) => ({ st, get: async (p) => (p in st ? st[p] : null), update: async (u) => { for (const k of Object.keys(u)) st[k] = u[k]; } });
const NOW = Date.UTC(2026, 11, 27, 9, 0);
const r0 = () => 0, r99 = () => 0.9999;
{
    const db = mk();
    const a = await giftOpen(db, 'u1', NOW, r0);
    t('first gift: the first prize, run 1', a.ok && a.pts === 5 && a.s === 1 && a.next === NOW + GAP, a);
    t('written for the day and as the last', db.st['giftDraw/u1/2026-12-27'].pts === 5 && db.st['giftLast/u1'].at === NOW);
    t('counted for the panel', db.st['giftStat/2026-12-27'].n === 1 && db.st['giftStat/2026-12-27'].pts === 5);
    const b = await giftOpen(db, 'u1', NOW + 3600000, r99);
    t('opened again before claiming: the same prize', b.ok && b.again && b.pts === 5, b);
    db.st['giftDraw/u1/2026-12-27'].c = true;
    const c = await giftOpen(db, 'u1', NOW + 3600000, r99);
    t('claimed: wait till 24 h', !c.ok && c.why === 'wait' && c.next === NOW + GAP, c);
    const d = await giftOpen(db, 'u1', NOW + GAP + 1000, r99);
    t('next day: a new prize, the run goes on', d.ok && !d.again && d.pts === 100 && d.s === 2, d);
    t('stats only count new draws', db.st['giftStat/2026-12-27'].n === 1);
}
{
    const db = mk({ 'giftLast/u2': { at: NOW - 50 * 3600000, s: 6 } });
    const a = await giftOpen(db, 'u2', NOW, r0);
    t('more than 48 h: the run starts again', a.s === 1, a);
}
{
    const db = mk({ 'giftLast/u3': { at: NOW - 30 * 3600000, s: 6 } });
    const a = await giftOpen(db, 'u3', NOW, r0);
    t('7th day in a row pays double', a.s === 7 && a.pts === 10, a);
    const db2 = mk({ 'giftLast/u3': { at: NOW - 30 * 3600000, s: 6 }, 'gift/cfg': { x7: false } });
    t('…unless switched off', (await giftOpen(db2, 'u3', NOW, r0)).pts === 5);
}
{
    const db = mk({ 'gift/cfg': { on: false } });
    const a = await giftOpen(db, 'u4', NOW, r0);
    t('switched off: nothing', !a.ok && a.why === 'off' && !Object.keys(db.st).some((k) => k.startsWith('giftDraw')), a);
}
{
    const db = mk({ 'gift/cfg': { p: { a: { n: 7, w: 1 }, b: { n: 3000, w: 50 }, c: { n: 0, w: 9 }, d: { n: 20, w: 0 } } } });
    const a = await giftOpen(db, 'u5', NOW, r99);
    t('the panel\'s prizes, bad ones left out', a.pts === 7, a);
    t('no usable prize: the defaults', prizes({ p: [{ n: -1, w: 1 }] }) === DEF.p);
}
{
    const list = prizes({}), n = {}; let s = 1;
    const rnd = () => ((s = (s * 16807) % 2147483647) / 2147483647);
    for (let i = 0; i < 100000; i++) { const x = draw(list, rnd); n[x] = (n[x] || 0) + 1; }
    t('the weights hold (about 40% fives, 2% hundreds)', Math.abs(n[5] / 1000 - 40) < 1.5 && Math.abs(n[100] / 1000 - 2) < 0.5, n);
}
console.log('passed', ok, 'failed', bad);
process.exit(bad ? 1 : 0);
