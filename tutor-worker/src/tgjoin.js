// Only members of the admin's Telegram channel may ask for a free giveaway (the مبادرات tab).
// The bot (TG_BOT_TOKEN, an admin of the channel TG_CHANNEL) is the only thing that can tell who is in the channel:
//   1. the app asks for a one-time code (mode tglink) and opens t.me/<bot>?start=<code>;
//   2. the student presses Start; Telegram sends that message here (POST /tg/hook, checked by its secret header);
//   3. the code names the app account; the bot asks Telegram whether that Telegram account is in the channel and
//      writes tgMember/{uid} = { id, u, n, ok, at }, then answers the student in the chat.
// Later checks (mode tgcheck) ask Telegram again for the saved Telegram account, without leaving the app.
// The database rules accept a request only while tgMember/{uid} says ok and was checked in the last 30 minutes.
// One Telegram account can stand for one app account only (tgUsers/{telegram id} = uid).

// the bot's token: the TG_BOT_TOKEN secret, or the one the admin pasted in the panel (tgBotKey, read only by the
// admin and this Worker's service account), kept here for 5 minutes
export const TOKEN_RE = /^\d{5,15}:[A-Za-z0-9_-]{30,60}$/;
let tokCache = { v: '', at: 0 };
export async function botToken(env, db, now = Date.now()) {
    if (env.TG_BOT_TOKEN) return env.TG_BOT_TOKEN;
    if (tokCache.at > now - 300000) return tokCache.v;
    let v = '';
    try { v = db && db.ok !== false ? String((await db.get('tgBotKey')) || '') : ''; } catch { v = ''; }
    tokCache = { v: TOKEN_RE.test(v) ? v : '', at: now };
    return tokCache.v;
}
export const forgetToken = () => { tokCache = { v: '', at: 0 }; };

export const CODE_RE = /^[A-Za-z0-9]{16,40}$/;
const CODE_LIFE = 30 * 60000;
// a positive answer from Telegram is trusted for this long (fewer calls to Telegram when many students ask at once). Kept short: the app trusts a yes for 20 more minutes and the database rules want a check from the last 30.
const OK_FOR = 5 * 60000;

export async function hookSecret(token) {
    const d = await crypto.subtle.digest('SHA-256', new TextEncoder().encode('tg-hook:' + String(token || '')));
    return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, '0')).join('').slice(0, 48);
}

export function newCode() {
    const abc = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789', b = crypto.getRandomValues(new Uint8Array(20));
    return [...b].map((x) => abc[x % abc.length]).join('');
}

// '@name', 'name', 't.me/name', 'https://t.me/name' -> '@name' ('' when it is not a public name)
export function chanOf(v) {
    const s = String(v || '').trim().replace(/^(https?:\/\/)?(t\.me|telegram\.me)\//i, '').replace(/^@/, '').split(/[/?#]/)[0];
    return /^[A-Za-z][A-Za-z0-9_]{3,31}$/.test(s) ? '@' + s : '';
}

// a member is someone who is in the channel now (a restricted member who is still in counts)
export const isMember = (m) => !!m && (['creator', 'administrator', 'member'].includes(m.status) || (m.status === 'restricted' && m.is_member === true));

// Telegram's API. A call that takes too long is stopped (8 s); "too many requests" (429) and a server error are tried
// once more (after the wait Telegram asks for, at most 3 s), so a busy moment does not tell a member "no".
export function tgApi(env, fetchFn = fetch, sleep = (ms) => new Promise((r) => setTimeout(r, ms))) {
    const base = String(env.TG_API_BASE || 'https://api.telegram.org').replace(/\/$/, '') + '/bot' + env.TG_BOT_TOKEN + '/';
    const once = async (method, params) => {
        const ac = typeof AbortController === 'function' ? new AbortController() : null;
        const t = ac ? setTimeout(() => ac.abort(), 8000) : 0;
        try {
            const r = await fetchFn(base + method, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(params || {}), ...(ac ? { signal: ac.signal } : {}) });
            const j = await r.json().catch(() => ({}));
            return { r, j };
        } finally { if (t) clearTimeout(t); }
    };
    return async (method, params) => {
        let res;
        try { res = await once(method, params); } catch (e) { res = { r: { status: 599 }, j: {} }; }
        const again = res.j.error_code === 429 || (!res.j.ok && res.r.status >= 500);
        if (again) {
            await sleep(Math.min(3000, ((res.j.parameters && Number(res.j.parameters.retry_after)) || 1) * 1000));
            try { res = await once(method, params); } catch (e) { res = { r: { status: 599 }, j: {} }; }
        }
        const { r, j } = res;
        if (!j.ok) { const e = new Error('tg_' + method + '_' + (j.error_code || r.status)); e.desc = String(j.description || '').slice(0, 200); throw e; }
        return j.result;
    };
}

