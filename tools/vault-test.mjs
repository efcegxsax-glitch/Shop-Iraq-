// Checks خزنة Premium (tutor-worker/src/vault.js) with a fake database.   node tools/vault-test.mjs
import { vaultSync, vaultOpen, vaultRequest, config, weekKey, DEF } from '../tutor-worker/src/vault.js';
let ok = 0, bad = 0;
const t = (n, c, i) => { if (c) ok++; else { bad++; console.log('FAIL', n, i === undefined ? '' : JSON.stringify(i)); } };
// a fake database: paths are flat keys, a read of a parent gathers its children (enough for these tests)
const mk = (st = {}) => {
    let ver = 0; const tags = {};
    const get = async (p) => {
        if (p in st) return st[p];
        const kids = Object.keys(st).filter((k) => k.startsWith(p + '/'));
        if (!kids.length) {
            const parts = p.split('/');
            for (let i = parts.length - 1; i > 0; i--) { const up = parts.slice(0, i).join('/'); if (up in st && st[up] && typeof st[up] === 'object') { let v = st[up]; for (const q of parts.slice(i)) v = v == null ? null : v[q]; return v ?? null; } }
            return null;
        }
        const o = {}; for (const k of kids) { const rest = k.slice(p.length + 1).split('/'); let c = o; rest.slice(0, -1).forEach((q) => { c = c[q] = c[q] || {}; }); c[rest[rest.length - 1]] = st[k]; } return o;
    };
    const setp = (k, v) => {
        // a write into a parent object written whole
        const parts = k.split('/');
        for (let i = parts.length - 1; i > 0; i--) { const up = parts.slice(0, i).join('/'); if (up in st && st[up] && typeof st[up] === 'object') { let c = st[up]; parts.slice(i, -1).forEach((q) => { c = c[q] = c[q] || {}; }); c[parts[parts.length - 1]] = v; return; } }
        st[k] = v;
    };
    return { st, get, update: async (u) => { for (const k of Object.keys(u)) { setp(k, u[k]); tags[k] = ++ver; } },
        getE: async (p) => ({ v: await get(p), tag: String(tags[p] || 0) }),
        putIf: async (p, v, tag) => { if (String(tags[p] || 0) !== tag) return false; setp(p, v); tags[p] = ++ver; return true; } };
};
const NOW = Date.UTC(2026, 11, 27, 9, 0), DAY = Math.floor((NOW + 10800000) / 86400000);
const r0 = () => 0;
const PRZ = { ph: { n: 'Galaxy A55', k: 'ship', w: 1, r: 0, left: 1, a: 'phone' }, cd: { n: 'كارت 10,000', k: 'card', w: 1, r: 2, left: 5 }, pt: { n: '250 نقطة', k: 'pts', pts: 250, w: 1, r: 3 } };
const base = (extra = {}) => ({ 'premium/u1': { at: 1, until: NOW + 30 * 86400000 }, 'vault/cfg': { p: JSON.parse(JSON.stringify(PRZ)) }, 'leaderboard/u1/name': 'علي', ...extra });
{
    const db = mk({ 'vault/cfg': {} });
    t('not premium: refused', (await vaultSync(db, 'u1', NOW)).why === 'prem');
    const db2 = mk({ 'premium/u1': { at: 1, until: NOW - 1 } });
    t('ended premium: refused', (await vaultSync(db2, 'u1', NOW)).why === 'prem');
    const db3 = mk({ 'premium/u1': { at: 1 }, 'vault/cfg': { on: false } });
    t('switched off', (await vaultSync(db3, 'u1', NOW)).why === 'off');
}
{
    const db = mk(base({ 'rw/u1': { d: DAY, dm: 599 } }));
    const a = await vaultSync(db, 'u1', NOW);
    t('9 h 59 m: no ticket yet', a.ok && a.n === 0 && !a.got && a.need === 600, a);
    db.st['rw/u1'] = { d: DAY, dm: 600 };
    const b = await vaultSync(db, 'u1', NOW);
    t('10 hours: a ticket', b.ok && b.n === 1 && b.got && b.today, b);
    const c = await vaultSync(db, 'u1', NOW + 1000);
    t('the same day: no second ticket', c.n === 1 && !c.got, c);
    db.st['rw/u1'] = { d: DAY - 1, dm: 600 };
    const d = await vaultSync(db, 'u1', NOW + 86400000);
    t('yesterday\'s minutes don\'t count today', d.n === 1 && !d.got, d);
    db.st['rw/u1'] = { d: DAY + 1, dm: 600 };
    const e = await vaultSync(db, 'u1', NOW + 86400000);
    t('next day with 10 hours: a second ticket', e.n === 2 && e.got, e);
}
{
    const db = mk(base({ 'vaultTk/u1': { n: 1 } }));
    const a = await vaultOpen(db, 'u1', NOW, r0);
    t('one ticket: not enough', !a.ok && a.why === 'tickets' && a.cost === 2, a);
    db.st['vaultTk/u1'] = { n: 5 };
    const b = await vaultOpen(db, 'u1', NOW, r0);
    t('opens: the first prize, two tickets gone', b.ok && b.prize.p === 'ph' && b.prize.k === 'ship' && b.n === 3, b);
    t('stock counted down', db.st['vault/cfg'].p.ph.left === 0);
    t('kept for the student', db.st['vaultOpen/u1/' + b.id].n === 'Galaxy A55');
    t('listed among the winners with the name', db.st['vaultWins/' + b.id].nm === 'علي');
    t('week counted', db.st['vaultWk/u1/' + weekKey(NOW)] === 1);
    const c = await vaultOpen(db, 'u1', NOW + 1, r0);
    t('the phone is gone: the next prize', c.ok && c.prize.p === 'cd', c);
    const d = await vaultOpen(db, 'u1', NOW + 2, r0);
    t('no tickets left', !d.ok && d.why === 'tickets', d);
}
{
    const db = mk(base({ 'vaultTk/u1': { n: 20 }, [`vaultWk/u1/${weekKey(NOW)}`]: 3 }));
    const a = await vaultOpen(db, 'u1', NOW, r0);
    t('3 opens this week: wait for next week', !a.ok && a.why === 'week', a);
    const b = await vaultOpen(db, 'u1', NOW + 7 * 86400000, r0);
    t('next week opens again', b.ok, b);
}
{
    const db = mk(base({ 'vaultTk/u1': { n: 2 }, 'vault/cfg': { p: { pt: PRZ.pt } } }));
    const a = await vaultOpen(db, 'u1', NOW, r0);
    t('a points prize: not listed among the winners', a.ok && a.prize.pts === 250 && !Object.keys(db.st).some((k) => k.startsWith('vaultWins')), a);
    const r = await vaultRequest(db, 'u1', NOW, { id: a.id, nm: 'علي حسن', ph: '07701234567', gov: 'بغداد', addr: 'الكرادة' });
    t('points can\'t be requested', !r.ok && r.why === 'pts', r);
}
{
    // two taps at once: the ticket guard lets only one through
    const db = mk(base({ 'vaultTk/u1': { n: 2 } }));
    const [a, b] = await Promise.all([vaultOpen(db, 'u1', NOW, r0), vaultOpen(db, 'u1', NOW, r0)]);
    t('two at once: one opens', [a, b].filter((x) => x.ok).length === 1 && db.st['vaultTk/u1'].n === 0, [a, b]);
}
{
    const db = mk(base({ 'vaultTk/u1': { n: 2 } }));
    const a = await vaultOpen(db, 'u1', NOW, r0);
    t('bad phone refused', (await vaultRequest(db, 'u1', NOW, { id: a.id, nm: 'علي حسن', ph: '123', gov: 'بغداد', addr: 'الكرادة' })).why === 'bad');
    t('no address refused', (await vaultRequest(db, 'u1', NOW, { id: a.id, nm: 'علي حسن', ph: '07701234567', gov: 'بغداد' })).why === 'bad');
    const r = await vaultRequest(db, 'u1', NOW, { id: a.id, nm: 'علي حسن', ph: '0770 123 4567', gov: 'بغداد', addr: 'الكرادة، قرب الجامع' });
    t('request sent', r.ok && db.st['vaultReq/' + a.id].ph === '07701234567' && db.st['vaultReq/' + a.id].st === 'new', db.st['vaultReq/' + a.id]);
    t('the student sees it asked', db.st['vaultOpen/u1/' + a.id].st === 'new');
    t('only once', (await vaultRequest(db, 'u1', NOW, { id: a.id, nm: 'علي حسن', ph: '07701234567', gov: 'بغداد', addr: 'الكرادة' })).why === 'done');
    t('someone else\'s prize: not found', (await vaultRequest(db, 'u2', NOW, { id: a.id, nm: 'علي حسن', ph: '07701234567', gov: 'x', addr: 'xxxxx' })).why === 'none');
}
{
    const db = mk(base({ 'vaultTk/u1': { n: 2 }, 'vault/cfg': { p: { cd: PRZ.cd } } }));
    const a = await vaultOpen(db, 'u1', NOW, r0);
    t('a card needs a network', (await vaultRequest(db, 'u1', NOW, { id: a.id, nm: 'نور', ph: '07801234567', net: 'x' })).why === 'bad');
    t('…with one it goes', (await vaultRequest(db, 'u1', NOW, { id: a.id, nm: 'نور الهدى', ph: '07801234567', net: 'zain' })).ok);
}
{
    const c = config({ hrs: 50, cost: 0, p: { 'bad id!': { n: 'x', k: 'pts', pts: 5, w: 1 }, a: { n: '', k: 'pts', pts: 5, w: 1 }, b: { n: 'y', k: 'pts', pts: 0, w: 1 } } });
    t('settings kept in bounds, bad prizes left out: the defaults', c.hrs === 10 && c.cost === 1 && c.p === DEF.p, c);
    t('the week starts on Saturday', weekKey(Date.UTC(2026, 11, 26, 12)) === '2026-12-26' && weekKey(Date.UTC(2027, 0, 1, 12)) === '2026-12-26' && weekKey(Date.UTC(2027, 0, 2, 12)) === '2027-01-02');
}
console.log('passed', ok, 'failed', bad);
process.exit(bad ? 1 : 0);
