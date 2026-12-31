// The profile photo service (tutor-worker/src/photos.js) as it runs: the whole Worker with its Durable Object and the picture
// engine inside workerd, with a pretend Google sign-in, database and model on the other side.
//   cd tutor-worker && npm ci && npx wrangler deploy --dry-run --outdir ../.photos-dist && cd .. && node tools/photos-test.mjs .photos-dist
import { createRequire } from 'module';
import { readFileSync, readdirSync } from 'fs';
import { join } from 'path';
import { generateKeyPairSync } from 'crypto';
import assert from 'assert/strict';
const req = createRequire(new URL('../tutor-worker/package.json', import.meta.url));
const { Miniflare, Response: MfResponse, convertV4MiniflareOptions } = req('miniflare');
const { SignJWT, exportJWK } = await import(req.resolve('jose'));
const dist = process.argv[2], S = new URL('./photo-samples/', import.meta.url).pathname;
const PROJECT = 'iraqi-student-platform-9918d', DB = 'https://db.test', ORIGIN = 'https://isp-tutor.test';
const A = 'studentAAAAAAAAAAAAAAAAAAAAA', B = 'studentBBBBBBBBBBBBBBBBBBBBB', C = 'studentCCCCCCCCCCCCCCCCCCCCC', D = 'studentDDDDDDDDDDDDDDDDDDDDD', G = 'studentGGGGGGGGGGGGGGGGGGGGG';

// ---------- the other side ----------
const keys = generateKeyPairSync('rsa', { modulusLength: 2048 });
const jwk = { ...(await exportJWK(keys.publicKey)), kid: 'k1', alg: 'RS256', use: 'sig' };
const token = (uid, email = uid + '@x.y') => new SignJWT({ email, email_verified: true }).setProtectedHeader({ alg: 'RS256', kid: 'k1' }).setSubject(uid).setIssuer('https://securetoken.google.com/' + PROJECT).setAudience(PROJECT).setIssuedAt().setExpirationTime('1h').sign(keys.privateKey);
let tree = {}, asked = [], answers = [], dbDown = 0, writes = [], modelWait = 0;
const at = (p) => p.split('/').filter(Boolean).reduce((o, k) => (o && typeof o === 'object' ? o[k] : undefined), tree);
function put(p, v) {
    const ks = p.split('/').filter(Boolean); let o = tree;
    for (const k of ks.slice(0, -1)) { if (!o[k] || typeof o[k] !== 'object') { if (v === null) return; o[k] = {}; } o = o[k]; }
    if (v === null) delete o[ks.at(-1)]; else o[ks.at(-1)] = v;
}
const J = (o, status = 200) => new MfResponse(JSON.stringify(o === undefined ? null : o), { status, headers: { 'Content-Type': 'application/json' } });
async function outside(r) {
    const u = new URL(r.url);
    if (u.host === 'oauth2.googleapis.com') return J({ access_token: 'sa', expires_in: 3600 });
    if (u.host === 'jwks.test') return J({ keys: [jwk] });
    if (u.host === 'db.test') {
        if (dbDown > 0) { dbDown--; return J({ error: 'down' }, 503); }
        const p = decodeURIComponent(u.pathname.replace(/\.json$/, ''));
        if (r.method === 'GET') { const v = at(p); return J(u.searchParams.get('shallow') === 'true' && v && typeof v === 'object' ? Object.fromEntries(Object.keys(v).map((k) => [k, true])) : v); }
        const b = r.method === 'DELETE' ? null : await r.json();
        if (r.method === 'PATCH') { writes.push(b); for (const [k, v] of Object.entries(b)) put(p + '/' + k, v); } else put(p, b);
        return J(b);
    }
    if (u.host === 'model.test') {
        const b = await r.json();
        const parts = b.contents[0].parts, images = parts.filter((x) => x.inlineData).map((x) => Buffer.from(x.inlineData.data, 'base64'));
        asked.push({ model: u.pathname, images, text: parts.at(-1).text, safety: b.safetySettings });
        if (modelWait) await new Promise((f) => setTimeout(f, modelWait));
        const a = answers.length ? answers.shift() : OK;
        if (a === 'down') return J({ error: { code: 503, message: 'overloaded', status: 'UNAVAILABLE' } }, 503);
        if (a === 'block') return J({ promptFeedback: { blockReason: 'PROHIBITED_CONTENT' } });
        return J({ candidates: [{ content: { role: 'model', parts: [{ text: typeof a === 'string' ? a : JSON.stringify(a) }] }, finishReason: 'STOP' }] });
    }
    return new MfResponse('no', { status: 404 });
}
const OK = { sexual: 'none', other: 'none', sure: true }, BAD = { sexual: 'explicit', other: 'none', sure: true };

