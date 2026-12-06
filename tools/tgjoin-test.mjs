// Checks the Telegram channel check for the free giveaways (tutor-worker/src/tgjoin.js and its routes in index.js).
// Telegram and the database are local fakes.
//   node tools/tgjoin-test.mjs
import * as TJ from '../tutor-worker/src/tgjoin.js';
import worker from '../tutor-worker/src/index.js';
let ok = 0, bad = 0;
const t = (name, cond, info) => { if (cond) ok++; else { bad++; console.log('FAIL', name, info === undefined ? '' : JSON.stringify(info)); } };

// ---- helpers
t('channel names', TJ.chanOf('@akadmy6') === '@akadmy6' && TJ.chanOf('https://t.me/akadmy6') === '@akadmy6' && TJ.chanOf('t.me/akadmy6?x=1') === '@akadmy6' && TJ.chanOf('akadmy6') === '@akadmy6' && TJ.chanOf('https://t.me/+abcDEF') === '' && TJ.chanOf('') === '');
t('member statuses', TJ.isMember({ status: 'member' }) && TJ.isMember({ status: 'administrator' }) && TJ.isMember({ status: 'creator' }) && TJ.isMember({ status: 'restricted', is_member: true })
    && !TJ.isMember({ status: 'left' }) && !TJ.isMember({ status: 'kicked' }) && !TJ.isMember({ status: 'restricted', is_member: false }) && !TJ.isMember(null));
const c1 = TJ.newCode(), c2 = TJ.newCode();
t('codes: random, the right shape', c1 !== c2 && TJ.CODE_RE.test(c1) && c1.length === 20);
t('hook secret: fixed for a token, different per token, allowed characters', (await TJ.hookSecret('a')) === (await TJ.hookSecret('a')) && (await TJ.hookSecret('a')) !== (await TJ.hookSecret('b')) && /^[a-f0-9]{48}$/.test(await TJ.hookSecret('a')));

// ---- the token: the secret first, else the one pasted in the panel
{
    const fdb = (v) => ({ ok: true, get: async (p) => (p === 'tgBotKey' ? v : null) });
    TJ.forgetToken();
    t('token: the secret wins', (await TJ.botToken({ TG_BOT_TOKEN: 'S' }, fdb('123456:' + 'a'.repeat(35)))) === 'S');
    TJ.forgetToken();
    t('token: else the panel one', (await TJ.botToken({}, fdb('123456:' + 'a'.repeat(35)))) === '123456:' + 'a'.repeat(35));
    TJ.forgetToken();
    t('token: junk in the panel is ignored', (await TJ.botToken({}, fdb('not a token'))) === '');
    TJ.forgetToken();
    t('token: no database', (await TJ.botToken({}, { ok: false })) === '' && (await TJ.botToken({}, { ok: true, get: async () => { throw new Error('db'); } }, Date.now() + 999999)) === '');
    TJ.forgetToken();
}
// ---- fakes
const mkDb = () => {
    const D = {};
    return {
        D,
        get: async (p) => (D[p] === undefined ? null : JSON.parse(JSON.stringify(D[p]))),
        update: async (o) => { for (const [k, v] of Object.entries(o)) { if (v === null) { delete D[k]; for (const x of Object.keys(D)) if (x.startsWith(k + '/')) delete D[x]; } else if (k.split('/').length === 3 && k.startsWith('tgMember/')) { const [, u, f] = k.split('/'); D['tgMember/' + u] = { ...(D['tgMember/' + u] || {}), [f]: v }; } else D[k] = v; } },
    };
};
const members = { 111: 'member', 222: 'left', 333: 'administrator' };
const sent = [];
let down = false;
const api = async (method, p) => {
    if (method === 'getChatMember') {
        if (down) { const e = new Error('tg_getChatMember_500'); e.desc = 'down'; throw e; }
        if (!(p.user_id in members)) { const e = new Error('tg_getChatMember_400'); e.desc = 'Bad Request: user not found'; throw e; }
        return { status: members[p.user_id] };
    }
    if (method === 'sendMessage') { sent.push(p); return {}; }
    throw new Error('tg_' + method + '_404');
};
const NOW = 1_800_000_000_000, CH = '@akadmy6';
const msg = (id, text, extra) => ({ message: { from: { id, username: 'u' + id, first_name: 'علي' }, chat: { id, type: 'private' }, text, ...(extra || {}) } });
const run = (db, upd, now = NOW) => TJ.handleUpdate(upd, { db, api, channel: CH, appUrl: 'https://app.test/', now });

