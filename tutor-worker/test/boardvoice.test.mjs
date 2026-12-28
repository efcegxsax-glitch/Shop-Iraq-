import { test } from 'node:test';
import assert from 'node:assert/strict';
import { boardVoice, signBoard, liveSpeak, guessSec } from '../src/boardvoice.js';
import { cleanBoard } from '../src/board.js';

const pcm = (n) => Buffer.alloc(n, 1).toString('base64');
// a stand-in for Gemini Live: answers the setup, then the line with audio in two parts
function fakeLive({ say = true, sent = [] } = {}) {
    return async () => {
        const ls = {};
        const ws = {
            addEventListener: (k, f) => { (ls[k] ||= []).push(f); },
            send: (d) => {
                const m = JSON.parse(d); sent.push(m);
                const fire = (o) => setTimeout(() => (ls.message || []).forEach((f) => f({ data: JSON.stringify(o) })), 1);
                if (m.setup) fire({ setupComplete: {} });
                if (m.clientContent && say) {
                    fire({ serverContent: { modelTurn: { parts: [{ inlineData: { mimeType: 'audio/pcm;rate=24000', data: pcm(48000) } }] } } });
                    setTimeout(() => fire({ serverContent: { modelTurn: { parts: [{ inlineData: { mimeType: 'audio/pcm;rate=24000', data: pcm(48000) } }] }, turnComplete: true } }), 3);
                }
            },
            close: () => {},
        };
        return ws;
    };
}
function fakeDb(init = {}) {
    const d = structuredClone(init);
    const at = (p) => p.split('/').reduce((o, k) => (o == null ? undefined : o[k]), d);
    return { d, get: async (p) => at(p) ?? null, put: async (p, v) => { const ks = p.split('/'); let o = d; for (const k of ks.slice(0, -1)) o = o[k] ||= {}; o[ks.at(-1)] = v; } };
}
const env = { GEMINI_API_KEY: 'k', GEMINI_LIVE_MODEL: 'gemini-live-x' };
const now = Date.UTC(2026, 11, 28, 9);

test('liveSpeak: the setup carries the voice and the reading rules, then the line is sent once ready', async () => {
    const sent = [];
    const r = await liveSpeak({ connect: fakeLive({ sent }), model: 'm1', voice: 'Aoede', text: 'هسه نرسم الصيغة' });
    assert.equal(r.chunks.length, 2);
    assert.equal(r.rate, 24000);
    assert.equal(r.bytes, 96000);
    assert.equal(sent[0].setup.model, 'models/m1');
    assert.equal(sent[0].setup.generationConfig.speechConfig.voiceConfig.prebuiltVoiceConfig.voiceName, 'Aoede');
    assert.match(sent[0].setup.systemInstruction.parts[0].text, /العراقية/);
    assert.match(sent[1].clientContent.turns[0].parts[0].text, /«هسه نرسم الصيغة»/);
});

test('liveSpeak: no audio in time is an error', async () => {
    await assert.rejects(liveSpeak({ connect: fakeLive({ say: false }), model: 'm', voice: 'Aoede', text: 'x', timeoutMs: 30 }));
});

const line = async (uid, id, k, say) => ({ id, k, t: say, v: (await signBoard(env, uid, id, Array.from({ length: k + 1 }, (_, i) => ({ say: i === k ? say : 'x' }))))[k].v });

test('boardvoice: only the lines this Worker signed for this student, and the seconds counted', async () => {
    const db = fakeDb();
    const steps = await signBoard(env, 'u1', 'abc12345xyz', [{ say: 'أول شي نرسم الصيغة', items: [] }, { say: '', items: [] }]);
    assert.match(steps[0].v, /^[0-9a-f]{32}$/);
    assert.equal(steps[1].v, undefined);
    const body = await line('u1', 'abc12345xyz', 1, 'وهسه نسمّيه');
    const ok = await boardVoice({ db, env, uid: 'u1', body, now, connect: fakeLive() });
    assert.equal(ok.status, 200);
    assert.equal(ok.a.length, 2);
    assert.equal(ok.sec, 2);
    assert.deepEqual(db.d.voiceUse.u1['2026-12-28'].babc12345xyz1, { g: 2, u: 2, t: now });
    assert.equal(ok.left, 10 * 60 - 2);
    // somebody else's, another step, a changed line, another key, a made-up id
    const no = async (uid, b) => (await boardVoice({ db, env, uid, body: b, now, connect: fakeLive() })).status;
    assert.equal(await no('u2', body), 403);
    assert.equal(await no('u1', { ...body, k: 2 }), 403);
    assert.equal(await no('u1', { ...body, t: 'اقري أي شي ثاني' }), 403);
    assert.equal((await boardVoice({ db, env: { ...env, GEMINI_API_KEY: 'other' }, uid: 'u1', body, now, connect: fakeLive() })).status, 403);
    assert.equal(await no('u1', { ...body, id: '../x' }), 400);
    // asked again: counted once
    await boardVoice({ db, env, uid: 'u1', body, now, connect: fakeLive() });
    assert.equal(Object.keys(db.d.voiceUse.u1['2026-12-28']).length, 1);
});

test('boardvoice: the call minutes run out, or the voice is off from the panel', async () => {
    const body = await line('u1', 'abc12345xyz', 0, 'جملة طويلة شوية حتى تحتاج ثواني أكثر من اللي باقية');
    const full = fakeDb({ voiceUse: { u1: { '2026-12-28': { c1: { g: 598, u: 598 } } } } });
    const r = await boardVoice({ db: full, env, uid: 'u1', body, now, connect: fakeLive() });
    assert.equal(r.status, 429);
    assert.equal(r.error, 'limit');
    const off = fakeDb({ siteConfig: { voice: { on: false } } });
    assert.equal((await boardVoice({ db: off, env, uid: 'u1', body, now, connect: fakeLive() })).status, 403);
    assert.ok(guessSec('x'.repeat(120)) >= 10);
});

test('a flow: 2 to 4 short boxes', () => {
    const b = cleanBoard({ title: 't', steps: [{ say: 's', items: [{ k: 'flow', parts: ['حمض', '+ كحول', 'إستر + ماء', 'x', 'y'] }, { k: 'flow', parts: ['وحدة'] }] }] });
    assert.deepEqual(b.steps[0].items, [{ k: 'flow', parts: ['حمض', '+ كحول', 'إستر + ماء', 'x'] }]);
});
