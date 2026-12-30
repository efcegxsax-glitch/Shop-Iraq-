// Checks the automatic switch-off of a moderator (tutor-worker/src/modwatch.js) with a fake database.
//   node tools/modwatch-test.mjs
import { modWatch, MOD_WINDOW } from '../tutor-worker/src/modwatch.js';
let ok = 0, bad = 0;
const t = (name, cond, info) => { if (cond) ok++; else { bad++; console.log('FAIL', name, info === undefined ? '' : JSON.stringify(info)); } };
const NOW = 1790000000000;
const mk = (st) => {
    const pushes = [];
    const db = {
        get: async (p) => (p in st ? st[p] : null),
        update: async (u) => { for (const k of Object.keys(u)) st[k] = u[k]; },
    };
    return { db, st, pushes, push: async (...a) => { pushes.push(a); return true; } };
};
const trash = (by, n, at = NOW - 60000) => Object.fromEntries(Array.from({ length: n }, (_, i) => ['t' + by + i, { by, at, p: 'news/' + i }]));
{
    const f = mk({ trash: trash('m1', 15), mods: { m1: { on: true }, m2: { on: true } }, 'pub/m1/n': 'أحمد', 'cheatWatch/cfg': { to: { boss: true } } });
    const r = await modWatch(f.db, { now: NOW, push: f.push });
    t('15 removals switch the moderator off', f.st['mods/m1/on'] === false, r);
    t('the log says so', Object.keys(f.st).some((k) => k.startsWith('auditLog/') && f.st[k].k === 'modAutoOff'));
    t('the admin is told, by name', f.pushes.length === 1 && f.pushes[0][0][0] === 'boss' && f.pushes[0][2].includes('أحمد'));
    t('the others are left alone', !('mods/m2/on' in f.st));
}
{
    const f = mk({ trash: trash('m1', 14), mods: { m1: { on: true } } });
    await modWatch(f.db, { now: NOW, push: f.push });
    t('14 is fine', !('mods/m1/on' in f.st));
}
{
    const log = Object.fromEntries(Array.from({ length: 8 }, (_, i) => ['l' + i, { at: NOW - 1000, by: { t: 'mod', u: 'm1' }, k: 'ban' }]));
    const f = mk({ trash: trash('m1', 7), auditLog: log, mods: { m1: { on: true } } });
    await modWatch(f.db, { now: NOW, push: f.push });
    t('removals and bans add up', f.st['mods/m1/on'] === false);
}
{
    const f = mk({ trash: trash('m1', 30, NOW - MOD_WINDOW - 1000), mods: { m1: { on: true } } });
    await modWatch(f.db, { now: NOW, push: f.push });
    t('older than ten minutes does not count', !('mods/m1/on' in f.st));
}
{
    const f = mk({ trash: trash('m1', 30), mods: { m1: { on: false } } });
    const r = await modWatch(f.db, { now: NOW, push: f.push });
    t('already off: nothing again', !r.off.length && !f.pushes.length);
}
{
    const f = mk({ trash: trash('m1', 5), mods: { m1: { on: true } }, 'siteConfig/modAutoOff': 5 });
    await modWatch(f.db, { now: NOW, push: f.push });
    t('the admin\'s own limit', f.st['mods/m1/on'] === false);
}
{
    const f = mk({ trash: trash('m1', 500), mods: { m1: { on: true } }, 'siteConfig/modAutoOff': 0 });
    await modWatch(f.db, { now: NOW, push: f.push });
    t('0 switches the watch off', !('mods/m1/on' in f.st));
}
{
    const f = mk({ trash: trash('adm', 40), mods: {} });
    await modWatch(f.db, { now: NOW, push: f.push });
    t('not a moderator (the admin): nothing', Object.keys(f.st).filter((k) => k.startsWith('mods/')).length === 0);
}
{
    const f = mk({ trash: trash('m1', 20), mods: { m1: { on: true } } });
    const r = await modWatch(f.db, { now: NOW, push: f.push });
    t('no phones listed: still switched off, nothing sent', f.st['mods/m1/on'] === false && !f.pushes.length && r.sent === false);
}
{
    const f = mk({ trash: { old1: { by: 'm1', at: NOW - 8 * 86400000, p: 'news/1' }, new1: { by: 'm1', at: NOW - 3 * 86400000, p: 'news/2' } }, mods: {} });
    const r = await modWatch(f.db, { now: NOW, push: f.push });
    t('lines older than 7 days leave the bin', f.st['trash/old1'] === null && !('trash/new1' in f.st) && r.dropped === 1, r);
}
{
    const T = NOW - 8 * 86400000, f = mk({ trash: { a: { by: 'm1', at: T, p: 'vent/v1' }, b: { by: 'm1', at: T, p: 'vent/v2' }, c: { by: 'm1', at: T, p: 'news/1' } }, 'vent/v2': { tx: 'x' } });
    await modWatch(f.db, { now: NOW, push: f.push });
    t('after 7 days the writer of a deleted vent goes with its line', f.st['trash/a'] === null && f.st['ventOwners/v1'] === null && f.st['ventReplyOwners/v1'] === null);
    t('a vent that was put back keeps its writer', f.st['trash/b'] === null && !('ventOwners/v2' in f.st));
}
console.log('passed', ok, 'failed', bad);
process.exit(bad ? 1 : 0);