const files = readdirSync(dist), wasm = files.find((f) => f.endsWith('.wasm'));
const options = {
    name: 'tutor',
    modules: [{ type: 'ESModule', path: join(dist, 'index.js') }, { type: 'CompiledWasm', path: join(dist, wasm) }], modulesRoot: dist,
    compatibilityDate: '2026-09-01', compatibilityFlags: ['nodejs_compat'],
    durableObjects: { PHOTOS: { className: 'ProfilePhotos', useSQLite: true } }, kvNamespaces: ['AVATARS'],
    bindings: {
        FIREBASE_PROJECT_ID: PROJECT, FIREBASE_DB_URL: DB, JWKS_URL: 'https://jwks.test/k', GEMINI_API_KEY: 'x', GEMINI_BASE_URL: 'https://model.test', ADMIN_EMAIL: 'panel@x.y', ALLOWED_ORIGINS: 'https://app.test', PHOTO_HOLD: '0',
        FIREBASE_SA: JSON.stringify({ client_email: 'sa@x', private_key: keys.privateKey.export({ type: 'pkcs8', format: 'pem' }) }),
    },
    outboundService: outside,
};
const mf = new Miniflare(convertV4MiniflareOptions ? convertV4MiniflareOptions(options) : options);
await mf.ready;
const call = async (uid, body, raw) => {
    const r = await mf.dispatchFetch(ORIGIN + '/profile-media', { method: 'POST', headers: { Authorization: 'Bearer ' + (raw || await token(uid)), 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
    return [r.status, await r.json()];
};
let seq = 0;
const rid = () => 'req' + String(++seq).padStart(3, '0') + 'AbCdEfGhIjKlMnOp-_';
const FULL = { x: 0, y: 0, width: 1, height: 1 };
const item = (f, box, animated) => ({ ...box, animated, bytes: f.length });
async function send(uid, pics, { id = rid(), images } = {}) {
    const p = await call(uid, { act: 'prepare', requestId: id, items: Object.fromEntries(Object.entries(pics).map(([s, [f, box, an]]) => [s, item(f, box, an)])) });
    if (p[1].status !== 'ready') return [...p, id];
    return [...await call(uid, { act: 'submit', requestId: id, images: images || Object.fromEntries(Object.entries(pics).map(([s, [f]]) => [s, f.toString('base64')])) }), id];
}
const see = async (viewer, uids, open) => (await call(viewer, { act: 'profiles', uids, ...(open ? { open } : {}) }))[1].profiles;
const get = async (url) => { const r = await mf.dispatchFetch(url); return { status: r.status, type: r.headers.get('content-type'), cache: r.headers.get('cache-control'), cors: r.headers.get('access-control-allow-origin'), body: Buffer.from(await r.arrayBuffer()) }; };
// a WebP's own size, frames and times
function webp(b) {
    assert.equal(b.subarray(0, 4).toString() + b.subarray(8, 12), 'RIFFWEBP');
    const o = { chunks: [], times: [], boxes: [] };
    for (let i = 12; i < b.length;) {
        const t = b.subarray(i, i + 4).toString(), n = b.readUInt32LE(i + 4); o.chunks.push(t);
        if (t === 'VP8X') { o.w = b.readUIntLE(i + 12, 3) + 1; o.h = b.readUIntLE(i + 15, 3) + 1; }
        if (t === 'VP8 ' && !o.w) { o.w = b.readUInt16LE(i + 14) & 0x3fff; o.h = b.readUInt16LE(i + 16) & 0x3fff; }
        if (t === 'ANIM') o.loop = b.readUInt16LE(i + 12);
        if (t === 'ANMF') o.times.push(b.readUIntLE(i + 20, 3));
        i += 8 + n + (n & 1);
    }
    return o;
}
const still = readFileSync(S + 'turned-gps.jpg'), gif = readFileSync(S + 'ball.gif');
const fresh = () => {
    tree = {
        users: Object.fromEntries([A, B, C, D].map((u) => [u, { fullName: 'اسم ' + u[7], avatar: 'https://ui-avatars.com/api/?name=x' }])),
        leaderboard: { [A]: { name: 'أ', avatar: 'old', points: 5 }, [B]: { name: 'ب' } }, pub: Object.fromEntries([A, B, C, D].map((u) => [u, { n: 'طالب ' + u[7] }])),
        premium: { [B]: { until: Date.now() + 9e8 }, [C]: { until: 5 } },
    };
    asked = []; answers = []; writes = [];
};
let n = 0;
const test = async (name, f) => { fresh(); const t = Date.now(); await f(); console.log('ok', ++n, name, (Date.now() - t) + 'ms'); };

await test('only a signed-in student, and only known calls', async () => {
    assert.equal((await call(A, { act: 'profiles', uids: [A] }, 'x.y.z'))[0], 401);
    assert.deepEqual(await call(A, { act: 'what' }), [400, { media: 1, status: 'bad' }]);
    assert.equal((await call(G, { act: 'prepare', requestId: rid(), items: { avatar: item(still, FULL, false) } }))[0], 404);
    tree.bannedUsers = { [D]: { at: 1 } };
    assert.equal((await call(D, { act: 'prepare', requestId: rid(), items: { avatar: item(still, FULL, false) } }))[0], 403);
    for (const bad of [{}, { avatar: {} }, { photo: item(still, FULL, false) }, { avatar: item(still, { ...FULL, x: .2 }, false) }, { avatar: item(still, { ...FULL, width: 0 }, false) }, { avatar: { ...FULL, animated: 1, bytes: 5 } }, { avatar: { ...FULL, animated: false, bytes: .5 } }])
        assert.equal((await call(A, { act: 'prepare', requestId: rid(), items: bad }))[0], 400);
    assert.equal((await call(A, { act: 'prepare', requestId: 'short', items: { avatar: item(still, FULL, false) } }))[0], 400);
    assert.deepEqual(await see(A, [A, B, 'bad/uid', 5]), { [A]: { revision: 0 }, [B]: { revision: 0 } });
    assert.equal(writes.length, 0);
});

let first;
await test('a still photo: checked, cut, turned upright, without its location, everywhere at once', async () => {
    // 320x240 marked "turn right": seen as 240x320. The window is the middle square
    const box = { x: 0, y: .125, width: 1, height: .75 };
    const [code, r, id] = await send(A, { avatar: [still, box, false] });
    assert.equal(code, 200); assert.equal(r.status, 'approved'); assert.equal(r.requestId, id); assert.equal(r.media, 1);
    assert.equal(r.profile.review, undefined); assert.equal(r.profile.cover, undefined);
    const { url, animated } = r.profile.avatar; assert.equal(animated, false); assert.ok(url.startsWith(ORIGIN + '/p/' + A + '/') && url.length < 200);
    const f = await get(url), w = webp(f.body);
    assert.equal(f.status, 200); assert.equal(f.type, 'image/webp'); assert.equal(f.cors, '*'); assert.match(f.cache, /immutable/);
    assert.deepEqual([w.w, w.h, w.chunks], [240, 240, ['VP8 ']]);
    for (const s of ['SECRET', 'Exif', 'GPS']) assert.ok(!f.body.includes(s));
    assert.equal(asked.length, 1); assert.equal(asked[0].images.length, 2);   // the whole picture and the cut one
    assert.equal(asked[0].safety.length, 4);
    const up = writes.at(-1); assert.deepEqual(Object.keys(up).sort(), ['leaderboard/' + A + '/avatar', 'profileMedia/' + A, 'users/' + A + '/avatar']);
    assert.match(tree.users[A].avatar, /^data:image\/jpeg;base64,\/9j/); assert.ok(tree.leaderboard[A].avatar.length < 9000); assert.equal(tree.leaderboard[A].points, 5);
    assert.ok(!Buffer.from(tree.users[A].avatar.split(',')[1], 'base64').includes('Exif'));
    const small = await get(ORIGIN + '/a/' + A + '.jpg'); assert.equal(small.type, 'image/jpeg');
    assert.deepEqual(await see(B, [A]), { [A]: { revision: r.profile.revision, avatar: { url, animated: false } } });
    // the same request again gives the same answer, and does nothing twice
    const again = await send(A, { avatar: [still, box, false] }, { id });
    assert.deepEqual(again.slice(0, 2), [200, r]); assert.equal(asked.length, 1); assert.equal(writes.length, 1);
    // ...but never with another picture
    assert.equal((await send(A, { avatar: [gif, FULL, true] }, { id }))[0], 409);
    first = { url, id, revision: r.profile.revision };
    assert.equal((await get(ORIGIN + '/p/' + A + '/' + 'a'.repeat(24) + '.webp')).status, 404);
    assert.equal((await get(ORIGIN + '/p/' + G + '/' + 'a'.repeat(24) + '.webp')).status, 404);
});

await test('a moving photo is free, keeps its frames and their times, and leaves the cover alone', async () => {
    tree.profileMedia = { [A]: { r: first.revision, a: { i: 'x', m: false } } };
    const [code, r] = await send(A, { avatar: [gif, { x: .125, y: 0, width: .75, height: 1 }, true] });
    assert.equal(code, 200); assert.equal(r.profile.avatar.animated, true); assert.ok(r.profile.revision > first.revision); assert.notEqual(r.profile.avatar.url, first.url);
    const w = webp((await get(r.profile.avatar.url)).body);
    assert.deepEqual([w.w, w.h, w.loop, w.times], [120, 120, 0, [60, 80, 60, 80, 60, 80, 60, 120]]);
    assert.ok(tree.users[A].avatar.startsWith('data:image/jpeg'));      // a still copy for the older versions
    const [c2, r2] = await send(A, { cover: [still, { x: 0, y: .3, width: 1, height: .421875 }, false] });
    assert.equal(c2, 200); assert.deepEqual(r2.profile.avatar, r.profile.avatar); assert.equal(webp((await get(r2.profile.cover.url)).body).w, 240);
    assert.deepEqual(Object.keys(writes.at(-1)), ['profileMedia/' + A]);   // a cover never touches the account's photo
});

await test('a moving cover needs Premium, whatever the app says about it', async () => {
    const wide = { x: 0, y: .125, width: 1, height: .75 };
    for (const u of [A, C]) { const [code, r] = await send(u, { cover: [gif, wide, true] }); assert.equal(code, 403); assert.equal(r.status, 'premium_required'); }
    // a GIF called a still
    const [code, r, id] = await send(A, { cover: [gif, wide, false] });
    assert.deepEqual([code, r], [403, { media: 1, requestId: id, status: 'premium_required', slot: 'cover' }]); assert.equal(asked.length, 0);
    const [c2, r2] = await send(B, { cover: [gif, wide, true], avatar: [still, FULL, false] });
    assert.equal(c2, 200); assert.equal(r2.profile.cover.animated, true); assert.equal(r2.profile.avatar.animated, false);
    const w = webp((await get(r2.profile.cover.url)).body); assert.deepEqual([w.w, w.h], [160, 90]);
    // the subscription ends while the photo is being checked
    tree.premium[B].until = Date.now() + 700; modelWait = 900;
    const [c3] = await send(B, { cover: [gif, wide, true] }); modelWait = 0; assert.equal(c3, 403);
});

await test('sexual content: refused, one warning for one request, the earlier photo stays', async () => {
    const before = await see(B, [A]); const old = tree.users[A].avatar;
    tree.warns = { [A]: { at: 1, k: 'warn', n: 2, seen: 5 } };
    answers = [BAD, BAD];
    const [code, r, id] = await send(A, { avatar: [gif, FULL, true] });
    assert.deepEqual([code, r], [422, { media: 1, requestId: id, status: 'rejected', slot: 'avatar', reason: 'sexual_content', warningRecorded: true }]);
    assert.equal(asked.length, 2); assert.notEqual(asked[0].model, asked[1].model);
    assert.equal(tree.users[A].avatar, old); assert.equal(Object.keys(tree.photoStrikes[A]).length, 1);
    assert.equal(tree.warns[A].k, 'warn'); assert.equal(tree.warns[A].n, 2); assert.equal(tree.warns[A].seen, undefined); assert.ok(tree.warns[A].m.length <= 300);
    const w0 = tree.warns[A].at;
    for (let i = 0; i < 3; i++) assert.deepEqual((await send(A, { avatar: [gif, FULL, true] }, { id })).slice(0, 2), [code, r]);
    assert.equal(tree.warns[A].at, w0); assert.equal(Object.keys(tree.photoStrikes[A]).length, 1); assert.equal(asked.length, 2);
    const mine = (await see(A, [A]))[A], other = (await see(B, [A]))[A];
    assert.deepEqual(mine.review, { status: 'rejected', slot: 'avatar', reason: 'sexual_content', warningRecorded: true }); assert.equal(other.review, undefined);
    // a heavier penalty that was not read yet is not hidden by the photo's warning
    tree.warns = { [A]: { at: 9, k: 'zero', n: 2 } }; answers = [BAD, BAD]; await send(A, { avatar: [gif, FULL, true] });
    assert.deepEqual(tree.warns[A], { at: 9, k: 'zero', n: 2 }); assert.equal(Object.keys(tree.photoStrikes[A]).length, 2);
    // approving afterwards clears the note
    const [c2, r2] = await send(A, { avatar: [still, FULL, false] }); assert.equal(c2, 200); assert.equal((await see(A, [A]))[A].review, undefined); assert.ok(r2.profile.revision > mine.revision);
});

await test('doubt never publishes and never warns', async () => {
    for (const [a, reason] of [[[{ ...BAD, sure: false }], 'unsure'], [[BAD, OK], 'unsure'], [[BAD, 'block'], 'unsure'], [['block'], 'unsure'], [[{ ...OK, sure: false }], 'unsure'], [[{ sexual: 'suggestive', other: 'none', sure: true }], 'not_allowed'], [[{ sexual: 'none', other: 'gore', sure: true }], 'not_allowed']]) {
        answers = [...a];
        const [code, r] = await send(C, { avatar: [still, FULL, false] });
        assert.deepEqual([code, r.status, r.reason, r.warningRecorded], [422, 'rejected', reason, false]); assert.equal(answers.length, 0);
    }
    assert.equal(tree.photoStrikes, undefined); assert.equal(tree.warns, undefined); assert.equal(tree.users[C].avatar.startsWith('https://ui-avatars'), true);
});

await test('the model or the database is away: it waits, nothing shows, then it finishes by itself', async () => {
    answers = ['down', 'down', 'down', 'down', 'nonsense'];
    const [code, r, id] = await send(D, { avatar: [still, FULL, false] });
    assert.deepEqual([code, r], [202, { media: 1, requestId: id, status: 'pending', slot: 'avatar' }]);
    assert.deepEqual((await see(D, [D]))[D], { revision: 1, review: { status: 'pending', slot: 'avatar' } }); assert.deepEqual((await see(A, [D]))[D], { revision: 1 });
    assert.ok(tree.users[D].avatar.startsWith('https://ui-avatars'));
    assert.equal((await call(D, { act: 'prepare', requestId: id, items: { avatar: item(still, FULL, false) } }))[0], 202);
    answers = [];
    for (let i = 0; i < 60 && !(await see(D, [D]))[D].avatar; i++) await new Promise((f) => setTimeout(f, 500));
    const c = (await see(D, [D]))[D]; assert.ok(c.avatar); assert.equal(c.review, undefined);
    assert.equal((await call(D, { act: 'prepare', requestId: id, items: { avatar: item(still, FULL, false) } }))[1].status, 'approved');
});

await test('uploads that are not what was prepared, or not pictures', async () => {
    const id = rid();
    assert.equal((await call(C, { act: 'submit', requestId: id, images: { avatar: still.toString('base64') } }))[0], 409);
    await call(C, { act: 'prepare', requestId: id, items: { avatar: item(still, FULL, false) } });
    assert.equal((await call(C, { act: 'submit', requestId: id, images: { avatar: gif.toString('base64') } }))[0], 400);
    assert.equal((await call(C, { act: 'submit', requestId: id, images: { cover: still.toString('base64') } }))[0], 400);
    assert.equal((await call(C, { act: 'submit', requestId: id, images: { avatar: '*'.repeat(still.length) } }))[0], 400);
    const junk = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff]), Buffer.alloc(3000, 7)]);
    for (const [f, reason] of [[Buffer.from('<svg onload=alert(1)>'.repeat(20)), 'unsupported'], [junk, 'broken'], [gif.subarray(0, gif.length / 2), 'broken']]) {
        const [code, r] = await send(C, { avatar: [f, FULL, false] }); assert.deepEqual([code, r.reason, r.warningRecorded], [422, reason, false]);
    }
    assert.equal(asked.length, 0);
});

