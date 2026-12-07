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
const BACK = 'https://w.test/tgback';
const run = (db, upd, now = NOW) => TJ.handleUpdate(upd, { db, api, channel: CH, backUrl: BACK, now, bot: 'Six999t_Bot' });
const btns = (m) => (m && m.reply_markup ? m.reply_markup.inline_keyboard.flat() : []);

{
    const db = mkDb();
    const code = await TJ.makeLink(db, 'uidA', NOW, 'app');
    t('link: code saved for the account, with where the student came from', db.D['tgLink/' + code].u === 'uidA' && db.D['tgLink/' + code].v === 'app');
    t('link: an unknown "via" becomes web', (await TJ.makeLink(db, 'uidZ', NOW, '<x>')) && Object.values(db.D).some((v) => v && v.u === 'uidZ' && v.v === 'web'));
    let r = await run(db, msg(111, '/start ' + code));
    t('member: verified, saved, code marked used by this Telegram account', r.done === 'member' && db.D['tgMember/uidA'].ok === true && db.D['tgMember/uidA'].id === 111 && db.D['tgMember/uidA'].u === 'u111' && db.D['tgMember/uidA'].n === 'علي' && db.D['tgUsers/111'] === 'uidA' && db.D['tgLink/' + code].used === 111, r);
    t('member: told in the chat, with a button back to the app', /تم التحقق/.test(sent.at(-1).text) && btns(sent.at(-1)).some((b) => b.url === BACK + '?v=app'));
    r = await run(db, msg(111, '/start ' + code));
    t('Start pressed again by the same account: answered again, not "expired"', r.done === 'member' && /تم التحقق/.test(sent.at(-1).text), r);
    r = await run(db, msg(333, '/start ' + code));
    t('a used code from another Telegram account: refused', r.done === 'expired' && db.D['tgMember/uidA'].id === 111, r);

    const c3 = await TJ.makeLink(db, 'uidB', NOW);
    r = await run(db, msg(222, '/start ' + c3));
    t('not in the channel: saved as not ok, told to join, which account, pending requests, the way back', r.done === 'not_member' && db.D['tgMember/uidB'].ok === false && /مو مشترك/.test(sent.at(-1).text) && /@u222/.test(sent.at(-1).text) && /موافقة/.test(sent.at(-1).text) && btns(sent.at(-1)).some((b) => b.url === 'https://t.me/akadmy6') && btns(sent.at(-1)).some((b) => b.url.startsWith(BACK)), r);
    t('not in the channel: a button to check again inside Telegram (the same link)', btns(sent.at(-1)).some((b) => b.url === 'https://t.me/Six999t_Bot?start=' + c3));
    members[222] = 'member';
    r = await run(db, msg(222, '/start ' + c3));
    t('joins, presses Start again on the same link: now verified', r.done === 'member' && db.D['tgMember/uidB'].ok === true, r);
    members[222] = 'left';

    const c4 = await TJ.makeLink(db, 'uidC', NOW);
    r = await run(db, msg(111, '/start ' + c4));
    t('one Telegram account cannot stand for a second app account', r.done === 'taken' && !db.D['tgMember/uidC'] && db.D['tgUsers/111'] === 'uidA', r);

    const c5 = await TJ.makeLink(db, 'uidD', NOW);
    r = await run(db, msg(444, '/start ' + c5));
    t('a Telegram account never seen in the channel = not a member', r.done === 'not_member' && db.D['tgMember/uidD'].ok === false, r);

    const c6 = await TJ.makeLink(db, 'uidE', NOW - 31 * 60000);
    r = await run(db, msg(333, '/start ' + c6));
    t('an old code (over 30 minutes) is refused', r.done === 'expired' && !db.D['tgMember/uidE'], r);
    const c6b = await TJ.makeLink(db, 'uidE', NOW - 20 * 60000);
    r = await run(db, msg(333, '/start ' + c6b));
    t('a 20-minute-old code still works', r.done === 'member', r);
    delete db.D['tgUsers/333']; delete db.D['tgMember/uidE'];

    r = await run(db, msg(333, 'مرحبا'));
    t('any other message gets the how-to', r.done === 'hello' && /تحقق من اشتراكي/.test(sent.at(-1).text));
    r = await run(db, { message: { from: { id: 1 }, chat: { id: -5, type: 'group' }, text: '/start ' + TJ.newCode() } });
    t('messages in groups are ignored', r.done === 'skip');
    r = await run(db, { channel_post: { text: 'x' } });
    t('other updates are ignored', r.done === 'skip');

    down = true;
    const c7 = await TJ.makeLink(db, 'uidF', NOW);
    r = await run(db, msg(333, '/start ' + c7));
    t('Telegram cannot answer: nothing saved, the code still works later, the student is told', r.done === 'error' && !db.D['tgMember/uidF'] && !!db.D['tgLink/' + c7] && /مشغول/.test(sent.at(-1).text), r);
    const bdb = { get: async () => { throw new Error('db down'); }, update: async () => {} };
    const n0 = sent.length;
    r = await run(bdb, msg(333, '/start ' + TJ.newCode()));
    t('anything breaks: still answers the student', r.done === 'error' && sent.length === n0 + 1 && /مرة ثانية/.test(sent.at(-1).text), r);
    down = false;
    r = await run(db, msg(333, '/start ' + c7));
    t('...and works once Telegram answers', r.done === 'member' && db.D['tgMember/uidF'].ok === true, r);

    // the app account moves to another Telegram account
    const c8 = await TJ.makeLink(db, 'uidB', NOW);
    r = await run(db, msg(333 + 1000, '/start ' + c8));
    t('switching Telegram account frees the old one', db.D['tgMember/uidB'].id === 1333 && !db.D['tgUsers/222'] && db.D['tgUsers/1333'] === 'uidB', r);

    // rechecks
    let q = await TJ.recheck(db, api, CH, 'uidA', NOW + 5000);
    t('recheck: a member found minutes ago is trusted without asking Telegram', q.linked && q.ok && q.n === 'علي' && db.D['tgMember/uidA'].at === NOW, q);
    q = await TJ.recheck(db, api, CH, 'uidA', NOW + 11 * 60000);
    t('recheck: after 5 minutes asks Telegram again', q.linked && q.ok && db.D['tgMember/uidA'].at === NOW + 11 * 60000, q);
    members[111] = 'left';
    q = await TJ.recheck(db, api, CH, 'uidA', NOW + 22 * 60000);
    t('recheck: left the channel -> not ok', q.linked && !q.ok && db.D['tgMember/uidA'].ok === false, q);
    members[111] = 'member';
    q = await TJ.recheck(db, api, CH, 'uidA', NOW + 22 * 60000 + 1);
    t('recheck: a "no" is never cached, joining counts at once', q.ok === true, q);
    members[111] = 'left';
    q = await TJ.recheck(db, api, CH, 'uidA', NOW + 22 * 60000 + 2, true);
    t('recheck: the panel asks for a fresh answer', q.ok === false, q);
    q = await TJ.recheck(db, api, CH, 'nobody', NOW);
    t('recheck: never linked', !q.linked && !q.ok);
}

