// جزيرتي الدراسية against a real server, over HTTP: the Firebase callable, or the app's Worker (mode 'island') when ISLAND_WORKER is set, with two disposable accounts that write their own data the way the
// app does (their ID token, the database rules). Everything it makes is removed at the end, also when a check fails.
//   on the emulators:  firebase emulators:exec --only auth,database,functions ... "node functions/test/island_e2e.mjs"
//   on the live one:   ISLAND_LIVE=1 ISLAND_WORKER=https://... FIREBASE_WEB_KEY=... GOOGLE_APPLICATION_CREDENTIALS=key.json node functions/test/island_e2e.mjs
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { initializeApp, cert } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getDatabase } = require('firebase-admin/database');

const LIVE = process.env.ISLAND_LIVE === '1';
const PID = LIVE ? 'iraqi-student-platform-9918d' : 'demo-isp', NS = PID + '-default-rtdb';
const KEY = LIVE ? process.env.FIREBASE_WEB_KEY : 'demo';
const HOST = process.env.FIREBASE_DATABASE_EMULATOR_HOST, AUTH = process.env.FIREBASE_AUTH_EMULATOR_HOST;
if (LIVE === !!(HOST || AUTH)) throw new Error('emulator and live settings are mixed');
const FN = LIVE ? `https://us-central1-${PID}.cloudfunctions.net/studyIsland` : `http://127.0.0.1:5001/${PID}/us-central1/studyIsland`;
const WORKER = process.env.ISLAND_WORKER || '';
const dbUrl = (p) => (LIVE ? `https://${NS}.firebaseio.com/${p}.json?` : `http://${HOST}/${p}.json?ns=${NS}&`);
const idUrl = (LIVE ? 'https://' : `http://${AUTH}/`) + 'identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken?key=' + KEY;
initializeApp({ ...(LIVE ? { credential: cert(process.env.GOOGLE_APPLICATION_CREDENTIALS) } : {}), projectId: PID, databaseURL: LIVE ? `https://${NS}.firebaseio.com` : `http://${HOST}/?ns=${NS}` });
const auth = getAuth(), db = getDatabase();

let ok = 0, bad = 0;
const t = (name, cond, info) => { if (cond) ok++; else { bad++; console.log('FAIL', name, info === undefined ? '' : JSON.stringify(info)); } };
const tag = Date.now().toString(36), A = 'islandtest-a-' + tag, B = 'islandtest-b-' + tag;
const made = [];
const signIn = async (uid) => {
    await auth.createUser({ uid }); made.push(uid);
    const r = await fetch(idUrl, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ token: await auth.createCustomToken(uid), returnSecureToken: true }) });
    const j = await r.json(); if (!j.idToken) throw new Error('sign-in failed: ' + r.status + ' ' + ((j.error || {}).message || ''));
    return j.idToken;
};
const call = async (tok, data) => {
    const body = WORKER ? { ...data, mode: 'island', act: data.action, action: undefined } : { data };
    const r = await fetch(WORKER || FN, { method: 'POST', headers: { 'Content-Type': 'application/json', ...(tok ? { Authorization: 'Bearer ' + tok } : {}) }, body: JSON.stringify(body) });
    const j = await r.json().catch(() => ({}));
    return WORKER ? { s: r.status, v: r.ok ? j : undefined, e: j.error } : { s: r.status, v: j.result, e: (j.error || {}).message };
};
const rest = async (tok, method, path, body) => { const r = await fetch(dbUrl(path) + 'auth=' + tok, { method, headers: { 'Content-Type': 'application/json' }, body: body === undefined ? undefined : JSON.stringify(body) }); return { s: r.status, v: await r.json().catch(() => null) }; };
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const MIN = 60000;

