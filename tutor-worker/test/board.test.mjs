import { test } from 'node:test';
import assert from 'node:assert/strict';
import { cleanBoard, boardDay, boardLimit, takeBoard, boardLeft, boardPrompt } from '../src/board.js';

const kv = () => { const m = new Map(); return { m, get: async (k) => (m.has(k) ? m.get(k) : null), put: async (k, v) => { m.set(k, v); } }; };

test('a good board passes, cut to size', () => {
    const b = cleanBoard({ title: 'حمض الخليك', steps: [
        { say: 'نبدي', items: [{ k: 'title', t: 'سمِّ المركب' }, { k: 'eq', t: 'CH3COOH', c: 'ink' }] },
        { say: 'نرسم', items: [{ k: 'grid', grid: ['  H O', '  | "', 'H-C-C-O-H', '  |', '  H', '', ''] }, { k: 'text', t: 'مجموعة الكاربوكسيل', c: 'red', arrow: true }] },
        { say: 'الجواب', items: [{ k: 'box', t: 'حمض الإيثانويك', circle: true }, { k: 'table', rows: [['النوع', 'الصيغة'], ['حامض', 'R-COOH', 'زايد', 'زايد', 'زايد']] }] },
    ] });
    assert.equal(b.steps.length, 3);
    assert.deepEqual(b.steps[1].items[0].grid, ['  H O', '  | "', 'H-C-C-O-H', '  |', '  H']);
    assert.equal(b.steps[1].items[1].arrow, true);
    assert.deepEqual(b.steps[2].items[1].rows, [['النوع', 'الصيغة', '', ''], ['حامض', 'R-COOH', 'زايد', 'زايد']]);
    assert.equal(b.steps[2].items[0].circle, true);
});

test('bad items go, a title lower down becomes text, nothing drawable is no board', () => {
    const b = cleanBoard({ steps: [
        { say: 'x', items: [{ k: 'video', t: 'no' }, { k: 'text' }, { k: 'grid', grid: ['---', '| |'] }, { k: 'text', t: 'ok', c: 'purple' }] },
        { say: 'y', items: [{ k: 'title', t: 'second title' }] },
    ] });
    assert.equal(b.title, 'شرح على السبورة');
    assert.deepEqual(b.steps[0].items, [{ k: 'text', t: 'ok' }]);
    assert.equal(b.steps[1].items[0].k, 'text');
    assert.equal(cleanBoard({ steps: [{ say: 'only words', items: [] }] }), null);
    assert.equal(cleanBoard(null), null);
    assert.equal(cleanBoard({ steps: Array(20).fill({ say: 'a', items: [{ k: 'text', t: 'b' }] }) }).steps.length, 8);
});

test('the day is Baghdad\'s and the limits come from the panel', () => {
    assert.equal(boardDay(Date.UTC(2026, 11, 28, 22)), 20261229);
    assert.equal(boardLimit(null, false), 5);
    assert.equal(boardLimit(null, true), 20);
    assert.equal(boardLimit({ board: { free: 2, prem: 50 } }, false), 2);
    assert.equal(boardLimit({ board: { free: 2, prem: 50 } }, true), 50);
    assert.equal(boardLimit({ board: { free: -1, prem: 'x' } }, true), 20);
    assert.equal(boardLimit({ board: { free: 0 } }, false), 0);
});

test('the allowance counts, stops and gives a use back', async () => {
    const k = kv(), now = Date.UTC(2026, 11, 28, 9);
    const a = await takeBoard(k, 'u1', 2, now); assert.deepEqual([a.ok, a.left], [true, 1]);
    const b = await takeBoard(k, 'u1', 2, now); assert.deepEqual([b.ok, b.left], [true, 0]);
    assert.equal((await takeBoard(k, 'u1', 2, now)).ok, false);
    await b.undo(); assert.equal(await boardLeft(k, 'u1', 2, now), 1);
    assert.equal((await takeBoard(k, 'u2', 2, now)).ok, true);
    assert.equal((await takeBoard(k, 'u1', 2, now + 86400000)).left, 1);
});

test('the prompt', () => {
    assert.match(boardPrompt('سمِّ المركب', 'الكيمياء'), /المادة: الكيمياء/);
    assert.match(boardPrompt('', ''), /بالصورة/);
});