{
    const db = mkDb();
    const code = await TJ.makeLink(db, 'uidA', NOW);
    t('link: code saved for the account', db.D['tgLink/' + code].u === 'uidA');
    let r = await run(db, msg(111, '/start ' + code));
    t('member: verified, saved, code used up', r.done === 'member' && db.D['tgMember/uidA'].ok === true && db.D['tgMember/uidA'].id === 111 && db.D['tgMember/uidA'].u === 'u111' && db.D['tgUsers/111'] === 'uidA' && !db.D['tgLink/' + code], r);
    t('member: told in the chat, no button that would open the website', /تم التحقق/.test(sent.at(-1).text) && !sent.at(-1).reply_markup);
    r = await run(db, msg(111, '/start ' + code));
    t('a used code does nothing', r.done === 'expired' && db.D['tgMember/uidA'].ok === true);

    const c3 = await TJ.makeLink(db, 'uidB', NOW);
    r = await run(db, msg(222, '/start ' + c3));
    t('not in the channel: saved as not ok, told to join', r.done === 'not_member' && db.D['tgMember/uidB'].ok === false && /مو مشترك/.test(sent.at(-1).text) && sent.at(-1).reply_markup.inline_keyboard.flat().some((b) => b.url === 'https://t.me/akadmy6') && !sent.at(-1).reply_markup.inline_keyboard.flat().some((b) => b.url === 'https://app.test/'), r);

    const c4 = await TJ.makeLink(db, 'uidC', NOW);
    r = await run(db, msg(111, '/start ' + c4));
    t('one Telegram account cannot stand for a second app account', r.done === 'taken' && !db.D['tgMember/uidC'] && db.D['tgUsers/111'] === 'uidA', r);

    const c5 = await TJ.makeLink(db, 'uidD', NOW);
    r = await run(db, msg(444, '/start ' + c5));
    t('a Telegram account never seen in the channel = not a member', r.done === 'not_member' && db.D['tgMember/uidD'].ok === false, r);

    const c6 = await TJ.makeLink(db, 'uidE', NOW - 16 * 60000);
    r = await run(db, msg(333, '/start ' + c6));
    t('an old code (over 15 minutes) is refused', r.done === 'expired' && !db.D['tgMember/uidE'], r);

    r = await run(db, msg(333, 'مرحبا'));
    t('any other message gets the how-to', r.done === 'hello' && /تحقق من اشتراكي/.test(sent.at(-1).text));
    r = await run(db, { message: { from: { id: 1 }, chat: { id: -5, type: 'group' }, text: '/start ' + TJ.newCode() } });
    t('messages in groups are ignored', r.done === 'skip');
    r = await run(db, { channel_post: { text: 'x' } });
    t('other updates are ignored', r.done === 'skip');

    down = true;
    const c7 = await TJ.makeLink(db, 'uidF', NOW);
    r = await run(db, msg(333, '/start ' + c7));
    t('Telegram cannot answer: nothing saved, the code still works later', r.done === 'error' && !db.D['tgMember/uidF'] && !!db.D['tgLink/' + c7], r);
    down = false;
    r = await run(db, msg(333, '/start ' + c7));
    t('...and works once Telegram answers', r.done === 'member' && db.D['tgMember/uidF'].ok === true, r);

    // the app account moves to another Telegram account
    const c8 = await TJ.makeLink(db, 'uidB', NOW);
    r = await run(db, msg(333 + 1000, '/start ' + c8));
    t('switching Telegram account frees the old one', db.D['tgMember/uidB'].id === 1333 && !db.D['tgUsers/222'] && db.D['tgUsers/1333'] === 'uidB', r);

    // rechecks
    let q = await TJ.recheck(db, api, CH, 'uidA', NOW + 5000);
    t('recheck: still a member', q.linked && q.ok && db.D['tgMember/uidA'].at === NOW + 5000, q);
    members[111] = 'left';
    q = await TJ.recheck(db, api, CH, 'uidA', NOW + 6000);
    t('recheck: left the channel -> not ok', q.linked && !q.ok && db.D['tgMember/uidA'].ok === false, q);
    q = await TJ.recheck(db, api, CH, 'nobody', NOW);
    t('recheck: never linked', !q.linked && !q.ok);
}