// is this Telegram account in the channel? -> true / false (throws when Telegram cannot say)
export async function inChannel(api, channel, tgId) {
    try { return isMember(await api('getChatMember', { chat_id: channel, user_id: tgId })); }
    catch (e) { if (/_400$/.test(e.message) && /user not found|participant_id_invalid|member not found/i.test(e.desc || '')) return false; throw e; }
}

const say = (api, chat, text, buttons) => api('sendMessage', { chat_id: chat, text, ...(buttons && buttons.length ? { reply_markup: { inline_keyboard: buttons.map((b) => [b]) } } : {}) }).catch(() => null);

const nameOf = (from) => String([from.first_name, from.last_name].filter(Boolean).join(' ')).slice(0, 60);
// the "back to the app" button: a page on this Worker that opens the Android app, the installed web app or the site (src/index.js /tgback)
// ipwa = the web app added to an iPhone's home screen: nothing can open it from Telegram, so no button (the student goes back to it)
const backBtn = (backUrl, via) => (backUrl && via !== 'ipwa' ? [{ text: '↩️ ارجع للتطبيق وكمّل طلبك', url: backUrl + '?v=' + encodeURIComponent(via || 'web') }] : []);
// the same link again, opened inside Telegram (no website needed): checks again after joining the channel
const againBtn = (bot, code) => (/^[A-Za-z][A-Za-z0-9_]{3,31}$/.test(String(bot || '')) ? [{ text: '✅ اشتركت، تحقق مرة ثانية', url: 'https://t.me/' + bot + '?start=' + code }] : []);

// one update from Telegram. db = { get, update } (the service account), api = tgApi(env). Never leaves the student without an answer.
export async function handleUpdate(upd, ctx) {
    const msg = upd && (upd.message || upd.edited_message);
    if (!msg || !msg.from || !msg.chat || msg.chat.type !== 'private' || typeof msg.text !== 'string') return { done: 'skip' };
    try { return await handleStart(msg, ctx); }
    catch (e) {
        await say(ctx.api, msg.chat.id, 'صار خلل صغير بالتحقق 🙏\nارجع للتطبيق واضغط "تحقق من اشتراكي" مرة ثانية.');
        return { done: 'error', why: String((e && e.message) || e).slice(0, 120) };
    }
}