await test('friends: for the student and his friends only, never across a block', async () => {
    tree.friends = { [A]: { [B]: { name: 'x' }, [C]: { name: 'y' } }, [B]: { [A]: {} } };
    const f = async (v) => (await see(v, [A], A))[A].friends;
    assert.deepEqual(await f(A), [{ uid: B, name: 'طالب B' }, { uid: C, name: 'طالب C' }]);
    assert.deepEqual(await f(B), [{ uid: C, name: 'طالب C' }]);
    assert.deepEqual(await f(D), []);
    assert.equal((await see(B, [A]))[A].friends, undefined);
    tree.blockedUsers = { [C]: { [B]: { at: 1 } } }; assert.deepEqual(await f(B), []); assert.equal((await f(A)).length, 2);
    tree.blockedUsers = { [B]: { [C]: { at: 1 } } }; assert.deepEqual(await f(B), []);
    tree.blockedUsers = { [A]: { [B]: { at: 1 } } }; assert.deepEqual(await f(B), []); assert.deepEqual(await f(A), [{ uid: C, name: 'طالب C' }]);
});

await test('the panel removes a photo; nobody else can', async () => {
    const [, r] = await send(B, { avatar: [still, FULL, false] }), url = r.profile.avatar.url;
    assert.equal((await call(A, { act: 'remove', uid: B, slots: ['avatar'] }))[0], 403); assert.equal((await get(url)).status, 200);
    const [code, out] = await call(D, { act: 'remove', uid: B, slots: ['avatar', 'cover'] }, await token(D, 'panel@x.y'));
    assert.equal(code, 200); assert.ok(out.revision > r.profile.revision); assert.equal((await get(url)).status, 404);
    assert.equal(tree.users[B].avatar, undefined); assert.equal(tree.leaderboard[B].avatar, undefined); assert.deepEqual(tree.profileMedia[B], { r: out.revision });
});

await test('a deleted account takes its photos with it', async () => {
    const [, r] = await send(A, { avatar: [still, FULL, false] }), url = r.profile.avatar.url;
    delete tree.users[A];
    await mf.dispatchFetch(ORIGIN + '/', { method: 'POST', headers: { Authorization: 'Bearer ' + await token(A), 'Content-Type': 'application/json' }, body: JSON.stringify({ mode: 'honors' }) });
    for (let i = 0; i < 20 && (await get(url)).status === 200; i++) await new Promise((f) => setTimeout(f, 100));
    assert.equal((await get(url)).status, 404); assert.equal((tree.profileMedia || {})[A], undefined);
});

await test('a day has its limit', async () => {
    let code; for (let i = 0; i < 45 && code !== 429; i++) [code] = await call(C, { act: 'prepare', requestId: rid(), items: { avatar: item(still, FULL, false) } });
    assert.equal(code, 429);
});
await mf.dispose();
console.log('all', n, 'passed');
process.exit(0);
