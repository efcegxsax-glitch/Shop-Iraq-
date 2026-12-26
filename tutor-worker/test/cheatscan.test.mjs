import { test } from 'node:test';
import assert from 'node:assert/strict';
import { cheatScan } from '../src/cheatscan.js';

const NOW = Date.UTC(2026, 11, 26, 12);
const fake = (data) => {
    const asked = [], wrote = [];
    return {
        asked, wrote,
        get: async (path, q = '') => { asked.push(path + q); return data[path] ?? null; },
        update: async (u) => { wrote.push(u); },
    };
};

test('a student who added ranking minutes lately is scanned, even with no live timer', async () => {
    const db = fake({
        focusLive: { live1: { until: NOW + 60000 } },
        leaderboard: { script1: { wt: NOW - 5 * 60000, wm: {} } },
        'studyLog/script1': { a: { k: 'room', s: NOW - 20 * 3600000, e: NOW - 60000, m: 1150, p: 0 } },
    });
    await cheatScan(db, { now: NOW, push: async () => true });
    assert.ok(db.asked.some((q) => q.startsWith('leaderboard&orderBy="wt"&startAt=' + (NOW - 40 * 60000))));
    const u = db.wrote[0];
    assert.ok('cheatWatch/scan/script1' in u, 'the one who wrote minutes is scanned');
    assert.ok('cheatWatch/scan/live1' in u, 'the live one still is');
    assert.ok(u['cheatScore/script1'] && u['cheatScore/script1'].s > 0);
});

test('the ranking query failing does not stop the scan', async () => {
    const db = fake({ focusLive: { live1: { until: NOW + 60000 } } });
    db.get = (orig => async (p, q = '') => { if (p === 'leaderboard') throw new Error('db_400'); return orig(p, q); })(db.get);
    const r = await cheatScan(db, { now: NOW, push: async () => true });
    assert.equal(r.n, 1);
});