async function run() {
    const [a, b] = [await signIn(A), await signIn(B)];
    // a new function needs a moment before it answers
    for (let i = 0; i < 12; i++) { const r = await call(null, {}); if (r.s === 401) break; await wait(5000); }
    t('nobody without an account', (await call(null, { action: 'load' })).s === 401);
    t('a made-up token is refused', (await call('x.y.z', { action: 'load' })).s === 401);

    const now = Date.now(), base = now - 10 * MIN;
    const line = (id, m, end) => rest(a, 'PUT', `studyLog/${A}/${id}`, { k: 'timer', s: end - m * MIN, e: end, m, p: m });
    const lid = (at, n) => at.toString(36) + 'aaaaa' + n;
    t('the app records a session of 100 minutes', (await line(lid(base, 1), 100, base)).s === 200);
    t('and one inside the same time', (await line(lid(base, 2), 30, base)).s === 200);
    t('the wallet starts at 200', (await rest(a, 'PATCH', `users/${A}`, { fullName: 'حساب فحص', points: 200 })).s === 200);
    t('the other has 10', (await rest(b, 'PATCH', `users/${B}`, { fullName: 'حساب فحص', points: 10 })).s === 200);

    let r = await call(a, { action: 'load' });
    t('load: 100 minutes, the same time counted once', r.s === 200 && r.v.minutes === 100 && r.v.points === 200 && r.v.level === 0 && r.v.shared === false, r);
    r = await call(a, { action: 'build', level: 2 }); t('a stage is not skipped', r.v && r.v.level === 0, r);
    r = await call(a, { action: 'build', level: 1 }); t('stage 1 at 30 minutes', r.v && r.v.level === 1, r);
    r = await call(a, { action: 'build', level: 2 }); t('stage 2 at 90 minutes', r.v && r.v.level === 2, r);
    r = await call(a, { action: 'build', level: 3 }); t('stage 3 needs 180', r.v && r.v.level === 2, r);
    t('another session, earlier', (await line(lid(base - 300 * MIN, 3), 90, base - 300 * MIN)).s === 200);
    r = await call(a, { action: 'build', level: 3 }); t('190 minutes: stage 3', r.v && r.v.level === 3 && r.v.minutes === 190, r);

    const buy = (tok, item, price) => call(tok, { action: 'buy', item, price });
    r = await Promise.all([buy(a, 'palm', 20), buy(a, 'palm', 20), buy(a, 'palm', 20)]);
    t('three taps at once', r.some((x) => x.s === 200), r);
    r = await buy(a, 'palm', 20); t('one debit only', r.v && r.v.points === 180 && r.v.owned.join() === 'palm' && r.v.placed.join() === 'palm', r);
    t('the wallet in the account is 180', (await rest(a, 'GET', `users/${A}/points`)).v === 180);
    t('the ranking follows', (await db.ref(`leaderboard/${A}/points`).get()).val() === 180);
    r = await buy(a, 'desk', 1); t('a price from the phone is not believed', r.s === 400 && r.e === 'price', r);
    r = await buy(b, 'desk', 35); t('not enough points', r.s === 400 && r.e === 'balance', r);
    t('and nothing is taken', (await rest(b, 'GET', `users/${B}/points`)).v === 10);
    // points earned after buying, the way the app adds them
    r = await rest(a, 'PATCH', '', { [`users/${A}/points`]: 230, [`users/${A}/pAt`]: Date.now(), [`users/${A}/pn`]: 50, [`users/${A}/pw`]: { '.sv': 'timestamp' }, [`leaderboard/${A}/points`]: 230 });
    t('the app still adds points after a purchase', r.s === 200, r);
    r = await buy(a, 'cherry', 45); t('the second purchase', r.v && r.v.points === 185 && r.v.owned.length === 2, r);
    r = await call(a, { action: 'place', item: 'palm', show: false }); t('hide it, free', r.v && r.v.points === 185 && r.v.placed.join() === 'cherry', r);
    r = await call(a, { action: 'place', item: 'lights', show: true }); t('showing what is not owned', r.s === 403, r);

    const visit = () => call(b, { action: 'visit', friend: A });
    t('strangers do not visit', (await visit()).s === 403);
    await call(a, { action: 'share', allow: true });
    t('sharing alone is not enough', (await visit()).s === 403);
    await rest(b, 'PUT', `friends/${B}/${A}`, { name: 'أ' });
    t('one side alone is not enough', (await visit()).s === 403);
    t('the other side', (await rest(a, 'PUT', `friends/${A}/${B}`, { name: 'ب' })).s === 200);
    r = await visit(); t('a friend visits: the stage and what is shown, nothing else', r.s === 200 && JSON.stringify(Object.keys(r.v).sort()) === '["level","placed"]' && r.v.level === 3 && r.v.placed.join() === 'cherry', r);
    await rest(a, 'PUT', `blockedUsers/${A}/${B}`, { at: 1 }); t('blocked', (await visit()).s === 403);
    await rest(a, 'DELETE', `blockedUsers/${A}/${B}`); t('unblocked', (await visit()).s === 200);
    await call(a, { action: 'share', allow: false }); t('closed again', (await visit()).s === 403);

    r = await call(a, { action: 'load' }); t('all kept on opening again', r.v && r.v.level === 3 && r.v.minutes === 190 && r.v.points === 185 && r.v.owned.length === 2 && r.v.placed.join() === 'cherry', r);
    for (const [n, x] of [['read', await rest(a, 'GET', `studyIslands/${A}`)], ['write', await rest(a, 'PUT', `studyIslands/${A}/owned/lights`, true)], ['read a friend\'s', await rest(b, 'GET', `studyIslands/${A}`)]]) t('the phone can\'t ' + n + ' the island in the database', x.s === 401, x);
}
async function clean() {
    for (const u of made) {
        await db.ref().update(Object.fromEntries(['studyIslands', 'studyLog', 'users', 'leaderboard', 'friends', 'blockedUsers'].map((p) => [p + '/' + u, null])));
        await auth.deleteUser(u);
    }
    const left = (await Promise.all(made.flatMap((u) => ['studyIslands', 'studyLog', 'users', 'leaderboard', 'friends'].map(async (p) => (await db.ref(p + '/' + u).get()).exists())))).filter(Boolean).length;
    t('nothing of the test accounts is left', left === 0, left);
}
try { await run(); } catch (e) { bad++; console.log('FAIL stopped:', e.message); } finally { try { await clean(); } catch (e) { bad++; console.log('FAIL cleaning:', e.message); } }
console.log(`${LIVE ? 'live' : 'emulator'} ${WORKER ? 'worker' : 'function'} passed ${ok} failed ${bad}`);
process.exit(bad ? 1 : 0);