async function handleStart(msg, { db, api, channel, backUrl, now, bot }) {
    const from = msg.from, chat = msg.chat.id, chanUrl = 'https://t.me/' + channel.slice(1);
    const m = /^\/start(?:@\w+)?(?:\s+(\S+))?/.exec(msg.text.trim());
    if (!m || !m[1] || !CODE_RE.test(m[1])) {
        await say(api, chat, 'هلا بيك 👋\nحتى تطلب الأشياء المجانية: اشترك بالقناة، وبعدين من التطبيق اضغط "تحقق من اشتراكي".', [{ text: 'اشترك بالقناة', url: chanUrl }]);
        return { done: 'hello' };
    }
    const code = m[1], link = await db.get('tgLink/' + code), tgId = Number(from.id);
    // the same code pressed again by the same Telegram account (Start twice, or back after joining): answer again
    const reused = link && link.used && Number(link.used) === tgId;
    if (!link || typeof link.u !== 'string' || (link.used && !reused) || !(Number(link.at) > now - CODE_LIFE)) {
        await say(api, chat, 'هذا الرابط انتهى. ارجع للتطبيق واضغط "تحقق من اشتراكي" مرة ثانية.', backBtn(backUrl, link && link.v));
        return { done: 'expired' };
    }
    const uid = link.u, via = link.v || 'web';
    const owner = await db.get('tgUsers/' + tgId);
    if (owner && owner !== uid) {
        await db.update({ ['tgLink/' + code]: null });
        await say(api, chat, 'حساب التلكرام هذا مربوط بحساب ثاني بالتطبيق. كل حساب تلكرام يتحقق لحساب واحد بس. إذا هذا حسابك وتحتاج مساعدة تواصل ويانا بمجموعة التلكرام.', backBtn(backUrl, via));
        return { done: 'taken' };
    }
    let ok;
    try { ok = await inChannel(api, channel, tgId); }
    catch (e) {
        await say(api, chat, 'التلكرام مشغول هسه وما رد علينا 🙏\nانتظر دقيقة واضغط Start مرة ثانية، أو ارجع للتطبيق واضغط "تحقق من اشتراكي".', backBtn(backUrl, via));
        return { done: 'error', why: e.message };
    }
    const old = await db.get('tgMember/' + uid);
    const upd2 = {
        ['tgLink/' + code]: { u: uid, at: Number(link.at), v: via, used: tgId },
        ['tgUsers/' + tgId]: uid,
        ['tgMember/' + uid]: { id: tgId, u: String(from.username || '').slice(0, 40), n: nameOf(from), ok, at: now },
    };
    // the app account moves to another Telegram account: free the old one
    if (old && Number(old.id) && Number(old.id) !== tgId) upd2['tgUsers/' + Number(old.id)] = null;
    await db.update(upd2);
    if (ok) await say(api, chat, via === 'ipwa' ? '✅ تم التحقق، انت مشترك بالقناة.\n\nارجع لتطبيق أكـادمي السادس، طلبك ينفتح وحده وتكمّله.' : '✅ تم التحقق، انت مشترك بالقناة.\n\nاضغط الزر تحت 👇 وارجع للتطبيق، طلبك ينفتح وحده وتكمّله.', backBtn(backUrl, via));
    else await say(api, chat, '❌ حساب التلكرام هذا (' + (from.username ? '@' + from.username : nameOf(from) || 'حسابك') + ') مو مشترك بالقناة.\n\n1️⃣ اضغط «اشترك بالقناة» واشترك.\n2️⃣ ارجع هنا واضغط «✅ اشتركت، تحقق مرة ثانية».\n\n• إذا طلبت الانضمام وبعده ينتظر موافقة، انتظر لحد ما ينقبل.\n• إذا انت مشترك بحساب تلكرام ثاني، افتح البوت من ذاك الحساب.', [{ text: '1️⃣ اشترك بالقناة', url: chanUrl }, ...againBtn(bot, code), ...backBtn(backUrl, via)]);
    return { done: ok ? 'member' : 'not_member', uid };
}

// mode tglink: a fresh one-time code for this app account
export async function makeLink(db, uid, now, via) {
    const code = newCode();
    await db.update({ ['tgLink/' + code]: { u: uid, at: now, v: /^(app|web|ios|ipwa)$/.test(String(via || '')) ? via : 'web' } });
    return code;
}

// mode tgcheck: ask Telegram again for the saved account -> { linked, ok }
export async function recheck(db, api, channel, uid, now, fresh) {
    const m = await db.get('tgMember/' + uid);
    if (!m || !Number(m.id)) return { linked: false, ok: false };
    // found in the channel in the last 5 minutes (the app trusts a yes for 20 more; the rules allow 30): no need to ask Telegram again (unless the panel asks for a fresh answer)
    if (!fresh && m.ok === true && Number(m.at) > now - OK_FOR) return { linked: true, ok: true, u: m.u || '', n: m.n || '' };
    const ok = await inChannel(api, channel, Number(m.id));
    await db.update({ ['tgMember/' + uid + '/ok']: ok, ['tgMember/' + uid + '/at']: now });
    return { linked: true, ok, u: m.u || '', n: m.n || '' };
}

// mode tgsetup (admin): point the bot's messages at this Worker, unless another service already receives them
export async function setup(api, channel, hookUrl, secret, force) {
    const me = await api('getMe');
    const info = await api('getWebhookInfo');
    if (info.url && info.url !== hookUrl && !force) return { other: info.url, bot: me.username };
    let chat = null, admin = false, why = '';
    try {
        chat = await api('getChat', { chat_id: channel });
        const bm = await api('getChatMember', { chat_id: channel, user_id: me.id });
        admin = bm && (bm.status === 'administrator' || bm.status === 'creator');
    } catch (e) { why = e.desc || e.message; }
    if (!admin) return { bot: me.username, channel, admin: false, why: why || 'not_admin' };
    await api('setWebhook', { url: hookUrl, secret_token: secret, allowed_updates: ['message'], drop_pending_updates: true });
    return { ok: true, bot: me.username, channel, title: chat && chat.title ? String(chat.title).slice(0, 80) : '', admin: true };
}
