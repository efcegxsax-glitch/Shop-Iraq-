// The board's voice: each step's line read aloud by Gemini Live (the same voice as المكالمة الصوتية), from here, so the
// app never holds the key. Only lines this Worker wrote for this student's board can be read: each step of a board
// comes with a signature of (student, board id, step, line), made with a key derived from the Worker's own secret, and
// the app sends it back with the line. Nothing is stored for it. The seconds of audio count from the day's call minutes
// (voiceUse/{uid}/{day}/b<id><step>, like a call that is over), so the board can't be used as a free voice.

import { voiceConfig, dayKey, usedToday, liveModel } from './voice.js';

export const BV_SYSTEM = `أنتِ "أكاديمي"، مدرّسة عراقية تشرح على السبورة بتطبيق أكـادمي. شغلتج بس تقرين بصوتج الجملة اللي توصلج بين « و»، باللهجة العراقية البغدادية، بنبرة مدرّسة ودودة وواضحة ومو سريعة.
- اقري نفس الكلمات بالضبط. لا تزيدين ولا تنقصين، لا تسلّمين، لا تردين على الجملة، لا تسألين، ولا تعلّقين.
- الرموز والمعادلات اقريها كلام مسموع مثل المدرّس: "إف يساوي إم في إيه"، والأرقام بالعربي.
- المصطلحات العلمية قوليها مثل ما بالمنهج العراقي.`;

const ID = /^[a-z0-9]{8,24}$/;
export const newBoardId = () => (Date.now().toString(36) + Math.random().toString(36).slice(2, 10)).slice(0, 18);