// ---- Telegram's API: one more try when busy (429) or broken (5xx); a hung call is stopped
{
    let calls = 0, waited = 0;
    const seq = (answers) => async () => { const a = answers[Math.min(calls++, answers.length - 1)]; return { status: a.status || 200, json: async () => a.j }; };
    let A = TJ.tgApi({ TG_BOT_TOKEN: 't' }, seq([{ status: 429, j: { ok: false, error_code: 429, parameters: { retry_after: 2 } } }, { j: { ok: true, result: { status: 'member' } } }]), async (ms) => { waited = ms; });
    t('api: 429 waits as asked and tries again', (await A('getChatMember', {})).status === 'member' && calls === 2 && waited === 2000);
    calls = 0;
    A = TJ.tgApi({ TG_BOT_TOKEN: 't' }, seq([{ status: 429, j: { ok: false, error_code: 429, parameters: { retry_after: 60 } } }, { j: { ok: true, result: 1 } }]), async (ms) => { waited = ms; });
    t('api: never waits more than 3 s', (await A('x')) === 1 && waited === 3000);
    calls = 0;
    A = TJ.tgApi({ TG_BOT_TOKEN: 't' }, seq([{ status: 502, j: {} }, { status: 502, j: {} }]), async () => {});
    let err = ''; try { await A('x'); } catch (e) { err = e.message; }
    t('api: two server errors -> fails (only one more try)', err === 'tg_x_502' && calls === 2, err);
    calls = 0;
    A = TJ.tgApi({ TG_BOT_TOKEN: 't' }, seq([{ status: 400, j: { ok: false, error_code: 400, description: 'Bad Request: user not found' } }]), async () => {});
    err = ''; try { await A('x'); } catch (e) { err = e.message + '|' + e.desc; }
    t('api: a plain "no" is not retried', calls === 1 && /_400\|.*user not found/.test(err), err);
    calls = 0;
    A = TJ.tgApi({ TG_BOT_TOKEN: 't' }, async () => { calls++; if (calls === 1) throw new Error('network'); return { status: 200, json: async () => ({ ok: true, result: 7 }) }; }, async () => {});
    t('api: a network failure is tried again', (await A('x')) === 7 && calls === 2);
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
    const back = (v, ua) => worker.fetch(new Request('https://w.test/tgback?v=' + v, { headers: { 'User-Agent': ua } }), { ...env, APP_URL: 'https://site.test/' }, { waitUntil() {} }).then((x) => x.text());
    const A1 = await back('app', 'Mozilla/5.0 (Linux; Android 14)');
    t('back page: Android app -> a button that opens the app (go=ini), the site if it is missing', A1.includes('intent://open?go=ini#Intent;scheme=iqstudent;package=iq.studentplatform.app') && A1.includes(encodeURIComponent('https://site.test/?go=ini')) && A1.includes('class="b"') && !A1.includes('location.replace'));
    const A2 = await back('web', 'Mozilla/5.0 (Linux; Android 14)');
    t('back page: Android web -> a button that leaves Telegram for the installed web app or the browser', A2.includes('intent://site.test/?go=ini#Intent;scheme=https;S.browser_fallback_url=') && !A2.includes('package=com.android.chrome') && A2.includes('class="b"'));
    const A3 = await back('app', 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)');
    t('back page: iPhone -> steps to go back to the app', /افتح تطبيق/.test(A3) && !A3.includes('location.replace') && !A3.includes('intent://'));
    const al = await worker.fetch(new Request('https://w.test/.well-known/assetlinks.json'), env, { waitUntil() {} });
    const alj = await al.json();
    t('App Links file: the Android app and its signing key', al.headers.get('Content-Type') === 'application/json' && alj[0].target.package_name === 'iq.studentplatform.app' && /^([0-9A-F]{2}:){31}[0-9A-F]{2}$/.test(alj[0].target.sha256_cert_fingerprints[0]));
    const A4 = await back('web', 'Mozilla/5.0 (Windows NT 10.0)');
    t('back page: computer -> the site with go=ini', A4.includes('href="https://site.test/?go=ini"'));
}

console.log(bad ? `${bad} FAILED, ${ok} passed` : `all ${ok} passed`);
process.exit(bad ? 1 : 0);
