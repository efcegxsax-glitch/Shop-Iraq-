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
const CODE_LIFE = 15 * 60000;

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

export function tgApi(env, fetchFn = fetch) {
    const base = String(env.TG_API_BASE || 'https://api.telegram.org').replace(/\/$/, '') + '/bot' + env.TG_BOT_TOKEN + '/';
    return async (method, params) => {
        const r = await fetchFn(base + method, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(params || {}) });
        const j = await r.json().catch(() => ({}));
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

// one update from Telegram. db = { get, update } (the service account), api = tgApi(env)
export async function handleUpdate(upd, { db, api, channel, appUrl, now }) {
    const msg = upd && (upd.message || upd.edited_message);
    if (!msg || !msg.from || msg.chat.type !== 'private' || typeof msg.text !== 'string') return { done: 'skip' };
    const from = msg.from, chat = msg.chat.id, chanUrl = 'https://t.me/' + channel.slice(1);
    const m = /^\/start(?:@\w+)?(?:\s+(\S+))?/.exec(msg.text.trim());
    // no 'back to the app' button: on a phone it would open the website in the browser instead of the app
    const back = [];
    if (!m || !m[1] || !CODE_RE.test(m[1])) {
        await say(api, chat, 'هلا بيك 👋\nحتى تطلب الأشياء المجانية: اشترك بالقناة، وبعدين من التطبيق اضغط "تحقق من اشتراكي".', [{ text: 'اشترك بالقناة', url: chanUrl }, ...back]);
        return { done: 'hello' };
    }
    const code = m[1], link = await db.get('tgLink/' + code);
    if (!link || typeof link.u !== 'string' || !(Number(link.at) > now - CODE_LIFE)) {
        await say(api, chat, 'هذا الرابط انتهى. ارجع للتطبيق واضغط "تحقق من اشتراكي" مرة ثانية.', back);
        return { done: 'expired' };
    }
    const uid = link.u, tgId = Number(from.id);
    const owner = await db.get('tgUsers/' + tgId);
    if (owner && owner !== uid) {
        await db.update({ ['tgLink/' + code]: null });
        await say(api, chat, 'حساب التلكرام هذا مربوط بحساب ثاني بالتطبيق. كل حساب تلكرام يتحقق لحساب واحد بس. إذا هذا حسابك وتحتاج مساعدة تواصل ويانا بمجموعة التلكرام.', back);
        return { done: 'taken' };
    }
    let ok;
    try { ok = await inChannel(api, channel, tgId); }
    catch (e) {
        await say(api, chat, 'صار خلل بالتحقق، حاول بعد شوية.', back);
        return { done: 'error', why: e.message };
    }
    const old = await db.get('tgMember/' + uid);
    const upd2 = {
        ['tgLink/' + code]: null,
        ['tgUsers/' + tgId]: uid,
        ['tgMember/' + uid]: { id: tgId, u: String(from.username || '').slice(0, 40), n: String([from.first_name, from.last_name].filter(Boolean).join(' ')).slice(0, 60), ok, at: now },
    };
    // the app account moves to another Telegram account: free the old one
    if (old && Number(old.id) && Number(old.id) !== tgId) upd2['tgUsers/' + Number(old.id)] = null;
    await db.update(upd2);
    if (ok) await say(api, chat, '✅ تم التحقق، انت مشترك بالقناة.\nارجع للتطبيق، طلبك ينفتح وحده.', back);
    else await say(api, chat, '❌ انت مو مشترك بالقناة بعد.\nاشترك بالقناة، وبعدين ارجع للتطبيق واضغط "تحقق من اشتراكي".', [{ text: 'اشترك بالقناة', url: chanUrl }, ...back]);
    return { done: ok ? 'member' : 'not_member', uid };
}

// mode tglink: a fresh one-time code for this app account
export async function makeLink(db, uid, now) {
    const code = newCode();
    await db.update({ ['tgLink/' + code]: { u: uid, at: now } });
    return code;
}

// mode tgcheck: ask Telegram again for the saved account -> { linked, ok }
export async function recheck(db, api, channel, uid, now) {
    const m = await db.get('tgMember/' + uid);
    if (!m || !Number(m.id)) return { linked: false, ok: false };
    const ok = await inChannel(api, channel, Number(m.id));
    await db.update({ ['tgMember/' + uid + '/ok']: ok, ['tgMember/' + uid + '/at']: now });
    return { linked: true, ok, u: m.u || '' };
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