// ---- setup (admin)
{
    let hook = '';
    const mk = (cur, botAdmin) => async (m, p) => {
        if (m === 'getMe') return { id: 9, username: 'Six999t_Bot' };
        if (m === 'getWebhookInfo') return { url: cur };
        if (m === 'getChat') return { title: 'أكاديمي' };
        if (m === 'getChatMember') { if (botAdmin === 'err') { const e = new Error('tg_getChatMember_400'); e.desc = 'chat not found'; throw e; } return { status: botAdmin ? 'administrator' : 'member' }; }
        if (m === 'setWebhook') { hook = p.url + '|' + p.secret_token; return true; }
    };
    let r = await TJ.setup(mk('', true), CH, 'https://w.test/tg/hook', 'sec', false);
    t('setup: points the bot here', r.ok && r.title === 'أكاديمي' && hook === 'https://w.test/tg/hook|sec', r);
    hook = '';
    r = await TJ.setup(mk('https://other.bot/x', true), CH, 'https://w.test/tg/hook', 'sec', false);
    t('setup: another service has the bot -> asks first, changes nothing', r.other === 'https://other.bot/x' && !hook, r);
    r = await TJ.setup(mk('https://other.bot/x', true), CH, 'https://w.test/tg/hook', 'sec', true);
    t('setup: with force it takes over', r.ok && hook.startsWith('https://w.test/'), r);
    hook = '';
    r = await TJ.setup(mk('', false), CH, 'https://w.test/tg/hook', 'sec', false);
    t('setup: bot not an admin of the channel -> says so, no hook', r.admin === false && !hook, r);
    r = await TJ.setup(mk('', 'err'), CH, 'https://w.test/tg/hook', 'sec', false);
    t('setup: channel not found -> says so', r.admin === false && /chat not found/.test(r.why) && !hook, r);
}

// ---- the Worker's doors
{
    const env = { ALLOWED_ORIGINS: 'https://x.test', FIREBASE_PROJECT_ID: 'proj', TG_BOT_TOKEN: 'tok', TG_CHANNEL: '@akadmy6' };
    const hook = (h) => worker.fetch(new Request('https://w.test/tg/hook', { method: 'POST', headers: { 'Content-Type': 'application/json', ...h }, body: JSON.stringify(msg(1, '/start x')) }), env, { waitUntil() {} });
    t('hook without the secret: 403', (await hook({})).status === 403);
    t('hook with a wrong secret: 403', (await hook({ 'X-Telegram-Bot-Api-Secret-Token': 'nope' })).status === 403);
    t('hook with the secret: 200', (await hook({ 'X-Telegram-Bot-Api-Secret-Token': await TJ.hookSecret('tok') })).status === 200);
    const r = await worker.fetch(new Request('https://w.test/', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ mode: 'tglink' }) }), env, { waitUntil() {} });
    t('tglink needs a signed-in student', r.status === 401);
    const r2 = await worker.fetch(new Request('https://w.test/tg/hook', { method: 'POST', headers: { 'X-Telegram-Bot-Api-Secret-Token': await TJ.hookSecret('x') }, body: '{}' }), { ...env, TG_BOT_TOKEN: '' }, { waitUntil() {} });
    t('no bot token: the hook is closed', r2.status === 403);
}

console.log(bad ? `${bad} FAILED, ${ok} passed` : `all ${ok} passed`);
process.exit(bad ? 1 : 0);