// the signature of one line: HMAC-SHA-256, the first 16 bytes in hex
async function lineKey(env) {
    const raw = await crypto.subtle.digest('SHA-256', new TextEncoder().encode('akadmy-board-voice:' + String(env.GEMINI_API_KEY || '')));
    return crypto.subtle.importKey('raw', raw, { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
}
export async function signLine(env, uid, id, k, text) {
    const sig = await crypto.subtle.sign('HMAC', await lineKey(env), new TextEncoder().encode([uid, id, k, text].join('\u0001')));
    return [...new Uint8Array(sig).slice(0, 16)].map((b) => b.toString(16).padStart(2, '0')).join('');
}
// a board's steps with their signatures (v), for the app
export async function signBoard(env, uid, id, steps) {
    return Promise.all((steps || []).map(async (st, k) => (st.say ? { ...st, v: await signLine(env, uid, id, k, st.say) } : st)));
}

// a rough length for a line before it is read: Arabic speech is about 13 letters a second
export const guessSec = (text) => Math.max(2, Math.ceil(String(text || '').length / 12) + 1);

// One line through Gemini Live: -> { chunks: [base64 pcm], rate, bytes }. `connect` opens the socket (a seam for tests).
export function liveSpeak({ connect, model, voice, text, timeoutMs = 25000 }) {
    return new Promise((resolve, reject) => {
        let ws, done = false;
        const chunks = [];
        let rate = 24000, bytes = 0;
        const end = (err) => {
            if (done) return;
            done = true;
            clearTimeout(timer);
            try { ws && ws.close(1000, 'done'); } catch { /* closed already */ }
            if (err && !chunks.length) reject(err); else resolve({ chunks, rate, bytes });
        };
        const timer = setTimeout(() => end(new Error('timeout')), timeoutMs);
        const onMsg = async (ev) => {
            let d = ev && ev.data;
            try {
                if (typeof d !== 'string') d = new TextDecoder().decode(d instanceof ArrayBuffer ? d : d && d.arrayBuffer ? await d.arrayBuffer() : d);
            } catch { return; }
            let m;
            try { m = JSON.parse(d); } catch { return; }
            if (m.setupComplete) {
                ws.send(JSON.stringify({ clientContent: { turns: [{ role: 'user', parts: [{ text: 'اقري: «' + text + '»' }] }], turnComplete: true } }));
                return;
            }
            const sc = m.serverContent;
            if (sc) {
                for (const p of (sc.modelTurn && sc.modelTurn.parts) || []) {
                    const a = p && p.inlineData;
                    if (!a || typeof a.data !== 'string' || !/^audio\/pcm/.test(a.mimeType || '')) continue;
                    const r = /rate=(\d+)/.exec(a.mimeType);
                    if (r) rate = Number(r[1]);
                    chunks.push(a.data);
                    bytes += Math.floor(a.data.length * 3 / 4) - (a.data.endsWith('==') ? 2 : a.data.endsWith('=') ? 1 : 0);
                }
                if (sc.turnComplete) end();
            }
            if (m.goAway) end(new Error('away'));
        };
        Promise.resolve().then(connect).then((sock) => {
            ws = sock;
            if (!ws) throw new Error('no_socket');
            ws.addEventListener('message', onMsg);
            ws.addEventListener('close', () => end(new Error('closed')));
            ws.addEventListener('error', () => end(new Error('socket')));
            ws.send(JSON.stringify({
                setup: {
                    model: 'models/' + model,
                    generationConfig: { responseModalities: ['AUDIO'], speechConfig: { voiceConfig: { prebuiltVoiceConfig: { voiceName: voice } } } },
                    systemInstruction: { parts: [{ text: BV_SYSTEM }] },
                },
            }));
        }).catch((e) => end(e || new Error('connect')));
    });
}

// The Worker's own socket to Gemini Live.
export function geminiConnect(env, fetchFn = fetch) {
    return async () => {
        const base = String(env.GEMINI_BASE_URL || 'https://generativelanguage.googleapis.com').replace(/\/$/, '');
        const r = await fetchFn(base + '/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent?key=' + encodeURIComponent(env.GEMINI_API_KEY), { headers: { Upgrade: 'websocket' } });
        const ws = r && r.webSocket;
        if (!ws) throw new Error('ws_' + (r && r.status));
        ws.accept();
        return ws;
    };
}

// boardvoice: { id, k, t: the line, v: its signature } -> { a: [base64 pcm 16-bit mono], rate, sec, left } or { error }
export async function boardVoice({ db, env, uid, body, now, connect, fetchFn = fetch }) {
    if (!env.GEMINI_API_KEY) return { status: 503, error: 'no_key' };
    const id = String(body.id || ''), k = Number(body.k), text = typeof body.t === 'string' ? body.t : '';
    if (!ID.test(id) || !Number.isInteger(k) || k < 0 || k > 7 || !text || text.length > 320 || typeof body.v !== 'string') return { status: 400, error: 'bad' };
    if (body.v !== await signLine(env, uid, id, k, text)) return { status: 403, error: 'not_yours' };
    const cfg = voiceConfig(await db.get('siteConfig/voice').catch(() => null));
    if (!cfg.on) return { status: 403, error: 'off' };
    const day = dayKey(now), key = 'b' + id + k;
    const calls = (await db.get('voiceUse/' + uid + '/' + day)) || {};
    const mine = calls[key];
    const left = cfg.min * 60 - usedToday(calls) + (mine ? usedToday({ x: mine }) : 0);
    if (left < guessSec(text)) return { status: 429, error: 'limit', left: Math.max(0, left) };
    const model = await liveModel(env, cfg, fetchFn);
    if (!model) return { status: 503, error: 'no_model' };
    const r = await liveSpeak({ connect, model, voice: cfg.voice, text });
    if (!r.chunks.length) return { status: 502, error: 'no_audio' };
    const sec = Math.max(1, Math.ceil(r.bytes / (r.rate * 2)));
    await db.put('voiceUse/' + uid + '/' + day + '/' + key, { g: sec, u: sec, t: now });
    return { status: 200, a: r.chunks, rate: r.rate, sec, left: Math.max(0, left - sec) };
}
