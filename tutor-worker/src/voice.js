// المكالمة الصوتية: the student talks with the 3D teacher by voice (Gemini Live).
// The app never holds the Gemini key: for each call this Worker makes a one-use token that is locked to the model, the
// voice and the teacher's instructions, so the app can only talk, not change who it talks to. The minutes are counted
// here, per student and day, in voiceUse/{uid}/{day}/{callId} = { g: seconds granted, u: seconds used (once ended) }.
// Settings from the panel: siteConfig/voice = { on, min (minutes a day), voice, model }.

export const VOICE_DEFAULTS = { on: true, min: 10, voice: 'Aoede', model: '' };
const MAX_CALL_SEC = 10 * 60;          // one call is at most 10 minutes (a new call can follow)
const MIN_CALL_SEC = 20;               // less than this left: no new call
const VOICES = ['Aoede', 'Kore', 'Leda', 'Zephyr', 'Puck', 'Charon', 'Fenrir', 'Orus'];

export function voiceConfig(raw) {
    const c = raw && typeof raw === 'object' ? raw : {};
    const min = Number(c.min);
    return {
        on: c.on !== false,
        min: Number.isFinite(min) && min >= 0 ? Math.min(240, Math.floor(min)) : VOICE_DEFAULTS.min,
        voice: VOICES.includes(c.voice) ? c.voice : VOICE_DEFAULTS.voice,
        model: typeof c.model === 'string' && /^[a-z0-9.\-]{3,80}$/.test(c.model.replace(/^models\//, '')) ? c.model.replace(/^models\//, '') : '',
    };
}

// Baghdad's day, as 2026-12-25
export const dayKey = (now) => new Date(now + 3 * 3600000).toISOString().slice(0, 10);

// seconds used today: an ended call counts what it used, an open one all it was given
export function usedToday(calls) {
    let s = 0;
    for (const v of Object.values(calls || {})) {
        if (!v || typeof v !== 'object') continue;
        const g = Math.max(0, Number(v.g) || 0);
        s += Number.isFinite(Number(v.u)) ? Math.min(g, Math.max(0, Number(v.u))) : g;
    }
    return s;
}

// The Live model to use: the panel's, or the best one this key can open (native audio first), asked once per Worker.
let modelCache = null;
export function pickModel(models) {
    const live = (models || []).filter((m) => m && Array.isArray(m.supportedActions || m.supportedGenerationMethods)
        && (m.supportedActions || m.supportedGenerationMethods).includes('bidiGenerateContent'))
        .map((m) => String(m.name || '').replace(/^models\//, '')).filter(Boolean);
    const score = (n) => (/native-audio/.test(n) ? 4 : 0) + (/flash/.test(n) ? 2 : 0) + (/preview|exp/.test(n) ? 0 : 1) - (/lite/.test(n) ? 1 : 0);
    live.sort((a, b) => score(b) - score(a) || b.localeCompare(a));
    return live[0] || '';
}
export async function liveModel(env, cfg, fetchFn = fetch) {
    if (cfg.model) return cfg.model;
    if (env.GEMINI_LIVE_MODEL) return String(env.GEMINI_LIVE_MODEL);
    if (modelCache && modelCache.at > Date.now() - 6 * 3600000) return modelCache.name;
    const base = String(env.GEMINI_BASE_URL || 'https://generativelanguage.googleapis.com').replace(/\/$/, '');
    const all = [];
    let page = '';
    for (let i = 0; i < 5; i++) {
        const r = await fetchFn(base + '/v1beta/models?pageSize=200' + (page ? '&pageToken=' + encodeURIComponent(page) : ''), { headers: { 'x-goog-api-key': env.GEMINI_API_KEY } });
        if (!r.ok) break;
        const j = await r.json().catch(() => ({}));
        all.push(...(j.models || []));
        page = j.nextPageToken || '';
        if (!page) break;
    }
    const name = pickModel(all);
    if (name) modelCache = { name, at: Date.now() };
    return name;
}

const clean = (v, n) => (typeof v === 'string' ? v.replace(/[\u0000-\u001f<>{}]/g, ' ').trim().slice(0, n) : '');

// What the teacher is told. The student's own words never go in here, only short facts the app knows.
export function voiceSystem({ name, grade, sub, teacher }) {
    const who = clean(teacher, 30) || 'ست نور';
    return `أنتِ "${who}"، مدرّسة عراقية شابة بتطبيق أكـادمي، وهسه بمكالمة صوتية ويا طالب. الطالب يسمع صوتج بس، فحجيج لازم يكون طبيعي مثل التلفون.
- احجي باللهجة العراقية البغدادية دائماً، مو فصحى ومو خليجي ومو مصري: شلونك، شكو ماكو، هسه، شنو، ليش، كلش، زين، عيني، حبيبي، يمعود، خوش، ماكو مشكلة، يلا، أكو، چا، اشلون، وين، شگد. حتى المصطلحات العلمية اشرحيها بالعراقي، وقوليها مثل ما بالمنهج العراقي.
- جملج قصيرة وواضحة، جملتين أو ثلاث بالمرة، وبعدين اسكتي واسمعي. لا تحاضرين. اسألي سؤال صغير حتى يشارك.
- اشرحي خطوة خطوة، وتأكدي إنه فهم قبل لا تكملين. إذا غلط، صححي بلطف وشجعيه.
- انتِ ودودة ومرحة شوية، تمدحين تعبه، وتحمسينه يدرس. إذا تعبان أو متضايق، اسمعيه وطمنيه، وإذا الموضوع خطير (يأذي نفسه مثلاً) گوليله يحجي ويا أهله أو شخص يثق بيه فوراً.
- ابقي بالدراسة والتشجيع وترتيب الوقت. إذا طلب شي ما يناسب، ارفضي بلطف ورجعيه للدراسة. لا تطلبين معلومات شخصية.
- لا تگولين إنج ذكاء اصطناعي إلا إذا سألج، وإذا سألج گوليله بصراحة إنج مساعدة ذكية بالتطبيق.
- إذا ما سمعتي زين، گولي "عيد عيني، ما سمعتك زين".
معلومات الطالب من التطبيق: الاسم: ${clean(name, 40) || 'غير معروف'}، الصف: ${clean(grade, 30) || 'السادس الإعدادي'}، المادة اللي يدرسها هسه: ${clean(sub, 40) || 'ما محددة'}.
ابدي المكالمة إنتِ: سلّمي عليه باسمه بجملة قصيرة واسأليه شنو يحب تدرسون اليوم.`;
}

// voicestart: -> { token, model, sec, id, left } or { error }
export async function voiceStart({ db, env, uid, body, now, makeToken, fetchFn = fetch }) {
    if (!env.GEMINI_API_KEY) return { status: 503, error: 'no_key' };
    const cfg = voiceConfig(await db.get('siteConfig/voice').catch(() => null));
    if (!cfg.on) return { status: 403, error: 'off' };
    const day = dayKey(now);
    const calls = (await db.get('voiceUse/' + uid + '/' + day)) || {};
    const left = cfg.min * 60 - usedToday(calls);
    if (left < MIN_CALL_SEC) return { status: 429, error: 'limit', left: Math.max(0, left) };
    const sec = Math.min(MAX_CALL_SEC, left);
    const model = await liveModel(env, cfg, fetchFn);
    if (!model) return { status: 503, error: 'no_model' };
    // only the two short facts, not the whole account
    const [fullName, grade] = await Promise.all(['fullName', 'grade'].map((k) => db.get('users/' + uid + '/' + k).catch(() => null)));
    const system = voiceSystem({ name: fullName, grade, sub: body.sub, teacher: body.teacher });
    const token = await makeToken({ model, voice: cfg.voice, system, sec, now });
    if (!token) return { status: 503, error: 'token' };
    const id = 'c' + now.toString(36) + Math.random().toString(36).slice(2, 6);
    await db.put('voiceUse/' + uid + '/' + day + '/' + id, { g: sec, t: now });
    return { status: 200, token, model, sec, id, left: left - sec, voice: cfg.voice };
}

// voiceend: the call is over; it used `used` seconds of what it was given (never more)
export async function voiceEnd({ db, uid, body, now }) {
    const id = String(body.id || '');
    if (!/^c[a-z0-9]{6,20}$/.test(id)) return { status: 400, error: 'bad_id' };
    // the call may have started before midnight
    for (const day of [dayKey(now), dayKey(now - 86400000)]) {
        const path = 'voiceUse/' + uid + '/' + day + '/' + id;
        const v = await db.get(path);
        if (!v) continue;
        if (Number.isFinite(Number(v.u))) return { status: 200, ok: true };
        const used = Math.max(0, Math.min(Number(v.g) || 0, Math.round(Number(body.used) || 0)));
        await db.put(path + '/u', used);
        return { status: 200, ok: true, used };
    }
    return { status: 404, error: 'no_call' };
}

// voiceleft: how many seconds are left today, and whether it is on (for the button)
export async function voiceLeft({ db, uid, now }) {
    const cfg = voiceConfig(await db.get('siteConfig/voice').catch(() => null));
    const calls = (await db.get('voiceUse/' + uid + '/' + dayKey(now))) || {};
    return { status: 200, on: cfg.on, left: Math.max(0, cfg.min * 60 - usedToday(calls)), min: cfg.min };
}

// The one-use token, locked to this call (Gemini's ephemeral tokens, v1alpha).
export function geminiTokenMaker(GoogleGenAI, Modality, env) {
    return async ({ model, voice, system, sec, now }) => {
        const ai = new GoogleGenAI({ apiKey: env.GEMINI_API_KEY, httpOptions: { apiVersion: 'v1alpha', ...(env.GEMINI_BASE_URL ? { baseUrl: env.GEMINI_BASE_URL } : {}) } });
        const t = await ai.authTokens.create({
            config: {
                uses: 1,
                expireTime: new Date(now + (sec + 120) * 1000).toISOString(),
                newSessionExpireTime: new Date(now + 60 * 1000).toISOString(),
                liveConnectConstraints: {
                    model,
                    config: {
                        responseModalities: [Modality.AUDIO],
                        speechConfig: { voiceConfig: { prebuiltVoiceConfig: { voiceName: voice } } },
                        systemInstruction: { parts: [{ text: system }] },
                        inputAudioTranscription: {},
                        outputAudioTranscription: {},
                    },
                },
                httpOptions: { apiVersion: 'v1alpha' },
            },
        });
        return t && t.name ? String(t.name) : null;
    };
}
